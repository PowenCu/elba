const std = @import("std");

/// Locate the LLVM installation without hard-coded machine paths.
///
/// Resolution order:
/// 1. `-Dllvm-include-dir` / `-Dllvm-lib-dir` build options (explicit override)
/// 2. LLVM_ROOT and LLVM roots exposed on PATH
/// 3. Well-known per-platform locations (MSYS2, Homebrew, system packages)
///
/// The library name varies by platform and packaging: Windows DLL import
/// libraries are versioned (`libLLVM-22`), while Linux/macOS linkers resolve
/// the unversioned `-lLLVM-22` or `-lLLVM` form.
fn configureLLVM(
    b: *std.Build,
    exe_mod: *std.Build.Module,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.Optimize,
) ?[]const u8 {
    const include_dir = b.option([]const u8, "llvm-include-dir", "Path to LLVM headers");
    const lib_dir = b.option([]const u8, "llvm-lib-dir", "Path to LLVM libraries");
    const translate_c = b.addTranslateC(.{
        .root_source_file = b.path("src/backend/llvm_c_api.h"),
        .target = target,
        .optimize = optimize,
    });

    if (include_dir != null and lib_dir != null) {
        exe_mod.addSystemIncludePath(.{ .cwd_relative = include_dir.? });
        translate_c.addSystemIncludePath(.{ .cwd_relative = include_dir.? });
        exe_mod.addLibraryPath(.{ .cwd_relative = lib_dir.? });
        exe_mod.link_libc = true;
        exe_mod.linkSystemLibrary(llvmLibName(), .{});
        exe_mod.addImport("llvm_c", translate_c.createModule());
        return explicitWindowsRuntimeDirectory(b, lib_dir.?);
    } else {
        if (include_dir != null or lib_dir != null) {
            std.debug.print("warning: set both -Dllvm-include-dir and -Dllvm-lib-dir; trying known locations\n", .{});
        }
        defaultLLVMLocation(b, exe_mod, translate_c);
    }

    exe_mod.link_libc = true;
    exe_mod.linkSystemLibrary(llvmLibName(), .{});
    exe_mod.addImport("llvm_c", translate_c.createModule());
    return defaultWindowsRuntimeDirectory(b);
}

/// Add environment and common LLVM search paths when no explicit options are supplied.
fn defaultLLVMLocation(
    b: *std.Build,
    exe_mod: *std.Build.Module,
    translate_c: *std.Build.Step.TranslateC,
) void {
    var found = addEnvironmentLLVMLocations(b, exe_mod, translate_c);

    const candidates = llvmSearchPaths(b);

    for (candidates) |candidate| {
        found = addLLVMSearchPath(b, exe_mod, translate_c, candidate.include_rel, candidate.lib_rel) or found;
    }

    if (!found) {
        std.debug.print(
            \\warning: LLVM 22 was not found in LLVM_ROOT, PATH, or common locations.
            \\  Pass -Dllvm-include-dir and -Dllvm-lib-dir if needed.
            \\  Example: zig build -Dllvm-include-dir=/usr/lib/llvm-22/include -Dllvm-lib-dir=/usr/lib/llvm-22/lib
            \\
        , .{});
    }
    exe_mod.link_libc = true;
    exe_mod.linkSystemLibrary(llvmLibName(), .{});
}

fn addEnvironmentLLVMLocations(
    b: *std.Build,
    exe_mod: *std.Build.Module,
    translate_c: *std.Build.Step.TranslateC,
) bool {
    var found = false;
    if (b.graph.environ_map.get("LLVM_ROOT")) |root| {
        found = addLLVMRoot(b, exe_mod, translate_c, root);
    }

    const path = b.graph.environ_map.get("PATH") orelse return found;
    const delimiter: u8 = if (@import("builtin").os.tag == .windows) ';' else ':';
    var entries = std.mem.tokenizeScalar(u8, path, delimiter);
    while (entries.next()) |entry| {
        const root = if (std.ascii.eqlIgnoreCase(std.fs.path.basename(entry), "bin"))
            std.fs.path.dirname(entry) orelse continue
        else
            entry;
        const added = addLLVMRoot(b, exe_mod, translate_c, root);
        found = added or found;
    }
    return found;
}

fn addLLVMRoot(
    b: *std.Build,
    exe_mod: *std.Build.Module,
    translate_c: *std.Build.Step.TranslateC,
    root: []const u8,
) bool {
    const include_dir = std.fs.path.join(b.allocator, &.{ root, "include" }) catch @panic("out of memory");
    const library_dirs: []const []const u8 = if (@import("builtin").os.tag == .windows)
        &.{ "bin", "lib" }
    else
        &.{"lib"};
    var found = false;
    for (library_dirs) |library_dir| {
        const library_path = std.fs.path.join(b.allocator, &.{ root, library_dir }) catch @panic("out of memory");
        const added = addLLVMSearchPath(b, exe_mod, translate_c, include_dir, library_path);
        found = added or found;
    }
    return found;
}

fn addLLVMSearchPath(
    b: *std.Build,
    exe_mod: *std.Build.Module,
    translate_c: *std.Build.Step.TranslateC,
    include_dir: []const u8,
    library_path: []const u8,
) bool {
    const include = std.Io.Dir.openDirAbsolute(b.graph.io, include_dir, .{}) catch return false;
    defer include.close(b.graph.io);
    include.access(b.graph.io, "llvm-c/Core.h", .{}) catch return false;

    const library = std.Io.Dir.openDirAbsolute(b.graph.io, library_path, .{}) catch return false;
    library.close(b.graph.io);

    exe_mod.addSystemIncludePath(.{ .cwd_relative = include_dir });
    translate_c.addSystemIncludePath(.{ .cwd_relative = include_dir });
    exe_mod.addLibraryPath(.{ .cwd_relative = library_path });
    return true;
}

const SearchCandidate = struct {
    include_rel: []const u8,
    lib_rel: []const u8,
};

fn llvmSearchPaths(b: *std.Build) []const SearchCandidate {
    _ = b;
    return switch (@import("builtin").os.tag) {
        .windows => &[_]SearchCandidate{
            .{ .include_rel = "C:/msys64/ucrt64/include", .lib_rel = "C:/msys64/ucrt64/bin" },
            .{ .include_rel = "C:/Program Files/LLVM/include", .lib_rel = "C:/Program Files/LLVM/lib" },
        },
        .macos => &[_]SearchCandidate{
            .{ .include_rel = "/opt/homebrew/opt/llvm/include", .lib_rel = "/opt/homebrew/opt/llvm/lib" },
            .{ .include_rel = "/usr/local/opt/llvm/include", .lib_rel = "/usr/local/opt/llvm/lib" },
        },
        else => &[_]SearchCandidate{
            .{ .include_rel = "/usr/lib/llvm-22/include", .lib_rel = "/usr/lib/llvm-22/lib" },
            .{ .include_rel = "/usr/include", .lib_rel = "/usr/lib" },
        },
    };
}

fn llvmLibName() []const u8 {
    return switch (@import("builtin").os.tag) {
        .windows => "libLLVM-22",
        else => "LLVM-22",
    };
}

fn hasWindowsLLVMRuntime(b: *std.Build, directory: []const u8) bool {
    if (@import("builtin").os.tag != .windows) return false;
    const dir = std.Io.Dir.openDirAbsolute(b.graph.io, directory, .{}) catch return false;
    defer dir.close(b.graph.io);
    dir.access(b.graph.io, "libLLVM-22.dll", .{}) catch return false;
    return true;
}

fn explicitWindowsRuntimeDirectory(b: *std.Build, library_dir: []const u8) ?[]const u8 {
    if (@import("builtin").os.tag != .windows) return null;
    if (hasWindowsLLVMRuntime(b, library_dir)) return library_dir;

    if (std.ascii.eqlIgnoreCase(std.fs.path.basename(library_dir), "lib")) {
        const root = std.fs.path.dirname(library_dir) orelse return null;
        const bin_dir = std.fs.path.join(b.allocator, &.{ root, "bin" }) catch @panic("out of memory");
        if (hasWindowsLLVMRuntime(b, bin_dir)) return bin_dir;
    }
    return null;
}

fn windowsRuntimeDirectoryForRoot(b: *std.Build, root: []const u8) ?[]const u8 {
    const bin_dir = std.fs.path.join(b.allocator, &.{ root, "bin" }) catch @panic("out of memory");
    if (hasWindowsLLVMRuntime(b, bin_dir)) return bin_dir;

    const lib_dir = std.fs.path.join(b.allocator, &.{ root, "lib" }) catch @panic("out of memory");
    if (hasWindowsLLVMRuntime(b, lib_dir)) return lib_dir;
    return null;
}

fn defaultWindowsRuntimeDirectory(b: *std.Build) ?[]const u8 {
    if (@import("builtin").os.tag != .windows) return null;

    if (b.graph.environ_map.get("LLVM_ROOT")) |root| {
        if (windowsRuntimeDirectoryForRoot(b, root)) |directory| return directory;
    }

    if (b.graph.environ_map.get("PATH")) |path| {
        var entries = std.mem.tokenizeScalar(u8, path, ';');
        while (entries.next()) |entry| {
            const root = if (std.ascii.eqlIgnoreCase(std.fs.path.basename(entry), "bin"))
                std.fs.path.dirname(entry) orelse continue
            else
                entry;
            if (windowsRuntimeDirectoryForRoot(b, root)) |directory| return directory;
        }
    }

    for (llvmSearchPaths(b)) |candidate| {
        if (hasWindowsLLVMRuntime(b, candidate.lib_rel)) return candidate.lib_rel;
    }
    return null;
}

fn installWindowsLLVMRuntime(b: *std.Build, runtime_dir: []const u8) void {
    const runtime_dlls = [_][]const u8{
        "libLLVM-22.dll",
        "libffi-8.dll",
        "libwinpthread-1.dll",
        "libstdc++-6.dll",
        "libxml2-16.dll",
        "zlib1.dll",
        "libzstd.dll",
        "libgcc_s_seh-1.dll",
        "libiconv-2.dll",
    };

    for (runtime_dlls) |name| {
        const source = std.fs.path.join(b.allocator, &.{ runtime_dir, name }) catch @panic("out of memory");
        const dir = std.Io.Dir.openDirAbsolute(b.graph.io, runtime_dir, .{}) catch continue;
        dir.access(b.graph.io, name, .{}) catch {
            dir.close(b.graph.io);
            continue;
        };
        dir.close(b.graph.io);

        const install = b.addInstallBinFile(.{ .cwd_relative = source }, name);
        b.getInstallStep().dependOn(&install.step);
    }
}

// Although this function looks imperative, note that its job is to
// declaratively construct a build graph that will be executed by an external
// runner.
pub fn build(b: *std.Build) void {
    // Standard target options allows the person running `zig build` to choose
    // what target to build for. Here we do not override the defaults, which
    // means any target is allowed, and the default is native. Other options
    // for restricting supported target set are available.
    const target = b.standardTargetOptions(.{});

    // Standard optimization options allow the person running `zig build` to select
    // between Debug, ReleaseSafe, ReleaseFast, and ReleaseSmall. Here we do not
    // set a preferred release mode, allowing the user to decide how to optimize.
    const optimize = b.standardOptimizeOption(.{ .preferred_optimize_mode = .ReleaseSafe });
    const version_handle = b.root.openFile(b.graph.io, "VERSION", .{}) catch |err| {
        std.process.fatal("unable to read VERSION: {s}", .{@errorName(err)});
    };
    defer version_handle.close(b.graph.io);
    var version_reader = version_handle.reader(b.graph.io, &.{});
    const version_file = version_reader.interface.allocRemaining(b.allocator, .limited(128)) catch |err| {
        std.process.fatal("unable to read VERSION: {s}", .{@errorName(err)});
    };
    defer b.allocator.free(version_file);

    // This creates a "module", which represents a collection of source files alongside
    // some compilation options, such as optimization mode and linked system libraries.
    // Every executable or library we compile will be based on one or more modules.
    // const lib_mod = b.createModule(.{
    //     // `root_source_file` is the Zig "entry point" of the module. If a module
    //     // only contains e.g. external object files, you can make this `null`.
    //     // In this case the main source file is merely a path, however, in more
    //     // complicated build scripts, this could be a generated file.
    //     .root_source_file = b.path("src/root.zig"),
    //     .target = target,
    //     .optimize = optimize,
    // });

    // We will also create a module for our other entry point, 'main.zig'.
    const exe_mod = b.createModule(.{
        // `root_source_file` is the Zig "entry point" of the module. If a module
        // only contains e.g. external object files, you can make this `null`.
        // In this case the main source file is merely a path, however, in more
        // complicated build scripts, this could be a generated file.
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
    });
    const build_options = b.addOptions();
    build_options.addOption(
        []const u8,
        "version",
        std.mem.trimEnd(u8, version_file, "\r\n"),
    );
    exe_mod.addOptions("build_options", build_options);

    const llvm_runtime_dir = configureLLVM(b, exe_mod, target, optimize);

    // Modules can depend on one another using the `std.Build.Module.addImport` function.
    // This is what allows Zig source code to use `@import("foo")` where 'foo' is not a
    // file path. In this case, we set up `exe_mod` to import `lib_mod`.
    // exe_mod.addImport("elba_lib", lib_mod);

    // Now, we will create a static library based on the module we created above.
    // This creates a `std.Build.Step.Compile`, which is the build step responsible
    // // for actually invoking the compiler.
    // const lib = b.addLibrary(.{
    //     .linkage = .static,
    //     .name = "elba",
    //     .root_module = lib_mod,
    // });

    // This declares intent for the library to be installed into the standard
    // location when the user invokes the "install" step (the default step when
    // running `zig build`).
    // b.installArtifact(lib);

    // This creates another `std.Build.Step.Compile`, but this one builds an executable
    // rather than a static library.
    const exe = b.addExecutable(.{
        .name = "elba",
        .root_module = exe_mod,
    });

    // This declares intent for the executable to be installed into the
    // standard location when the user invokes the "install" step (the default
    // step when running `zig build`).
    b.installArtifact(exe);
    if (llvm_runtime_dir) |runtime_dir| {
        installWindowsLLVMRuntime(b, runtime_dir);
    } else if (@import("builtin").os.tag == .windows) {
        std.debug.print("warning: LLVM runtime DLL not found; ensure LLVM's bin directory is on PATH when running Elba\n", .{});
    }

    // This *creates* a Run step in the build graph, to be executed when another
    // step is evaluated that depends on it. The next line below will establish
    // such a dependency.
    const run_cmd = b.addRunArtifact(exe);

    // By making the run step depend on the install step, it will be run from the
    // installation directory rather than directly from within the cache directory.
    // This is not necessary, however, if the application depends on other installed
    // files, this ensures they will be present and in the expected location.
    run_cmd.step.dependOn(b.getInstallStep());

    // This allows the user to pass arguments to the application in the build
    // command itself, like this: `zig build run -- arg1 arg2 etc`
    // This creates a build step. It will be visible in the `zig build --help` menu,
    // and can be selected like this: `zig build run`
    // This will evaluate the `run` step rather than the default, which is "install".
    const run_step = b.step("run", "Run the app");
    run_step.dependOn(&run_cmd.step);

    // Creates a step for unit testing. This only builds the test executable
    // but does not run it.
    // const lib_unit_tests = b.addTest(.{
    //     .root_module = lib_mod,
    // });

    // const run_lib_unit_tests = b.addRunArtifact(lib_unit_tests);

    const frontend_test_mod = b.createModule(.{
        .root_source_file = b.path("src/frontend_tests.zig"),
        .target = target,
        .optimize = optimize,
    });
    const frontend_unit_tests = b.addTest(.{
        .root_module = frontend_test_mod,
    });
    const run_frontend_unit_tests = b.addRunArtifact(frontend_unit_tests);
    const frontend_test_step = b.step("test-frontend", "Run frontend unit tests");
    frontend_test_step.dependOn(&run_frontend_unit_tests.step);

    const exe_unit_tests = b.addTest(.{
        .root_module = exe_mod,
    });

    const run_exe_unit_tests = b.addRunArtifact(exe_unit_tests);

    // Similar to creating the run step earlier, this exposes a `test` step to
    // the `zig build --help` menu, providing a way for the user to request
    // running the unit tests.
    const test_step = b.step("test", "Run unit tests");
    test_step.dependOn(&run_frontend_unit_tests.step);
    test_step.dependOn(&run_exe_unit_tests.step);
}
