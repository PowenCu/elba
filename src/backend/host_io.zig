const std = @import("std");
const program_args = @import("program_args.zig");

/// Read an entire file as bytes. Returns error.FileNotFound when the path
/// does not exist or cannot be opened.
pub fn readFile(allocator: std.mem.Allocator, path: []const u8) ![]u8 {
    const io = program_args.io orelse return error.FileNotFound;
    const file = std.Io.Dir.cwd().openFile(io, path, .{}) catch return error.FileNotFound;
    defer file.close(io);

    var buffer: [8192]u8 = undefined;
    var contents = try std.ArrayList(u8).initCapacity(allocator, 8192);
    errdefer contents.deinit(allocator);
    while (true) {
        // readStreaming reports EOF as error.EndOfStream, not a 0 return.
        const read_count = file.readStreaming(io, &.{&buffer}) catch |err| switch (err) {
            error.EndOfStream => break,
            else => return error.FileNotFound,
        };
        if (read_count == 0) break;
        try contents.appendSlice(allocator, buffer[0..read_count]);
    }
    return try contents.toOwnedSlice(allocator);
}

/// Create or truncate a file and write the given bytes to it.
pub fn writeFile(path: []const u8, contents: []const u8) !void {
    const io = program_args.io orelse return error.FileNotFound;
    const file = std.Io.Dir.cwd().createFile(io, path, .{}) catch return error.FileNotFound;
    defer file.close(io);

    var writer = file.writer(io, &.{});
    try writer.interface.writeAll(contents);
    try writer.interface.flush();
}

/// Whether a file exists at the given path.
pub fn fileExists(path: []const u8) bool {
    const io = program_args.io orelse return false;
    _ = std.Io.Dir.cwd().statFile(io, path, .{}) catch return false;
    return true;
}

/// Run a shell command string with inherited stdio and return its exit
/// code. Returns -1 when the command cannot be started at all.
pub fn runCommand(allocator: std.mem.Allocator, command: []const u8) i64 {
    const io = program_args.io orelse return -1;
    const argv = if (@import("builtin").os.tag == .windows)
        [_][]const u8{ "cmd", "/c", command }
    else
        [_][]const u8{ "/bin/sh", "-c", command };
    _ = allocator;
    var child = std.process.spawn(io, .{ .argv = &argv }) catch return -1;
    defer child.kill(io);
    const term = child.wait(io) catch return -1;
    return switch (term) {
        .exited => |code| code,
        else => -1,
    };
}
