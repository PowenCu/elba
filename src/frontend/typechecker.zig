const std = @import("std");

/// When true, typechecker diagnostics are suppressed. Tools that own their
/// own output channel (e.g. the ELS language server, which must keep stdout
/// clean for JSON-RPC) set this and surface errors themselves.
pub var suppress_diagnostics: bool = false;

/// Optional sink for formatted diagnostic messages. When set, every
/// diagnostic is also delivered here (in addition to printing, unless
/// suppressed). Used by the language server to collect precise messages.
/// The span is the source range of the offending expression/statement
/// when known (zero span = unknown).
pub var diagnostic_sink: ?*const fn (message: []const u8, span: Span) void = null;

fn diagPrint(comptime fmt: []const u8, args: anytype) void {
    diagPrintSpan(fmt, args, .{});
}

/// Source span of an expression node (zero span when unknown, e.g. for
/// literals and variables which carry no span field).
fn exprSpan(expr: *const Expr) Span {
    return switch (expr.*) {
        .binary => |b| b.span,
        .unary => |u| u.span,
        .fn_call => |c| c.span,
        .method_call => |c| c.span,
        .field_access => |f| f.span,
        .array_access => |a| a.span,
        .struct_init => |si| si.span,
        .array_literal => |a| a.span,
        .assignment => |a| a.span,
        .field_assignment => |a| a.span,
        .array_assignment => |a| a.span,
        .if_expr => |i| i.span,
        .while_expr => |w| w.span,
        .for_expr => |f| f.span,
        .match_expr => |m| m.span,
        .block => |b| b.span,
        .is_check => |c| c.span,
        .optional_coalesce => |c| c.span,
        else => .{},
    };
}

fn diagPrintSpan(comptime fmt: []const u8, args: anytype, span: Span) void {
    if (diagnostic_sink) |sink| {
        var buf: [1024]u8 = undefined;
        const msg = std.fmt.bufPrint(&buf, fmt, args) catch fmt;
        sink(msg, span);
    }
    if (suppress_diagnostics) return;
    std.debug.print(fmt, args);
}

const Expr = @import("ast.zig").Expr;
const Span = @import("ast.zig").Span;
const Stmt = @import("ast.zig").Stmt;
const Type = @import("ast.zig").Type;
const Parameter = @import("ast.zig").Stmt.Parameter;
const FieldDecl = @import("ast.zig").Stmt.FieldDecl;

fn typeToString(typ: Type, buf: []u8) []const u8 {
    switch (typ) {
        .int => return "int",
        .float => return "float",
        .string => return "str",
        .bool => return "bool",
        .unit => return "unit",
        .unknown => return "unknown",
        .user_type => |name| {
            return std.fmt.bufPrint(buf, "{s}", .{name}) catch name;
        },
        .generic_param => |name| {
            return std.fmt.bufPrint(buf, "{s}", .{name}) catch name;
        },
        .generic_instance => |inst| {
            // Format as Base<T1, T2, ...>
            var offset: usize = 0;

            // Write base type and opening bracket
            const base_part = std.fmt.bufPrint(buf[offset..], "{s}<", .{inst.base_type}) catch return inst.base_type;
            offset += base_part.len;

            // Write each type argument
            for (inst.type_args, 0..) |arg, i| {
                if (i > 0) {
                    const comma = std.fmt.bufPrint(buf[offset..], ", ", .{}) catch return inst.base_type;
                    offset += comma.len;
                }
                var temp_buf: [256]u8 = undefined;
                const arg_str = typeToString(arg, &temp_buf);
                const copied = std.fmt.bufPrint(buf[offset..], "{s}", .{arg_str}) catch return inst.base_type;
                offset += copied.len;
            }

            // Write closing bracket
            const close = std.fmt.bufPrint(buf[offset..], ">", .{}) catch return inst.base_type;
            offset += close.len;

            return buf[0..offset];
        },
        .array => |elem_type| {
            var temp_buf: [256]u8 = undefined;
            const elem_str = typeToString(elem_type.*, &temp_buf);
            return std.fmt.bufPrint(buf, "[]{s}", .{elem_str}) catch "[]?";
        },
        .optional => |inner_type| {
            var temp_buf: [256]u8 = undefined;
            const inner_str = typeToString(inner_type.*, &temp_buf);
            return std.fmt.bufPrint(buf, "{s}?", .{inner_str}) catch "?";
        },
        .union_type => |types| {
            var offset: usize = 0;
            for (types, 0..) |t, i| {
                if (i > 0) {
                    const pipe = std.fmt.bufPrint(buf[offset..], " | ", .{}) catch return "union";
                    offset += pipe.len;
                }
                var temp_buf: [256]u8 = undefined;
                const type_str = typeToString(t, &temp_buf);
                const copied = std.fmt.bufPrint(buf[offset..], "{s}", .{type_str}) catch return "union";
                offset += copied.len;
            }
            return buf[0..offset];
        },
        .function => |function_type| {
            var offset: usize = 0;
            const start = std.fmt.bufPrint(buf[offset..], "fn(", .{}) catch return "fn(...)";
            offset += start.len;
            for (function_type.parameter_types, 0..) |parameter_type, index| {
                if (index > 0) {
                    const comma = std.fmt.bufPrint(buf[offset..], ", ", .{}) catch return "fn(...)";
                    offset += comma.len;
                }
                var parameter_buf: [256]u8 = undefined;
                const parameter_text = typeToString(parameter_type, &parameter_buf);
                const copied = std.fmt.bufPrint(buf[offset..], "{s}", .{parameter_text}) catch return "fn(...)";
                offset += copied.len;
            }
            var return_buf: [256]u8 = undefined;
            const return_text = typeToString(function_type.return_type.*, &return_buf);
            const end = std.fmt.bufPrint(buf[offset..], ") -> {s}", .{return_text}) catch return "fn(...)";
            offset += end.len;
            return buf[0..offset];
        },
        .result => |result_type| {
            var offset: usize = 0;
            const start = std.fmt.bufPrint(buf[offset..], "Result<", .{}) catch return "Result<...>";
            offset += start.len;
            var ok_buf: [256]u8 = undefined;
            const ok_text = typeToString(result_type.ok_type.*, &ok_buf);
            const ok_part = std.fmt.bufPrint(buf[offset..], "{s}", .{ok_text}) catch return "Result<...>";
            offset += ok_part.len;
            const separator = std.fmt.bufPrint(buf[offset..], ", ", .{}) catch return "Result<...>";
            offset += separator.len;
            var err_buf: [256]u8 = undefined;
            const err_text = typeToString(result_type.err_type.*, &err_buf);
            const err_part = std.fmt.bufPrint(buf[offset..], "{s}", .{err_text}) catch return "Result<...>";
            offset += err_part.len;
            const end = std.fmt.bufPrint(buf[offset..], ">", .{}) catch return "Result<...>";
            offset += end.len;
            return buf[0..offset];
        },
        .future => |inner_type| {
            var offset: usize = 0;
            const start = std.fmt.bufPrint(buf[offset..], "Future<", .{}) catch return "Future<...>";
            offset += start.len;
            var inner_buf: [256]u8 = undefined;
            const inner_text = typeToString(inner_type.*, &inner_buf);
            const inner_part = std.fmt.bufPrint(buf[offset..], "{s}", .{inner_text}) catch return "Future<...>";
            offset += inner_part.len;
            const end = std.fmt.bufPrint(buf[offset..], ">", .{}) catch return "Future<...>";
            offset += end.len;
            return buf[0..offset];
        },
    }
}

pub const VarInfo = struct {
    typ: Type,
    mutable: bool,
};

pub const FnSignature = struct {
    param_types: []Type,
    return_type: Type,
    // False for functions declared inside another scope (nested closures);
    // only top-level functions may be passed as arguments.
    is_top_level: bool = true,
};

// Generic function template
pub const GenericFnTemplate = struct {
    type_params: [][]const u8,
    parameters: []Stmt.Parameter,
    return_type: Type,
    body: *const Expr,
    is_async: bool = false,
};

pub const MethodSignature = struct {
    param_types: []Type, // Includes 'self' as first parameter
    return_type: Type,
    body: *const Expr, // Store body for execution
};

pub const StructDef = struct {
    fields: std.StringHashMap(Type),
    methods: std.StringHashMap(MethodSignature),
};

// Generic struct template
pub const GenericStructTemplate = struct {
    type_params: [][]const u8,
    fields: []Stmt.FieldDecl,
    methods: []Stmt.MethodDecl,
};

pub const TypeEnvironment = struct {
    allocator: std.mem.Allocator,
    types: std.StringHashMap(VarInfo),
    functions: std.StringHashMap(FnSignature),
    generic_functions: std.StringHashMap(GenericFnTemplate),
    structs: std.StringHashMap(StructDef),
    generic_structs: std.StringHashMap(GenericStructTemplate),
    type_aliases: std.StringHashMap(Type),
    allocated_slices: std.ArrayList([]Type),
    allocated_params: std.ArrayList([]Parameter),
    allocated_fields: std.ArrayList([]FieldDecl),
    allocated_types: std.ArrayList(*Type), // For array element types
    parent: ?*TypeEnvironment,
    loop_depth: usize,
    expected_return_type: ?Type,
    in_async_function: bool = false,

    pub fn init(allocator: std.mem.Allocator) TypeEnvironment {
        return .{
            .allocator = allocator,
            .types = std.StringHashMap(VarInfo).init(allocator),
            .functions = std.StringHashMap(FnSignature).init(allocator),
            .generic_functions = std.StringHashMap(GenericFnTemplate).init(allocator),
            .structs = std.StringHashMap(StructDef).init(allocator),
            .generic_structs = std.StringHashMap(GenericStructTemplate).init(allocator),
            .type_aliases = std.StringHashMap(Type).init(allocator),
            .allocated_slices = std.ArrayList([]Type).initCapacity(allocator, 0) catch unreachable,
            .allocated_params = std.ArrayList([]Parameter).initCapacity(allocator, 0) catch unreachable,
            .allocated_fields = std.ArrayList([]FieldDecl).initCapacity(allocator, 0) catch unreachable,
            .allocated_types = std.ArrayList(*Type).initCapacity(allocator, 0) catch unreachable,
            .parent = null,
            .loop_depth = 0,
            .expected_return_type = null,
        };
    }

    pub fn initScoped(allocator: std.mem.Allocator, parent: *TypeEnvironment) TypeEnvironment {
        return .{
            .allocator = allocator,
            .types = std.StringHashMap(VarInfo).init(allocator),
            .functions = std.StringHashMap(FnSignature).init(allocator),
            .generic_functions = std.StringHashMap(GenericFnTemplate).init(allocator),
            .structs = std.StringHashMap(StructDef).init(allocator),
            .generic_structs = std.StringHashMap(GenericStructTemplate).init(allocator),
            .type_aliases = std.StringHashMap(Type).init(allocator),
            .allocated_slices = std.ArrayList([]Type).initCapacity(allocator, 0) catch unreachable,
            .allocated_params = std.ArrayList([]Parameter).initCapacity(allocator, 0) catch unreachable,
            .allocated_fields = std.ArrayList([]FieldDecl).initCapacity(allocator, 0) catch unreachable,
            .allocated_types = std.ArrayList(*Type).initCapacity(allocator, 0) catch unreachable,
            .parent = parent,
            .loop_depth = parent.loop_depth,
            .expected_return_type = parent.expected_return_type,
            .in_async_function = parent.in_async_function,
        };
    }

    pub fn deinit(self: *TypeEnvironment) void {
        self.types.deinit();
        self.functions.deinit();
        self.generic_functions.deinit();
        self.type_aliases.deinit();
        // Deinit all struct field and method maps
        var struct_iter = self.structs.iterator();
        while (struct_iter.next()) |entry| {
            entry.value_ptr.fields.deinit();
            entry.value_ptr.methods.deinit();
        }
        self.structs.deinit();
        self.generic_structs.deinit();
        // Free all allocated slices
        for (self.allocated_slices.items) |slice| {
            self.allocator.free(slice);
        }
        self.allocated_slices.deinit(self.allocator);
        // Free all allocated parameter slices
        for (self.allocated_params.items) |slice| {
            self.allocator.free(slice);
        }
        self.allocated_params.deinit(self.allocator);
        // Free all allocated field slices
        for (self.allocated_fields.items) |slice| {
            self.allocator.free(slice);
        }
        self.allocated_fields.deinit(self.allocator);
        // Free all allocated type pointers
        for (self.allocated_types.items) |type_ptr| {
            self.allocator.destroy(type_ptr);
        }
        self.allocated_types.deinit(self.allocator);
    }

    pub fn set(self: *TypeEnvironment, name: []const u8, info: VarInfo) !void {
        try self.types.put(name, info);
    }

    pub fn get(self: *TypeEnvironment, name: []const u8) ?VarInfo {
        if (self.types.get(name)) |info| {
            return info;
        }
        if (self.parent) |parent| {
            return parent.get(name);
        }
        return null;
    }

    pub fn getType(self: *TypeEnvironment, name: []const u8) ?Type {
        if (self.get(name)) |info| {
            return info.typ;
        }
        return null;
    }

    pub fn setFn(self: *TypeEnvironment, name: []const u8, signature: FnSignature) !void {
        try self.functions.put(name, signature);
    }

    pub fn getFn(self: *TypeEnvironment, name: []const u8) ?FnSignature {
        if (self.functions.get(name)) |sig| {
            return sig;
        }
        if (self.parent) |parent| {
            return parent.getFn(name);
        }
        return null;
    }

    pub fn setStruct(self: *TypeEnvironment, name: []const u8, def: StructDef) !void {
        try self.structs.put(name, def);
    }

    pub fn getStruct(self: *TypeEnvironment, name: []const u8) ?StructDef {
        if (self.structs.get(name)) |def| {
            return def;
        }
        if (self.parent) |parent| {
            return parent.getStruct(name);
        }
        return null;
    }

    pub fn setGenericFn(self: *TypeEnvironment, name: []const u8, template: GenericFnTemplate) !void {
        try self.generic_functions.put(name, template);
    }

    pub fn getGenericFn(self: *TypeEnvironment, name: []const u8) ?GenericFnTemplate {
        if (self.generic_functions.get(name)) |template| {
            return template;
        }
        if (self.parent) |parent| {
            return parent.getGenericFn(name);
        }
        return null;
    }

    pub fn setGenericStruct(self: *TypeEnvironment, name: []const u8, template: GenericStructTemplate) !void {
        try self.generic_structs.put(name, template);
    }

    pub fn getGenericStruct(self: *TypeEnvironment, name: []const u8) ?GenericStructTemplate {
        if (self.generic_structs.get(name)) |template| {
            return template;
        }
        if (self.parent) |parent| {
            return parent.getGenericStruct(name);
        }
        return null;
    }

    pub fn rootEnv(self: *TypeEnvironment) *TypeEnvironment {
        var current = self;
        while (current.parent) |parent| {
            current = parent;
        }
        return current;
    }

    pub fn setTypeAlias(self: *TypeEnvironment, name: []const u8, target_type: Type) !void {
        try self.type_aliases.put(name, target_type);
    }

    pub fn getTypeAlias(self: *TypeEnvironment, name: []const u8) ?Type {
        if (self.type_aliases.get(name)) |typ| {
            return typ;
        }
        if (self.parent) |parent| {
            return parent.getTypeAlias(name);
        }
        return null;
    }
};

// Resolve type aliases recursively
fn resolveTypeAlias(typ: Type, env: *TypeEnvironment) Type {
    switch (typ) {
        .user_type => |name| {
            // Check if this is a type alias
            if (env.getTypeAlias(name)) |resolved| {
                // Recursively resolve in case the alias points to another alias
                return resolveTypeAlias(resolved, env);
            }
            return typ;
        },
        .optional => |inner_ptr| {
            // Resolve the inner type
            const resolved_inner = resolveTypeAlias(inner_ptr.*, env);
            // If the inner type changed, create a new optional with resolved type
            if (!resolved_inner.eql(inner_ptr.*)) {
                const new_inner_ptr = env.allocator.create(Type) catch return typ;
                new_inner_ptr.* = resolved_inner;
                env.allocated_types.append(env.allocator, new_inner_ptr) catch return typ;
                return Type{ .optional = new_inner_ptr };
            }
            return typ;
        },
        .array => |elem_ptr| {
            // Resolve the element type
            const resolved_elem = resolveTypeAlias(elem_ptr.*, env);
            if (!resolved_elem.eql(elem_ptr.*)) {
                const new_elem_ptr = env.allocator.create(Type) catch return typ;
                new_elem_ptr.* = resolved_elem;
                env.allocated_types.append(env.allocator, new_elem_ptr) catch return typ;
                return Type{ .array = new_elem_ptr };
            }
            return typ;
        },
        .union_type => |types| {
            // Resolve each type in the union
            var any_changed = false;
            var new_types = std.ArrayList(Type).initCapacity(env.allocator, types.len) catch return typ;
            defer {
                if (!any_changed) {
                    new_types.deinit(env.allocator);
                }
            }
            for (types) |t| {
                const resolved = resolveTypeAlias(t, env);
                new_types.append(env.allocator, resolved) catch return typ;
                if (!resolved.eql(t)) {
                    any_changed = true;
                }
            }
            if (any_changed) {
                const owned_slice = new_types.toOwnedSlice(env.allocator) catch return typ;
                env.allocated_slices.append(env.allocator, owned_slice) catch return typ;
                return Type{ .union_type = owned_slice };
            }
            return typ;
        },
        .generic_instance => |inst| {
            // Resolve type arguments
            var any_changed = false;
            var new_args = std.ArrayList(Type).initCapacity(env.allocator, inst.type_args.len) catch return typ;
            defer {
                if (!any_changed) {
                    new_args.deinit(env.allocator);
                }
            }
            for (inst.type_args) |arg| {
                const resolved = resolveTypeAlias(arg, env);
                new_args.append(env.allocator, resolved) catch return typ;
                if (!resolved.eql(arg)) {
                    any_changed = true;
                }
            }
            if (any_changed) {
                const owned_slice = new_args.toOwnedSlice(env.allocator) catch return typ;
                env.allocated_slices.append(env.allocator, owned_slice) catch return typ;
                return Type{ .generic_instance = .{
                    .base_type = inst.base_type,
                    .type_args = owned_slice,
                } };
            }
            return typ;
        },
        else => return typ,
    }
}

// Convert user_type to generic_param if it matches a type parameter name
fn convertToGenericType(typ: Type, type_params: [][]const u8) Type {
    switch (typ) {
        .user_type => |type_name| {
            // Check if this user type is actually a generic parameter
            for (type_params) |param_name| {
                if (std.mem.eql(u8, type_name, param_name)) {
                    return Type{ .generic_param = param_name };
                }
            }
            return typ;
        },
        else => return typ,
    }
}

fn substituteType(typ: Type, type_params: [][]const u8, type_args: []Type) Type {
    // Note: This function doesn't have access to an allocator - returning types-by-value
    // For complex types like generic_instance, use substituteTypeAlloc
    switch (typ) {
        .generic_param => |param_name| {
            // Find the parameter index and return corresponding type argument
            for (type_params, 0..) |tp, i| {
                if (std.mem.eql(u8, tp, param_name)) {
                    return type_args[i];
                }
            }
            // If not found, return as-is (shouldn't happen in valid code)
            return typ;
        },
        .user_type => |type_name| {
            // Check if this user_type is actually a type parameter
            for (type_params, 0..) |tp, i| {
                if (std.mem.eql(u8, tp, type_name)) {
                    return type_args[i];
                }
            }
            return typ;
        },
        else => return typ,
    }
}

// Allocator-aware version that can handle complex generic instances
fn substituteTypeAlloc(allocator: std.mem.Allocator, typ: Type, type_params: [][]const u8, type_args: []Type, env: *TypeEnvironment) !Type {
    switch (typ) {
        .generic_param => |param_name| {
            for (type_params, 0..) |tp, i| {
                if (std.mem.eql(u8, tp, param_name)) {
                    return type_args[i];
                }
            }
            return typ;
        },
        .user_type => |type_name| {
            for (type_params, 0..) |tp, i| {
                if (std.mem.eql(u8, tp, type_name)) {
                    return type_args[i];
                }
            }
            return typ;
        },
        .optional => |inner_ptr| {
            // Recursively substitute the inner type of optional
            const substituted_inner = try substituteTypeAlloc(allocator, inner_ptr.*, type_params, type_args, env);
            if (!substituted_inner.eql(inner_ptr.*)) {
                const new_inner_ptr = try allocator.create(Type);
                new_inner_ptr.* = substituted_inner;
                try env.allocated_types.append(env.allocator, new_inner_ptr);
                return Type{ .optional = new_inner_ptr };
            }
            return typ;
        },
        .array => |elem_ptr| {
            // Recursively substitute the element type of array
            const substituted_elem = try substituteTypeAlloc(allocator, elem_ptr.*, type_params, type_args, env);
            if (!substituted_elem.eql(elem_ptr.*)) {
                const new_elem_ptr = try allocator.create(Type);
                new_elem_ptr.* = substituted_elem;
                try env.allocated_types.append(env.allocator, new_elem_ptr);
                return Type{ .array = new_elem_ptr };
            }
            return typ;
        },
        .generic_instance => |inst| {
            // Recursively substitute type arguments in the generic instance
            var new_args = try allocator.alloc(Type, inst.type_args.len);
            var any_changed = false;

            for (inst.type_args, 0..) |arg, i| {
                const substituted = try substituteTypeAlloc(allocator, arg, type_params, type_args, env);
                new_args[i] = substituted;
                if (!substituted.eql(arg)) {
                    any_changed = true;
                }
            }

            if (any_changed) {
                try env.allocated_slices.append(env.allocator, new_args);
                return Type{ .generic_instance = .{
                    .base_type = inst.base_type,
                    .type_args = new_args,
                } };
            } else {
                allocator.free(new_args);
                return typ;
            }
        },
        .union_type => |members| {
            var new_members = try std.ArrayList(Type).initCapacity(allocator, members.len);
            defer new_members.deinit(allocator);
            var any_changed = false;
            for (members) |member| {
                const substituted = try substituteTypeAlloc(allocator, member, type_params, type_args, env);
                any_changed = any_changed or !substituted.eql(member);
                var is_duplicate = false;
                for (new_members.items) |existing| {
                    if (existing.eql(substituted)) {
                        is_duplicate = true;
                        any_changed = true;
                        break;
                    }
                }
                if (!is_duplicate) try new_members.append(allocator, substituted);
            }
            if (any_changed) {
                if (new_members.items.len == 1) return new_members.items[0];
                const owned_members = try new_members.toOwnedSlice(allocator);
                errdefer allocator.free(owned_members);
                try env.allocated_slices.append(env.allocator, owned_members);
                return .{ .union_type = owned_members };
            }
            return typ;
        },
        else => return typ,
    }
}

fn containsGenericType(typ: Type) bool {
    return switch (typ) {
        .generic_param => true,
        .array => |inner| containsGenericType(inner.*),
        .optional => |inner| containsGenericType(inner.*),
        .generic_instance => |instance| blk: {
            for (instance.type_args) |arg| {
                if (containsGenericType(arg)) break :blk true;
            }
            break :blk false;
        },
        .union_type => |members| blk: {
            for (members) |member| {
                if (containsGenericType(member)) break :blk true;
            }
            break :blk false;
        },
        else => false,
    };
}

// Check if a value type is compatible with a target type (including union types)
fn isTypeCompatible(value_type: Type, target_type: Type) bool {
    // Unknown targets are used by unconstrained builtin/generic parameters.
    // An unknown value is the null literal and is accepted only by optionals.
    if (target_type == .unknown) return true;

    // Direct match
    if (value_type.eql(target_type)) {
        return true;
    }

    // Optional targets accept null and values compatible with their payload.
    if (target_type == .optional) {
        if (value_type == .unknown) return true;
        return isTypeCompatible(value_type, target_type.optional.*);
    }

    // Result targets accept ok()/err() values whose payload matches the
    // corresponding side of the result type. An unknown side (the
    // unconstrained side of ok()/err()) matches any payload type.
    if (target_type == .result) {
        if (value_type == .result) {
            const ok_matches = value_type.result.ok_type.* == .unknown or
                isTypeCompatible(value_type.result.ok_type.*, target_type.result.ok_type.*);
            const err_matches = value_type.result.err_type.* == .unknown or
                isTypeCompatible(value_type.result.err_type.*, target_type.result.err_type.*);
            return ok_matches and err_matches;
        }
        return false;
    }

    if (value_type == .unknown) return false;

    // Check if target is a union type and value matches any constituent
    if (target_type == .union_type) {
        for (target_type.union_type) |t| {
            if (value_type.eql(t)) {
                return true;
            }
        }
    }

    // Check if value is union and target matches any constituent
    if (value_type == .union_type) {
        for (value_type.union_type) |t| {
            if (t.eql(target_type)) {
                return true;
            }
        }
    }

    return false;
}

fn checkArrayLiteralAgainstType(value: *const Expr, expected_type: Type, env: *TypeEnvironment) !void {
    const elements = value.array_literal.elements;
    const expected_element = expected_type.array.*;
    value.array_literal.resolved_element_type.* = expected_element;
    value.array_literal.resolved_array_type.* = expected_type;

    for (elements, 0..) |element, index| {
        if (element.* == .array_literal and expected_element == .array) {
            try checkArrayLiteralAgainstType(element, expected_element, env);
            continue;
        }

        const actual_type = try inferExpr(element, env);
        if (!isTypeCompatible(actual_type, expected_element) and
            !(expected_element == .float and actual_type == .int))
        {
            var expected_buf: [256]u8 = undefined;
            var actual_buf: [256]u8 = undefined;
            diagPrint(
                "Type error: Array element {d} expects '{s}' but got '{s}'\n",
                .{ index, typeToString(expected_element, &expected_buf), typeToString(actual_type, &actual_buf) },
            );
            return error.TypeError;
        }
    }
}

fn contextualArrayType(expected_type: Type, env: *TypeEnvironment) ?Type {
    const resolved = resolveTypeAlias(expected_type, env);
    return switch (resolved) {
        .array => resolved,
        .optional => |inner| contextualArrayType(inner.*, env),
        .union_type => |members| blk: {
            var candidate: ?Type = null;
            for (members) |member| {
                if (contextualArrayType(member, env)) |array_type| {
                    if (candidate != null and !candidate.?.eql(array_type)) break :blk null;
                    candidate = array_type;
                }
            }
            break :blk candidate;
        },
        else => null,
    };
}

fn inferExprWithExpected(expr: *const Expr, expected_type: Type, env: *TypeEnvironment) !Type {
    const resolved_expected = resolveTypeAlias(expected_type, env);
    if (contextualArrayType(resolved_expected, env)) |array_expected| {
        switch (expr.*) {
            .array_literal => {
                try checkArrayLiteralAgainstType(expr, array_expected, env);
                return array_expected;
            },
            .block => |block| {
                var scoped_env = TypeEnvironment.initScoped(env.allocator, env);
                defer scoped_env.deinit();
                for (block.statements) |*statement| try checkStmt(statement, &scoped_env);
                if (block.return_expr) |return_expr| {
                    return inferExprWithExpected(return_expr, resolved_expected, &scoped_env);
                }
                return .unit;
            },
            .if_expr => |if_expr| {
                const condition_type = try inferExpr(if_expr.condition, env);
                if (condition_type != .bool) {
                    diagPrint("Type error: If condition must be bool\n", .{});
                    return error.TypeError;
                }
                const then_type = try inferExprWithExpected(if_expr.then_block, resolved_expected, env);
                const else_block = if_expr.else_block orelse return .unit;
                const else_type = try inferExprWithExpected(else_block, resolved_expected, env);
                if (!isTypeCompatible(then_type, resolved_expected) or
                    !isTypeCompatible(else_type, resolved_expected))
                {
                    diagPrint("Type error: If branch does not satisfy the expected array-containing type\n", .{});
                    return error.TypeError;
                }
                return resolved_expected;
            },
            .match_expr => |match_expr| {
                const match_type = try inferExpr(match_expr.expr, env);
                if (match_expr.arms.len == 0) return error.TypeError;
                for (match_expr.arms) |arm| {
                    try checkPatternType(arm.pattern, match_type, env);
                    var arm_env = TypeEnvironment.initScoped(env.allocator, env);
                    defer arm_env.deinit();
                    switch (arm.pattern) {
                        .variable => |name| try arm_env.set(name, .{ .typ = match_type, .mutable = false }),
                        .type_pattern => |type_pattern| if (type_pattern.binding) |name| {
                            try arm_env.set(name, .{
                                .typ = resolveTypeAlias(type_pattern.typ, env),
                                .mutable = false,
                            });
                        },
                        .result_pattern => |result_pattern| if (result_pattern.binding) |name| {
                            const resolved_match = resolveTypeAlias(match_type, env);
                            const payload_type = if (resolved_match == .result)
                                resolveTypeAlias(
                                    if (result_pattern.is_ok) resolved_match.result.ok_type.* else resolved_match.result.err_type.*,
                                    env,
                                )
                            else
                                .unknown;
                            try arm_env.set(name, .{ .typ = payload_type, .mutable = false });
                        },
                        else => {},
                    }
                    const arm_type = try inferExprWithExpected(arm.body, resolved_expected, &arm_env);
                    if (!isTypeCompatible(arm_type, resolved_expected)) {
                        diagPrint("Type error: Match arm does not satisfy the expected array type\n", .{});
                        return error.TypeError;
                    }
                }
                try checkMatchExhaustiveness(match_expr, match_type, env);
                return resolved_expected;
            },
            else => {},
        }
    }
    return inferExpr(expr, env);
}

/// Helper to check variable declaration (const or let) with the same type checking logic
fn containsFunctionType(typ: Type) bool {
    return switch (typ) {
        .function => true,
        .array => |element| containsFunctionType(element.*),
        .optional => |inner| containsFunctionType(inner.*),
        .result => |result_type| containsFunctionType(result_type.ok_type.*) or containsFunctionType(result_type.err_type.*),
        .future => |inner| containsFunctionType(inner.*),
        .union_type => |members| for (members) |member| {
            if (containsFunctionType(member)) break true;
        } else false,
        .generic_instance => |instance| for (instance.type_args) |argument| {
            if (containsFunctionType(argument)) break true;
        } else false,
        else => false,
    };
}

fn checkFunctionArgument(arg_type: Type) error{TypeError}!void {
    if (!containsFunctionType(arg_type)) return;
    const resolved = arg_type;
    if (resolved == .function) {
        if (!resolved.function.top_level) {
            diagPrint("Type error: Only top-level functions can be passed as arguments\n", .{});
            return error.TypeError;
        }
        return;
    }
    diagPrint("Type error: Aggregates containing function values cannot be passed as arguments\n", .{});
    return error.TypeError;
}

fn checkFunctionValueStorage(name: []const u8, value: *const Expr, typ: Type) error{TypeError}!void {
    const direct_local_alias = typ == .function and value.* == .variable;
    if (containsFunctionType(typ) and !direct_local_alias) {
        diagPrint(
            "Type error: Function values may only be stored directly in local aliases (variable '{s}')\n",
            .{name},
        );
        return error.TypeError;
    }
}

fn checkVarDecl(name: []const u8, value: *const Expr, type_annotation: ?Type, mutable: bool, env: *TypeEnvironment) !void {
    // If type annotation is provided, check it matches the value type
    if (type_annotation) |annotated_type| {
        // Resolve type alias
        const resolved_type = resolveTypeAlias(annotated_type, env);

        const value_type = try inferExprWithExpected(value, resolved_type, env);
        try checkFunctionValueStorage(name, value, value_type);

        // Allow null assignment to optional types
        if (value_type == .unknown and resolved_type == .optional) {
            try env.set(name, .{ .typ = resolved_type, .mutable = mutable });
            return;
        }
        // Allow assigning non-optional value to optional type
        if (resolved_type == .optional) {
            const inner_type = resolved_type.optional.*;
            if (inner_type.eql(value_type)) {
                try env.set(name, .{ .typ = resolved_type, .mutable = mutable });
                return;
            }
        }
        // Check union type compatibility
        if (isTypeCompatible(value_type, resolved_type)) {
            try env.set(name, .{ .typ = resolved_type, .mutable = mutable });
            return;
        }
        // Allow implicit int->float conversion
        if (resolved_type == .float and value_type == .int) {
            try env.set(name, .{ .typ = .float, .mutable = mutable });
            return;
        }
        var buf1: [256]u8 = undefined;
        var buf2: [256]u8 = undefined;
        diagPrintSpan("Type error: Variable '{s}' declared as '{s}' but initialized with '{s}'\n", .{ name, typeToString(resolved_type, &buf1), typeToString(value_type, &buf2) }, exprSpan(value));
        return error.TypeError;
    } else {
        // No type annotation, use inferred type
        const value_type = try inferExpr(value, env);
        try checkFunctionValueStorage(name, value, value_type);
        try env.set(name, .{ .typ = value_type, .mutable = mutable });
    }
}

fn statementAlwaysReturns(statement: Stmt) bool {
    return switch (statement) {
        .return_stmt => true,
        .expr_stmt => |expr| expressionAlwaysReturns(expr),
        else => false,
    };
}

fn expressionAlwaysReturns(expr: *const Expr) bool {
    return switch (expr.*) {
        .block => |block| blk: {
            for (block.statements) |statement| {
                if (statementAlwaysReturns(statement)) break :blk true;
            }
            if (block.return_expr) |return_expr| {
                break :blk expressionAlwaysReturns(return_expr);
            }
            break :blk false;
        },
        .if_expr => |if_expr| if_expr.else_block != null and
            expressionAlwaysReturns(if_expr.then_block) and
            expressionAlwaysReturns(if_expr.else_block.?),
        .match_expr => |match_expr| blk: {
            if (match_expr.arms.len == 0) break :blk false;
            for (match_expr.arms) |arm| {
                if (!expressionAlwaysReturns(arm.body)) break :blk false;
            }
            break :blk true;
        },
        else => false,
    };
}

pub fn checkStmt(stmt: *const Stmt, env: *TypeEnvironment) error{ TypeError, UndefinedVariable, OutOfMemory }!void {
    switch (stmt.*) {
        .const_decl => |decl| {
            try checkVarDecl(decl.name, decl.value, decl.type_annotation, false, env);
        },
        .let_decl => |decl| {
            try checkVarDecl(decl.name, decl.value, decl.type_annotation, true, env);
        },
        .fn_decl => |decl| {
            // Check if this is a generic function
            if (decl.type_params.len > 0) {
                // Convert user_type references to generic_param if they match type parameter names
                var generic_params = try env.allocator.alloc(Parameter, decl.parameters.len);
                try env.allocated_params.append(env.allocator, generic_params);

                for (decl.parameters, 0..) |param, i| {
                    const converted_type = convertToGenericType(param.typ, decl.type_params);
                    generic_params[i] = .{
                        .name = param.name,
                        .typ = converted_type,
                    };
                }

                const converted_return = convertToGenericType(decl.return_type, decl.type_params);

                if (containsFunctionType(converted_return)) {
                    diagPrint("Type error: Function '{s}' cannot return a function value\n", .{decl.name});
                    return error.TypeError;
                }

                // Store as generic template with converted types
                try env.setGenericFn(decl.name, .{
                    .type_params = decl.type_params,
                    .parameters = generic_params,
                    .return_type = converted_return,
                    .body = decl.body,
                    .is_async = decl.is_async,
                });
                return;
            }

            // Non-generic function - check immediately
            // Extract parameter types and resolve aliases
            var param_types = try env.allocator.alloc(Type, decl.parameters.len);
            try env.allocated_slices.append(env.allocator, param_types);

            for (decl.parameters, 0..) |param, i| {
                param_types[i] = resolveTypeAlias(param.typ, env);
            }

            // Resolve return type alias
            const resolved_return_type = resolveTypeAlias(decl.return_type, env);

            // Async functions return a Future of their declared return type.
            const effective_return_type: Type = if (decl.is_async) blk: {
                const inner_type = try env.allocator.create(Type);
                inner_type.* = resolved_return_type;
                try env.allocated_types.append(env.allocator, inner_type);
                break :blk Type{ .future = inner_type };
            } else resolved_return_type;

            // Functions cannot return function values yet.
            if (containsFunctionType(resolved_return_type)) {
                diagPrint("Type error: Function '{s}' cannot return a function value\n", .{decl.name});
                return error.TypeError;
            }

            // Register function signature
            try env.setFn(decl.name, .{
                .param_types = param_types,
                .return_type = effective_return_type,
                .is_top_level = env.parent == null,
            });

            // Type check function body in new scope with parameters
            var fn_env = TypeEnvironment.initScoped(env.allocator, env);
            defer fn_env.deinit();
            // Function bodies cannot target a loop surrounding the declaration.
            fn_env.loop_depth = 0;
            fn_env.expected_return_type = resolved_return_type;
            fn_env.in_async_function = decl.is_async;

            var capture_scope: ?*TypeEnvironment = env;
            while (capture_scope) |scope| : (capture_scope = scope.parent) {
                var captured_variables = scope.types.iterator();
                while (captured_variables.next()) |entry| {
                    if (fn_env.types.contains(entry.key_ptr.*)) continue;
                    try fn_env.set(entry.key_ptr.*, .{
                        .typ = entry.value_ptr.typ,
                        .mutable = false,
                    });
                }
            }

            for (decl.parameters, 0..) |param, i| {
                try fn_env.set(param.name, .{ .typ = param_types[i], .mutable = false });
            }

            const body_type = try inferExprWithExpected(decl.body, resolved_return_type, &fn_env);

            if (!isTypeCompatible(body_type, resolved_return_type) and !expressionAlwaysReturns(decl.body)) {
                var buf1: [256]u8 = undefined;
                var buf2: [256]u8 = undefined;
                diagPrintSpan("Type error: Function '{s}' declared to return '{s}' but body returns '{s}'\n", .{ decl.name, typeToString(resolved_return_type, &buf1), typeToString(body_type, &buf2) }, decl.span);
                return error.TypeError;
            }
        },
        .type_alias => |alias| {
            // Store the type alias
            try env.setTypeAlias(alias.name, alias.target_type);
        },
        .import_stmt => |import| {
            // Module imports are handled at a higher level (in main.zig)
            // The actual module statements will be processed individually
            _ = import;
        },
        .struct_decl => |decl| {
            // Check if this is a generic struct
            if (decl.type_params.len > 0) {
                // Convert user_type references to generic_param in fields
                var generic_fields = try env.allocator.alloc(FieldDecl, decl.fields.len);
                try env.allocated_fields.append(env.allocator, generic_fields);

                for (decl.fields, 0..) |field, i| {
                    const converted_type = convertToGenericType(field.typ, decl.type_params);
                    generic_fields[i] = .{
                        .name = field.name,
                        .typ = converted_type,
                    };
                }

                // Store as generic template with converted types
                try env.setGenericStruct(decl.name, .{
                    .type_params = decl.type_params,
                    .fields = generic_fields,
                    .methods = decl.methods,
                });
                return;
            }

            // Non-generic struct - check immediately
            // Create a field map for this struct with resolved types
            var fields = std.StringHashMap(Type).init(env.allocator);
            for (decl.fields) |field| {
                const resolved_field_type = resolveTypeAlias(field.typ, env);
                try fields.put(field.name, resolved_field_type);
            }

            // Create an empty method map
            const methods = std.StringHashMap(MethodSignature).init(env.allocator);

            // Register struct definition BEFORE checking method bodies
            // so that methods can reference the struct type
            try env.setStruct(decl.name, .{ .fields = fields, .methods = methods });

            // Now type check and add methods
            for (decl.methods) |method| {
                // Validate method: first parameter must be 'self'
                if (method.parameters.len == 0 or !std.mem.eql(u8, method.parameters[0].name, "self")) {
                    diagPrint("Type error: Method '{s}' must have 'self' as first parameter\n", .{method.name});
                    return error.TypeError;
                }

                // Build parameter type array
                const param_types = try env.allocator.alloc(Type, method.parameters.len);
                for (method.parameters, 0..) |param, i| {
                    param_types[i] = param.typ;
                }
                try env.allocated_slices.append(env.allocator, param_types);

                // Type check method body in a scoped environment
                var method_env = TypeEnvironment.initScoped(env.allocator, env);
                defer method_env.deinit();
                method_env.loop_depth = 0;
                method_env.expected_return_type = method.return_type;

                for (method.parameters, 0..) |param, param_index| {
                    // `self` is mutable so methods can assign to its fields;
                    // other parameters are immutable like function params.
                    try method_env.set(param.name, .{ .typ = param.typ, .mutable = param_index == 0 });
                }

                const body_type = try inferExprWithExpected(method.body, method.return_type, &method_env);

                if (!isTypeCompatible(body_type, method.return_type) and !expressionAlwaysReturns(method.body)) {
                    var buf1: [256]u8 = undefined;
                    var buf2: [256]u8 = undefined;
                    diagPrintSpan("Type error: Method '{s}' declared to return '{s}' but body returns '{s}'\n", .{ method.name, typeToString(method.return_type, &buf1), typeToString(body_type, &buf2) }, method.span);
                    return error.TypeError;
                }

                // Get the struct definition and add the method to it
                var struct_def = env.structs.getPtr(decl.name).?;
                try struct_def.methods.put(method.name, .{
                    .param_types = param_types,
                    .return_type = method.return_type,
                    .body = method.body,
                });
            }
        },
        .return_stmt => |maybe_expr| {
            const expected_type = env.expected_return_type orelse {
                diagPrint("Type error: 'return' can only be used inside a function or method\n", .{});
                return error.TypeError;
            };

            if (maybe_expr) |expr| {
                const actual_type = try inferExprWithExpected(expr, expected_type, env);
                if (!isTypeCompatible(actual_type, expected_type)) {
                    var expected_buf: [256]u8 = undefined;
                    var actual_buf: [256]u8 = undefined;
                    diagPrint(
                        "Type error: Return expects '{s}' but got '{s}'\n",
                        .{ typeToString(expected_type, &expected_buf), typeToString(actual_type, &actual_buf) },
                    );
                    return error.TypeError;
                }
            } else if (expected_type != .unit) {
                var expected_buf: [256]u8 = undefined;
                diagPrint("Type error: Bare return cannot satisfy return type '{s}'\n", .{typeToString(expected_type, &expected_buf)});
                return error.TypeError;
            }
        },
        .break_stmt => {
            if (env.loop_depth == 0) {
                diagPrint("Type error: 'break' can only be used inside a loop\n", .{});
                return error.TypeError;
            }
        },
        .continue_stmt => {
            if (env.loop_depth == 0) {
                diagPrint("Type error: 'continue' can only be used inside a loop\n", .{});
                return error.TypeError;
            }
        },
        .expr_stmt => |expr| {
            _ = try inferExpr(expr, env);
        },
    }
}

fn assignmentRootName(expr: *const Expr) ?[]const u8 {
    return switch (expr.*) {
        .variable => |name| name,
        .field_access => |access| assignmentRootName(access.object),
        .array_access => |access| assignmentRootName(access.array),
        else => null,
    };
}

fn requireMutableTarget(expr: *const Expr, env: *TypeEnvironment) !void {
    const name = assignmentRootName(expr) orelse {
        diagPrintSpan("Type error: Assignment target is not backed by a variable\n", .{}, exprSpan(expr));
        return error.TypeError;
    };
    const variable = env.get(name) orelse return error.UndefinedVariable;
    if (!variable.mutable) {
        diagPrintSpan("Type error: Cannot mutate const variable '{s}'\n", .{name}, exprSpan(expr));
        return error.TypeError;
    }
}

fn checkPatternType(pattern: Expr.Pattern, match_type: Type, env: *TypeEnvironment) !void {
    switch (pattern) {
        .wildcard, .variable => {},
        .type_pattern => |type_pattern| {
            const pattern_type = resolveTypeAlias(type_pattern.typ, env);
            if (!isTypeCompatible(pattern_type, match_type)) {
                var pattern_buf: [256]u8 = undefined;
                var match_buf: [256]u8 = undefined;
                diagPrint(
                    "Type error: Type pattern '{s}' cannot match value type '{s}'\n",
                    .{ typeToString(pattern_type, &pattern_buf), typeToString(match_type, &match_buf) },
                );
                return error.TypeError;
            }
        },
        .range => {
            if (match_type != .int) {
                diagPrint("Type error: Range patterns can only match int values\n", .{});
                return error.TypeError;
            }
        },
        .result_pattern => |result_pattern| {
            const resolved_match = resolveTypeAlias(match_type, env);
            if (resolved_match != .result) {
                diagPrint("Type error: ok()/err() patterns can only match Result values\n", .{});
                return error.TypeError;
            }
            if (result_pattern.binding != null) {
                const payload_type = resolveTypeAlias(
                    if (result_pattern.is_ok) resolved_match.result.ok_type.* else resolved_match.result.err_type.*,
                    env,
                );
                if (payload_type == .unknown) {
                    diagPrint("Type error: Cannot bind payload of an unconstrained Result side\n", .{});
                    return error.TypeError;
                }
            }
        },
        .literal => |literal| {
            const literal_type: Type = switch (literal) {
                .int => .int,
                .float => .float,
                .string => .string,
                .bool => .bool,
                .unit => .unit,
                .null_value => .unknown,
                .struct_instance, .array, .function_ref, .result_ok, .result_err, .future => return error.TypeError,
            };
            const null_matches = literal == .null_value and
                (match_type == .optional or match_type == .unknown);
            if (!null_matches and !isTypeCompatible(literal_type, match_type)) {
                var literal_buf: [256]u8 = undefined;
                var match_buf: [256]u8 = undefined;
                diagPrint(
                    "Type error: Pattern type '{s}' cannot match value type '{s}'\n",
                    .{ typeToString(literal_type, &literal_buf), typeToString(match_type, &match_buf) },
                );
                return error.TypeError;
            }
        },
    }
}

const MatchInterval = struct {
    start: i128,
    end: i128,
};

fn patternInterval(pattern: Expr.Pattern) ?MatchInterval {
    return switch (pattern) {
        .literal => |literal| switch (literal) {
            .int => |value| .{ .start = value, .end = value },
            else => null,
        },
        .range => |range| blk: {
            const start: i128 = range.start;
            const end: i128 = if (range.inclusive) range.end else @as(i128, range.end) - 1;
            break :blk if (start <= end) .{ .start = start, .end = end } else null;
        },
        else => null,
    };
}

fn intervalLessThan(_: void, left: MatchInterval, right: MatchInterval) bool {
    return left.start < right.start or (left.start == right.start and left.end < right.end);
}

fn intervalCovered(interval: MatchInterval, covered: []const MatchInterval) bool {
    var cursor = interval.start;
    for (covered) |item| {
        if (item.end < cursor) continue;
        if (item.start > cursor) return false;
        cursor = item.end + 1;
        if (cursor > interval.end) return true;
    }
    return false;
}

fn addCoveredInterval(covered: *std.ArrayList(MatchInterval), allocator: std.mem.Allocator, interval: MatchInterval) !void {
    try covered.append(allocator, interval);
    std.mem.sort(MatchInterval, covered.items, {}, intervalLessThan);
    var merged_len: usize = 0;
    for (covered.items) |item| {
        if (merged_len == 0 or item.start > covered.items[merged_len - 1].end + 1) {
            covered.items[merged_len] = item;
            merged_len += 1;
        } else if (item.end > covered.items[merged_len - 1].end) {
            covered.items[merged_len - 1].end = item.end;
        }
    }
    covered.shrinkRetainingCapacity(merged_len);
}

fn checkMatchExhaustiveness(match_expr: Expr.Match, match_type: Type, env: *TypeEnvironment) !void {
    const allocator = env.allocator;
    var intervals = try std.ArrayList(MatchInterval).initCapacity(allocator, match_expr.arms.len);
    defer intervals.deinit(allocator);
    var strings = std.StringHashMap(void).init(allocator);
    defer strings.deinit();
    var floats = std.AutoHashMap(u64, void).init(allocator);
    defer floats.deinit();

    var has_catch_all = false;
    var has_true = false;
    var has_false = false;
    var has_null = false;
    var has_full_type_pattern = false;
    var has_optional_payload = false;
    var has_ok = false;
    var has_err = false;
    const covered_union_members = if (match_type == .union_type)
        try allocator.alloc(bool, match_type.union_type.len)
    else
        null;
    defer if (covered_union_members) |members| allocator.free(members);
    if (covered_union_members) |members| @memset(members, false);
    const integer_domain = MatchInterval{ .start = std.math.minInt(i64), .end = std.math.maxInt(i64) };

    for (match_expr.arms, 0..) |arm, index| {
        const domain_complete = has_catch_all or
            (match_type == .bool and has_true and has_false) or
            (match_type == .int and intervalCovered(integer_domain, intervals.items)) or
            has_full_type_pattern or
            (match_type == .optional and has_null and has_optional_payload) or
            (match_type == .result and has_ok and has_err) or
            (covered_union_members != null and blk: {
                for (covered_union_members.?) |covered| {
                    if (!covered) break :blk false;
                }
                break :blk true;
            });
        if (domain_complete) {
            diagPrint("Type error: Match arm {d} is unreachable because earlier patterns are exhaustive\n", .{index + 1});
            return error.TypeError;
        }

        switch (arm.pattern) {
            .wildcard, .variable => has_catch_all = true,
            .type_pattern => |type_pattern| {
                const pattern_type = resolveTypeAlias(type_pattern.typ, env);
                var newly_covered = false;
                if (pattern_type.eql(match_type)) {
                    has_full_type_pattern = true;
                    newly_covered = true;
                }
                if (match_type == .optional and pattern_type.eql(match_type.optional.*)) {
                    has_optional_payload = true;
                    newly_covered = true;
                }
                if (covered_union_members) |members| {
                    for (match_type.union_type, 0..) |member, member_index| {
                        if (!members[member_index] and isTypeCompatible(member, pattern_type)) {
                            members[member_index] = true;
                            newly_covered = true;
                        }
                    }
                }
                if (!newly_covered) {
                    diagPrint("Type error: Match arm {d} is already covered by earlier type patterns\n", .{index + 1});
                    return error.TypeError;
                }
            },
            .result_pattern => |result_pattern| {
                if (result_pattern.is_ok) {
                    if (has_ok) {
                        diagPrint("Type error: Match arm {d} duplicates an earlier ok() pattern\n", .{index + 1});
                        return error.TypeError;
                    }
                    has_ok = true;
                } else {
                    if (has_err) {
                        diagPrint("Type error: Match arm {d} duplicates an earlier err() pattern\n", .{index + 1});
                        return error.TypeError;
                    }
                    has_err = true;
                }
            },
            .range => {
                const interval = patternInterval(arm.pattern) orelse {
                    diagPrint("Type error: Match arm {d} has an empty integer range\n", .{index + 1});
                    return error.TypeError;
                };
                if (intervalCovered(interval, intervals.items)) {
                    diagPrint("Type error: Match arm {d} is already covered by earlier integer patterns\n", .{index + 1});
                    return error.TypeError;
                }
                try addCoveredInterval(&intervals, allocator, interval);
            },
            .literal => |literal| switch (literal) {
                .int => {
                    const interval = patternInterval(arm.pattern).?;
                    if (intervalCovered(interval, intervals.items)) {
                        diagPrint("Type error: Match arm {d} duplicates an earlier integer pattern\n", .{index + 1});
                        return error.TypeError;
                    }
                    try addCoveredInterval(&intervals, allocator, interval);
                },
                .bool => |value| {
                    const seen = if (value) has_true else has_false;
                    if (seen) {
                        diagPrint("Type error: Match arm {d} duplicates an earlier boolean pattern\n", .{index + 1});
                        return error.TypeError;
                    }
                    if (value) has_true = true else has_false = true;
                },
                .null_value => {
                    if (has_null) {
                        diagPrint("Type error: Match arm {d} duplicates an earlier null pattern\n", .{index + 1});
                        return error.TypeError;
                    }
                    has_null = true;
                },
                .string => |value| {
                    if (strings.contains(value)) {
                        diagPrint("Type error: Match arm {d} duplicates an earlier string pattern\n", .{index + 1});
                        return error.TypeError;
                    }
                    try strings.put(value, {});
                },
                .float => |value| {
                    const bits: u64 = if (value == 0.0) 0 else @bitCast(value);
                    if (floats.contains(bits)) {
                        diagPrint("Type error: Match arm {d} duplicates an earlier float pattern\n", .{index + 1});
                        return error.TypeError;
                    }
                    try floats.put(bits, {});
                },
                .unit, .struct_instance, .array, .result_ok, .result_err, .future => {},
                .function_ref => return error.TypeError,
            },
        }
    }

    const exhaustive = has_catch_all or
        (match_type == .bool and has_true and has_false) or
        (match_type == .int and intervalCovered(integer_domain, intervals.items)) or
        has_full_type_pattern or
        (match_type == .optional and has_null and has_optional_payload) or
        (match_type == .result and has_ok and has_err) or
        (covered_union_members != null and blk: {
            for (covered_union_members.?) |covered| {
                if (!covered) break :blk false;
            }
            break :blk true;
        });
    if (!exhaustive) {
        diagPrint("Type error: Match expression is not exhaustive; add a wildcard or variable arm\n", .{});
        return error.TypeError;
    }
}

fn isPrintableScalarType(typ: Type) bool {
    return typ == .int or typ == .float or typ == .string or typ == .bool;
}

fn isPrintableAggregateType(typ: Type, env: *TypeEnvironment) bool {
    return isPrintableAggregateTypeDepth(typ, env, 0);
}

fn isPrintableAggregateTypeDepth(typ: Type, env: *TypeEnvironment, depth: usize) bool {
    if (depth >= 32) return false;
    const resolved = resolveTypeAlias(typ, env);
    if (isPrintableScalarType(resolved)) return true;
    if (resolved == .array) return isPrintableAggregateTypeDepth(resolved.array.*, env, depth + 1);
    if (resolved == .optional) return isPrintableAggregateTypeDepth(resolved.optional.*, env, depth + 1);
    if (resolved == .future) return isPrintableAggregateTypeDepth(resolved.future.*, env, depth + 1);
    if (resolved == .union_type) {
        for (resolved.union_type) |member| {
            if (!isPrintableAggregateTypeDepth(member, env, depth + 1)) return false;
        }
        return true;
    }
    if (resolved == .result) {
        const ok_printable = resolveTypeAlias(resolved.result.ok_type.*, env) == .unknown or
            isPrintableAggregateTypeDepth(resolved.result.ok_type.*, env, depth + 1);
        const err_printable = resolveTypeAlias(resolved.result.err_type.*, env) == .unknown or
            isPrintableAggregateTypeDepth(resolved.result.err_type.*, env, depth + 1);
        return ok_printable and err_printable;
    }
    if (resolved == .user_type) {
        const definition = env.structs.get(resolved.user_type) orelse return false;
        var fields = definition.fields.iterator();
        while (fields.next()) |field| {
            if (!isPrintableAggregateTypeDepth(field.value_ptr.*, env, depth + 1)) return false;
        }
        return true;
    }
    if (resolved == .generic_instance) {
        const template = env.generic_structs.get(resolved.generic_instance.base_type) orelse return false;
        for (template.fields) |field| {
            var field_type = field.typ;
            if (field_type == .generic_param) {
                for (template.type_params, 0..) |parameter, index| {
                    if (index < resolved.generic_instance.type_args.len and
                        std.mem.eql(u8, parameter, field_type.generic_param))
                    {
                        field_type = resolved.generic_instance.type_args[index];
                        break;
                    }
                }
            }
            if (!isPrintableAggregateTypeDepth(field_type, env, depth + 1)) return false;
        }
        return true;
    }
    return false;
}

pub fn inferExpr(expr: *const Expr, env: *TypeEnvironment) error{ TypeError, UndefinedVariable, OutOfMemory }!Type {
    switch (expr.*) {
        .int_literal => return .int,
        .float_literal => return .float,
        .string_literal => return .string,
        .bool_literal => return .bool,
        .null_literal => {
            // Null has no standalone payload type; expected-type positions
            // restrict this internal marker to optionals.
            return .unknown;
        },
        .variable => |name| {
            if (env.getType(name)) |typ| {
                return typ;
            }
            if (env.getFn(name)) |signature| {
                const parameter_types = try env.allocator.dupe(Type, signature.param_types);
                try env.allocated_slices.append(env.allocator, parameter_types);
                const return_type = try env.allocator.create(Type);
                return_type.* = signature.return_type;
                try env.allocated_types.append(env.allocator, return_type);
                return .{ .function = .{
                    .parameter_types = parameter_types,
                    .return_type = return_type,
                    .top_level = signature.is_top_level,
                } };
            }
            diagPrintSpan("Type error: Undefined variable '{s}'\n", .{name}, exprSpan(expr));
            return error.UndefinedVariable;
        },
        .unary => |un| {
            const operand_type = try inferExpr(un.operand, env);

            switch (un.op) {
                .logical_not => {
                    if (operand_type != .bool) {
                        var buf: [256]u8 = undefined;
                        diagPrint("Type error: Logical NOT requires bool operand, got '{s}'\n", .{typeToString(operand_type, &buf)});
                        return error.TypeError;
                    }
                    return .bool;
                },
                .negate => {
                    if (!operand_type.isNumeric()) {
                        var buf: [256]u8 = undefined;
                        diagPrint("Type error: Negation requires numeric operand, got '{s}'\n", .{typeToString(operand_type, &buf)});
                        return error.TypeError;
                    }
                    return operand_type;
                },
                .bit_not => {
                    if (operand_type != .int) {
                        var buf: [256]u8 = undefined;
                        diagPrint("Type error: Bitwise NOT requires int operand, got '{s}'\n", .{typeToString(operand_type, &buf)});
                        return error.TypeError;
                    }
                    return .int;
                },
            }
        },
        .optional_unwrap => |optional_expr| {
            const optional_type = try inferExpr(optional_expr, env);
            return switch (optional_type) {
                .optional => |inner| inner.*,
                else => {
                    var buf: [256]u8 = undefined;
                    diagPrint("Type error: Postfix '!' requires an optional value, got '{s}'\n", .{typeToString(optional_type, &buf)});
                    return error.TypeError;
                },
            };
        },
        .optional_propagate => |optional_expr| {
            const optional_type = resolveTypeAlias(try inferExpr(optional_expr, env), env);
            const return_type = env.expected_return_type orelse {
                diagPrint("Type error: Propagation is only valid inside a function with an optional or result return type\n", .{});
                return error.TypeError;
            };
            const resolved_return_type = resolveTypeAlias(return_type, env);
            switch (optional_type) {
                .optional => {
                    if (resolved_return_type != .optional or
                        !isTypeCompatible(optional_type.optional.*, resolved_return_type.optional.*))
                    {
                        diagPrint("Type error: Optional propagation requires a compatible optional function return type\n", .{});
                        return error.TypeError;
                    }
                    return optional_type.optional.*;
                },
                .result => {
                    if (resolved_return_type != .result or
                        !isTypeCompatible(optional_type.result.err_type.*, resolved_return_type.result.err_type.*) or
                        !isTypeCompatible(optional_type.result.ok_type.*, resolved_return_type.result.ok_type.*))
                    {
                        diagPrint("Type error: Result propagation requires a compatible result function return type\n", .{});
                        return error.TypeError;
                    }
                    return optional_type.result.ok_type.*;
                },
                else => {
                    diagPrint("Type error: Propagation requires an optional or result value\n", .{});
                    return error.TypeError;
                },
            }
        },
        .result_ok => |payload_expr| {
            const payload_type = try inferExpr(payload_expr, env);
            const root = env.rootEnv();
            const ok_type = try root.allocator.create(Type);
            ok_type.* = payload_type;
            try root.allocated_types.append(root.allocator, ok_type);
            const err_type = try root.allocator.create(Type);
            err_type.* = .unknown;
            try root.allocated_types.append(root.allocator, err_type);
            return Type{ .result = .{ .ok_type = ok_type, .err_type = err_type } };
        },
        .result_err => |payload_expr| {
            const payload_type = try inferExpr(payload_expr, env);
            const root = env.rootEnv();
            const ok_type = try root.allocator.create(Type);
            ok_type.* = .unknown;
            try root.allocated_types.append(root.allocator, ok_type);
            const err_type = try root.allocator.create(Type);
            err_type.* = payload_type;
            try root.allocated_types.append(root.allocator, err_type);
            return Type{ .result = .{ .ok_type = ok_type, .err_type = err_type } };
        },
        .await_expr => |future_expr| {
            if (!env.in_async_function and env.expected_return_type != null) {
                diagPrint("Type error: 'await' is only valid inside an async function\n", .{});
                return error.TypeError;
            }
            const future_type = resolveTypeAlias(try inferExpr(future_expr, env), env);
            if (future_type != .future) {
                var buf: [256]u8 = undefined;
                diagPrint("Type error: 'await' requires a Future value, got '{s}'\n", .{typeToString(future_type, &buf)});
                return error.TypeError;
            }
            return future_type.future.*;
        },
        .optional_coalesce => |coalesce| {
            const optional_type = try inferExpr(coalesce.optional, env);
            const fallback_type = try inferExpr(coalesce.fallback, env);
            if (optional_type == .unknown) return fallback_type;
            const inner_type = switch (optional_type) {
                .optional => |inner| inner.*,
                else => {
                    var buf: [256]u8 = undefined;
                    diagPrint("Type error: Left operand of '??' must be optional, got '{s}'\n", .{typeToString(optional_type, &buf)});
                    return error.TypeError;
                },
            };
            if (!isTypeCompatible(fallback_type, inner_type)) {
                var expected_buf: [256]u8 = undefined;
                var actual_buf: [256]u8 = undefined;
                diagPrint(
                    "Type error: Fallback for '??' expects '{s}' but got '{s}'\n",
                    .{ typeToString(inner_type, &expected_buf), typeToString(fallback_type, &actual_buf) },
                );
                return error.TypeError;
            }
            return inner_type;
        },
        .binary => |bin| {
            const left_type = try inferExpr(bin.left, env);
            const right_type = try inferExpr(bin.right, env);

            // Check if operation is valid for these types
            switch (bin.op) {
                .add => {
                    // String concatenation
                    if (left_type == .string and right_type == .string) {
                        return .string;
                    }
                    // Numeric addition
                    if (!left_type.isNumeric()) {
                        var buf: [256]u8 = undefined;
                        diagPrint("Type error: Cannot perform arithmetic on type '{s}'\n", .{typeToString(left_type, &buf)});
                        return error.TypeError;
                    }
                    if (!right_type.isNumeric()) {
                        var buf: [256]u8 = undefined;
                        diagPrint("Type error: Cannot perform arithmetic on type '{s}'\n", .{typeToString(right_type, &buf)});
                        return error.TypeError;
                    }
                    // Implicit conversion: int + float -> float
                    if (left_type == .float or right_type == .float) {
                        return .float;
                    }
                    return .int;
                },
                .sub, .mul, .div, .mod, .pow => {
                    // Arithmetic operations require numeric types
                    if (!left_type.isNumeric()) {
                        var buf: [256]u8 = undefined;
                        diagPrint("Type error: Cannot perform arithmetic on type '{s}'\n", .{typeToString(left_type, &buf)});
                        return error.TypeError;
                    }
                    if (!right_type.isNumeric()) {
                        var buf: [256]u8 = undefined;
                        diagPrint("Type error: Cannot perform arithmetic on type '{s}'\n", .{typeToString(right_type, &buf)});
                        return error.TypeError;
                    }

                    // Implicit conversion: int + float -> float
                    if (left_type == .float or right_type == .float) {
                        return .float;
                    }

                    return .int;
                },
                .equal, .not_equal => {
                    if (left_type == .function or right_type == .function) {
                        diagPrint("Type error: Function values are not comparable\n", .{});
                        return error.TypeError;
                    }
                    // Allow null comparison with optional types
                    if (left_type == .unknown or right_type == .unknown) {
                        // One side is null, the other should be optional or also null
                        if (left_type == .unknown and right_type == .unknown) {
                            return .bool; // null == null
                        }
                        const non_null_type = if (left_type == .unknown) right_type else left_type;
                        // Check if non-null type is optional or we're comparing with a variable that could be optional
                        switch (non_null_type) {
                            .optional => return .bool,
                            else => {
                                var buf: [256]u8 = undefined;
                                diagPrint("Type error: Cannot compare null with non-optional type '{s}'\n", .{typeToString(non_null_type, &buf)});
                                return error.TypeError;
                            },
                        }
                    }
                    // Equality works on same types. Result values built with
                    // ok()/err() have one unconstrained side, which compares
                    // equal to any concrete result type with a matching side.
                    const result_compatible = blk: {
                        if (left_type != .result or right_type != .result) break :blk false;
                        const ok_matches = left_type.result.ok_type.* == .unknown or
                            right_type.result.ok_type.* == .unknown or
                            left_type.result.ok_type.eql(right_type.result.ok_type.*);
                        const err_matches = left_type.result.err_type.* == .unknown or
                            right_type.result.err_type.* == .unknown or
                            left_type.result.err_type.eql(right_type.result.err_type.*);
                        break :blk ok_matches and err_matches;
                    };
                    if (!left_type.eql(right_type) and !result_compatible) {
                        var buf1: [256]u8 = undefined;
                        var buf2: [256]u8 = undefined;
                        diagPrint("Type error: Cannot compare different types '{s}' and '{s}'\n", .{ typeToString(left_type, &buf1), typeToString(right_type, &buf2) });
                        return error.TypeError;
                    }
                    return .bool;
                },
                .less, .less_equal, .greater, .greater_equal => {
                    // Comparison requires numeric types
                    if (!left_type.isNumeric()) {
                        var buf: [256]u8 = undefined;
                        diagPrint("Type error: Cannot compare non-numeric type '{s}'\n", .{typeToString(left_type, &buf)});
                        return error.TypeError;
                    }
                    if (!right_type.isNumeric()) {
                        var buf: [256]u8 = undefined;
                        diagPrint("Type error: Cannot compare non-numeric type '{s}'\n", .{typeToString(right_type, &buf)});
                        return error.TypeError;
                    }
                    return .bool;
                },
                .logical_and, .logical_or => {
                    // Logical operations require bool types
                    if (left_type != .bool) {
                        var buf: [256]u8 = undefined;
                        diagPrint("Type error: Logical operation requires bool, got '{s}'\n", .{typeToString(left_type, &buf)});
                        return error.TypeError;
                    }
                    if (right_type != .bool) {
                        var buf: [256]u8 = undefined;
                        diagPrint("Type error: Logical operation requires bool, got '{s}'\n", .{typeToString(right_type, &buf)});
                        return error.TypeError;
                    }
                    return .bool;
                },
                .bit_and, .bit_or, .bit_xor, .shift_left, .shift_right => {
                    // Bitwise operations require int types
                    if (left_type != .int) {
                        var buf: [256]u8 = undefined;
                        diagPrint("Type error: Bitwise operation requires int, got '{s}'\n", .{typeToString(left_type, &buf)});
                        return error.TypeError;
                    }
                    if (right_type != .int) {
                        var buf: [256]u8 = undefined;
                        diagPrint("Type error: Bitwise operation requires int, got '{s}'\n", .{typeToString(right_type, &buf)});
                        return error.TypeError;
                    }
                    return .int;
                },
            }
        },
        .block => |blk| {
            var scoped_env = TypeEnvironment.initScoped(env.allocator, env);
            defer scoped_env.deinit();

            for (blk.statements) |stmt| {
                try checkStmt(&stmt, &scoped_env);
            }

            if (blk.return_expr) |ret_expr| {
                return try inferExpr(ret_expr, &scoped_env);
            } else {
                return .unit;
            }
        },
        .if_expr => |if_expr| {
            const cond_type = try inferExpr(if_expr.condition, env);
            if (cond_type != .bool) {
                var buf: [256]u8 = undefined;
                diagPrint("Type error: If condition must be bool, got '{s}'\n", .{typeToString(cond_type, &buf)});
                return error.TypeError;
            }

            const then_type = try inferExpr(if_expr.then_block, env);

            if (if_expr.else_block) |else_block| {
                const else_type = try inferExpr(else_block, env);
                if (!then_type.eql(else_type)) {
                    var buf1: [256]u8 = undefined;
                    var buf2: [256]u8 = undefined;
                    diagPrint("Type error: If branches must have same type, got '{s}' and '{s}'\n", .{ typeToString(then_type, &buf1), typeToString(else_type, &buf2) });
                    return error.TypeError;
                }
                return then_type;
            } else {
                if (then_type == .unit) {
                    return .unit;
                } else {
                    var buf: [256]u8 = undefined;
                    diagPrint("Type error: If without else must have unit type in then branch, got '{s}'\n", .{typeToString(then_type, &buf)});
                    return error.TypeError;
                }
            }
        },
        .while_expr => |while_expr| {
            const cond_type = try inferExpr(while_expr.condition, env);
            if (cond_type != .bool) {
                var buf: [256]u8 = undefined;
                diagPrint("Type error: While condition must be bool, got '{s}'\n", .{typeToString(cond_type, &buf)});
                return error.TypeError;
            }

            var loop_env = TypeEnvironment.initScoped(env.allocator, env);
            defer loop_env.deinit();
            loop_env.loop_depth = env.loop_depth + 1;
            _ = try inferExpr(while_expr.body, &loop_env);
            return .unit;
        },
        .assignment => |assign| {
            // Check if variable exists
            const var_info = env.get(assign.name) orelse {
                diagPrint("Type error: Cannot assign to undefined variable '{s}'\n", .{assign.name});
                return error.UndefinedVariable;
            };

            // Check if variable is mutable
            if (!var_info.mutable) {
                diagPrint("Type error: Cannot assign to const variable '{s}'\n", .{assign.name});
                return error.TypeError;
            }

            // Check if value type matches variable type
            const value_type = try inferExprWithExpected(assign.value, var_info.typ, env);

            // Allow null assignment to optional types
            if (value_type == .unknown and var_info.typ == .optional) {
                return .unit;
            }
            // Allow assigning non-optional value to optional type
            if (var_info.typ == .optional) {
                const inner_type = var_info.typ.optional.*;
                if (inner_type.eql(value_type)) {
                    return .unit;
                }
            }

            // Check union type compatibility
            if (isTypeCompatible(value_type, var_info.typ)) {
                return .unit;
            }

            if (!var_info.typ.eql(value_type)) {
                var buf1: [256]u8 = undefined;
                var buf2: [256]u8 = undefined;
                diagPrint("Type error: Cannot assign '{s}' to variable '{s}' of type '{s}'\n", .{ typeToString(value_type, &buf1), assign.name, typeToString(var_info.typ, &buf2) });
                return error.TypeError;
            }

            // Assignment expressions return unit type
            return .unit;
        },
        .fn_call => |call| {
            if (env.getType(call.name)) |callee_type| {
                const resolved_callee_type = resolveTypeAlias(callee_type, env);
                if (resolved_callee_type == .function) {
                    if (call.type_args.len != 0) {
                        diagPrint("Type error: Function values do not accept explicit type arguments\n", .{});
                        return error.TypeError;
                    }
                    const function_type = resolved_callee_type.function;
                    if (call.arguments.len != function_type.parameter_types.len) {
                        diagPrint(
                            "Type error: Function value '{s}' expects {d} arguments but got {d}\n",
                            .{ call.name, function_type.parameter_types.len, call.arguments.len },
                        );
                        return error.TypeError;
                    }
                    for (call.arguments, function_type.parameter_types) |argument, parameter_type| {
                        const argument_type = try inferExprWithExpected(argument, parameter_type, env);
                        try checkFunctionArgument(argument_type);
                        if (!isTypeCompatible(argument_type, parameter_type)) {
                            diagPrint("Type error: Function value argument type does not match its signature\n", .{});
                            return error.TypeError;
                        }
                    }
                    return function_type.return_type.*;
                }
                diagPrint("Type error: Variable '{s}' is not callable\n", .{call.name});
                return error.TypeError;
            }

            if (std.mem.eql(u8, call.name, "print") or std.mem.eql(u8, call.name, "println")) {
                if (call.arguments.len != 1) {
                    diagPrint("Type error: Function '{s}' expects 1 argument but got {d}\n", .{ call.name, call.arguments.len });
                    return error.TypeError;
                }
                const argument_type = try inferExpr(call.arguments[0], env);
                if (!isPrintableAggregateType(argument_type, env)) {
                    var actual_buf: [256]u8 = undefined;
                    diagPrint(
                        "Type error: Function '{s}' cannot print values of type '{s}'\n",
                        .{ call.name, typeToString(argument_type, &actual_buf) },
                    );
                    return error.TypeError;
                }
                return .unit;
            }

            // Numeric helpers are overloaded, but only over a single concrete
            // numeric type. Mixed min/max arguments would otherwise reach the
            // runtime with ambiguous representations.
            if (std.mem.eql(u8, call.name, "abs") or
                std.mem.eql(u8, call.name, "min") or
                std.mem.eql(u8, call.name, "max"))
            {
                const expected_count: usize = if (std.mem.eql(u8, call.name, "abs")) 1 else 2;
                if (call.arguments.len != expected_count) {
                    diagPrint(
                        "Type error: Function '{s}' expects {d} arguments but got {d}\n",
                        .{ call.name, expected_count, call.arguments.len },
                    );
                    return error.TypeError;
                }

                const first_type = try inferExpr(call.arguments[0], env);
                if (!first_type.isNumeric()) {
                    var actual_buf: [256]u8 = undefined;
                    diagPrint(
                        "Type error: Function '{s}' expects numeric arguments, got '{s}'\n",
                        .{ call.name, typeToString(first_type, &actual_buf) },
                    );
                    return error.TypeError;
                }

                if (expected_count == 2) {
                    const second_type = try inferExpr(call.arguments[1], env);
                    if (!first_type.eql(second_type)) {
                        var first_buf: [256]u8 = undefined;
                        var second_buf: [256]u8 = undefined;
                        diagPrint(
                            "Type error: Function '{s}' expects matching numeric types, got '{s}' and '{s}'\n",
                            .{ call.name, typeToString(first_type, &first_buf), typeToString(second_type, &second_buf) },
                        );
                        return error.TypeError;
                    }
                }
                return first_type;
            }

            // Array helpers have dependent types that cannot be represented by
            // the simple builtin signature table. Preserve the input array type
            // and validate its element/index arguments here.
            if (std.mem.eql(u8, call.name, "array_len") or
                std.mem.eql(u8, call.name, "array_push") or
                std.mem.eql(u8, call.name, "array_pop") or
                std.mem.eql(u8, call.name, "array_slice"))
            {
                const expected_count: usize = if (std.mem.eql(u8, call.name, "array_push"))
                    2
                else if (std.mem.eql(u8, call.name, "array_slice"))
                    3
                else
                    1;
                if (call.arguments.len != expected_count) {
                    diagPrint(
                        "Type error: Function '{s}' expects {d} arguments but got {d}\n",
                        .{ call.name, expected_count, call.arguments.len },
                    );
                    return error.TypeError;
                }

                const array_type = try inferExpr(call.arguments[0], env);
                if (array_type != .array) {
                    diagPrint("Type error: Function '{s}' expects an array as its first argument\n", .{call.name});
                    return error.TypeError;
                }

                if (std.mem.eql(u8, call.name, "array_len")) return .int;

                if (std.mem.eql(u8, call.name, "array_push")) {
                    const value_type = try inferExprWithExpected(call.arguments[1], array_type.array.*, env);
                    if (!isTypeCompatible(value_type, array_type.array.*)) {
                        var expected_buf: [256]u8 = undefined;
                        var actual_buf: [256]u8 = undefined;
                        diagPrint(
                            "Type error: array_push expects element type '{s}' but got '{s}'\n",
                            .{ typeToString(array_type.array.*, &expected_buf), typeToString(value_type, &actual_buf) },
                        );
                        return error.TypeError;
                    }
                    return array_type;
                }

                if (std.mem.eql(u8, call.name, "array_slice")) {
                    const start_type = try inferExpr(call.arguments[1], env);
                    const end_type = try inferExpr(call.arguments[2], env);
                    if (start_type != .int or end_type != .int) {
                        diagPrint("Type error: array_slice bounds must be int values\n", .{});
                        return error.TypeError;
                    }
                }
                return array_type;
            }

            // Check if it's a generic function call with type arguments
            if (call.type_args.len > 0) {
                // Look up generic template
                const template = env.getGenericFn(call.name) orelse {
                    diagPrint("Type error: Undefined generic function '{s}'\n", .{call.name});
                    return error.UndefinedVariable;
                };

                // Validate type argument count
                if (call.type_args.len != template.type_params.len) {
                    diagPrint("Type error: Generic function '{s}' expects {d} type arguments but got {d}\n", .{ call.name, template.type_params.len, call.type_args.len });
                    return error.TypeError;
                }

                // Substitute type parameters with type arguments
                var param_types = try env.allocator.alloc(Type, template.parameters.len);
                for (template.parameters, 0..) |param, i| {
                    param_types[i] = try substituteTypeAlloc(env.allocator, param.typ, template.type_params, call.type_args, env);
                }

                const substituted_return = try substituteTypeAlloc(env.allocator, template.return_type, template.type_params, call.type_args, env);
                // Async generic functions return a Future of the substituted return type.
                const return_type: Type = if (template.is_async) blk: {
                    const root = env.rootEnv();
                    const inner_type = try root.allocator.create(Type);
                    inner_type.* = substituted_return;
                    try root.allocated_types.append(root.allocator, inner_type);
                    break :blk Type{ .future = inner_type };
                } else substituted_return;

                // Check argument count and types
                if (call.arguments.len != param_types.len) {
                    diagPrint("Type error: Function '{s}' expects {d} arguments but got {d}\n", .{ call.name, param_types.len, call.arguments.len });
                    env.allocator.free(param_types);
                    return error.TypeError;
                }

                for (call.arguments, 0..) |arg, i| {
                    const arg_type = try inferExprWithExpected(arg, param_types[i], env);
                    if (containsFunctionType(arg_type)) {
                        diagPrint("Type error: Functions cannot be passed to generic functions yet\n", .{});
                        env.allocator.free(param_types);
                        return error.TypeError;
                    }
                    // Use isTypeCompatible to allow passing values to union parameters
                    if (!isTypeCompatible(arg_type, param_types[i])) {
                        var buf1: [256]u8 = undefined;
                        var buf2: [256]u8 = undefined;
                        diagPrint("Type error: Function '{s}' parameter {d} expects '{s}' but got '{s}'\n", .{ call.name, i, typeToString(param_types[i], &buf1), typeToString(arg_type, &buf2) });
                        env.allocator.free(param_types);
                        return error.TypeError;
                    }
                }

                // Track allocation for cleanup
                try env.allocated_slices.append(env.allocator, param_types);
                return return_type;
            }

            // Non-generic function call
            // Look up function signature
            const signature = env.getFn(call.name) orelse {
                diagPrint("Type error: Undefined function '{s}'\n", .{call.name});
                return error.UndefinedVariable;
            };

            // Check argument count
            if (call.arguments.len != signature.param_types.len) {
                diagPrint("Type error: Function '{s}' expects {d} arguments but got {d}\n", .{ call.name, signature.param_types.len, call.arguments.len });
                return error.TypeError;
            }

            // Check argument types
            for (call.arguments, 0..) |arg, i| {
                const arg_type = try inferExprWithExpected(arg, signature.param_types[i], env);
                try checkFunctionArgument(arg_type);
                // Use isTypeCompatible to allow passing values to union parameters
                if (!isTypeCompatible(arg_type, signature.param_types[i])) {
                    var buf1: [256]u8 = undefined;
                    var buf2: [256]u8 = undefined;
                    diagPrint("Type error: Function '{s}' parameter {d} expects '{s}' but got '{s}'\n", .{ call.name, i, typeToString(signature.param_types[i], &buf1), typeToString(arg_type, &buf2) });
                    return error.TypeError;
                }
            }

            return signature.return_type;
        },
        .struct_init => |init| {
            // Check if it's a generic struct instantiation with type arguments
            if (init.type_args.len > 0) {
                // Look up generic template
                const template = env.getGenericStruct(init.type_name) orelse {
                    diagPrint("Type error: Undefined generic struct '{s}'\n", .{init.type_name});
                    return error.UndefinedVariable;
                };

                // Validate type argument count
                if (init.type_args.len != template.type_params.len) {
                    diagPrint("Type error: Generic struct '{s}' expects {d} type arguments but got {d}\n", .{ init.type_name, template.type_params.len, init.type_args.len });
                    return error.TypeError;
                }

                // Substitute type parameters in fields
                for (init.fields) |field_init| {
                    // Find field in template
                    var found = false;
                    var expected_type: Type = .unknown;
                    for (template.fields) |field_decl| {
                        if (std.mem.eql(u8, field_decl.name, field_init.name)) {
                            expected_type = try substituteTypeAlloc(env.allocator, field_decl.typ, template.type_params, init.type_args, env);
                            found = true;
                            break;
                        }
                    }

                    if (!found) {
                        diagPrint("Type error: Struct '{s}' has no field '{s}'\n", .{ init.type_name, field_init.name });
                        return error.TypeError;
                    }

                    const actual_type = try inferExprWithExpected(field_init.value, expected_type, env);

                    // Allow null assignment to optional fields
                    if (actual_type == .unknown and expected_type == .optional) {
                        continue;
                    }
                    // Allow assigning non-optional value to optional field
                    if (expected_type == .optional) {
                        const inner_type = expected_type.optional.*;
                        if (inner_type.eql(actual_type)) {
                            continue;
                        }
                    }

                    if (!actual_type.eql(expected_type)) {
                        var buf1: [256]u8 = undefined;
                        var buf2: [256]u8 = undefined;
                        diagPrint("Type error: Field '{s}' of struct '{s}' expects '{s}' but got '{s}'\n", .{ field_init.name, init.type_name, typeToString(expected_type, &buf1), typeToString(actual_type, &buf2) });
                        return error.TypeError;
                    }
                }

                // Return generic instance type
                return Type{ .generic_instance = .{
                    .base_type = init.type_name,
                    .type_args = init.type_args,
                } };
            }

            // Non-generic struct
            // Look up struct definition
            const struct_def = env.getStruct(init.type_name) orelse {
                diagPrint("Type error: Undefined struct '{s}'\n", .{init.type_name});
                return error.UndefinedVariable;
            };

            // Check that all fields are provided and have correct types
            for (init.fields) |field_init| {
                const expected_type = struct_def.fields.get(field_init.name) orelse {
                    diagPrint("Type error: Struct '{s}' has no field '{s}'\n", .{ init.type_name, field_init.name });
                    return error.TypeError;
                };

                const actual_type = try inferExprWithExpected(field_init.value, expected_type, env);

                // Allow null assignment to optional fields
                if (actual_type == .unknown and expected_type == .optional) {
                    continue;
                }
                // Allow assigning non-optional value to optional field
                if (expected_type == .optional) {
                    const inner_type = expected_type.optional.*;
                    if (inner_type.eql(actual_type)) {
                        continue;
                    }
                }
                // Check union type compatibility
                if (isTypeCompatible(actual_type, expected_type)) {
                    continue;
                }

                if (!actual_type.eql(expected_type)) {
                    var buf1: [256]u8 = undefined;
                    var buf2: [256]u8 = undefined;
                    diagPrint("Type error: Field '{s}' of struct '{s}' expects '{s}' but got '{s}'\n", .{ field_init.name, init.type_name, typeToString(expected_type, &buf1), typeToString(actual_type, &buf2) });
                    return error.TypeError;
                }
            }

            return Type{ .user_type = init.type_name };
        },
        .field_access => |access| {
            const object_type = try inferExpr(access.object, env);

            // Check if the object is a struct type
            switch (object_type) {
                .user_type => |struct_name| {
                    // Look up the struct definition
                    const struct_def = env.getStruct(struct_name) orelse {
                        diagPrint("Type error: Undefined struct '{s}'\n", .{struct_name});
                        return error.UndefinedVariable;
                    };

                    // Look up the field type
                    const field_type = struct_def.fields.get(access.field_name) orelse {
                        diagPrint("Type error: Struct '{s}' has no field '{s}'\n", .{ struct_name, access.field_name });
                        return error.TypeError;
                    };

                    return field_type;
                },
                .generic_instance => |inst| {
                    // Look up the generic struct template
                    const template = env.getGenericStruct(inst.base_type) orelse {
                        diagPrint("Type error: Undefined generic struct '{s}'\n", .{inst.base_type});
                        return error.UndefinedVariable;
                    };

                    // Find the field in the template
                    var field_type: ?Type = null;
                    for (template.fields) |field| {
                        if (std.mem.eql(u8, field.name, access.field_name)) {
                            field_type = field.typ;
                            break;
                        }
                    }

                    const ft = field_type orelse {
                        diagPrint("Type error: Struct '{s}' has no field '{s}'\n", .{ inst.base_type, access.field_name });
                        return error.TypeError;
                    };

                    // Substitute type parameters (use allocator-aware version for complex types)
                    return try substituteTypeAlloc(env.allocator, ft, template.type_params, inst.type_args, env);
                },
                else => {
                    var buf: [256]u8 = undefined;
                    diagPrint("Type error: Cannot access field on non-struct type '{s}'\n", .{typeToString(object_type, &buf)});
                    return error.TypeError;
                },
            }
        },
        .method_call => |call| {
            // Get the receiver type
            const receiver_type = try inferExpr(call.receiver, env);

            // Check if the receiver is a struct type (including generic instances)
            switch (receiver_type) {
                .user_type => |struct_name| {
                    // Look up the struct definition
                    const struct_def = env.getStruct(struct_name) orelse {
                        diagPrint("Type error: Undefined struct '{s}'\n", .{struct_name});
                        return error.UndefinedVariable;
                    };

                    // Look up the method
                    const method = struct_def.methods.get(call.method_name) orelse {
                        diagPrint("Type error: Struct '{s}' has no method '{s}'\n", .{ struct_name, call.method_name });
                        return error.TypeError;
                    };

                    // Check argument count (excluding 'self' which is implicit)
                    const expected_args = method.param_types.len - 1; // -1 for self
                    if (call.arguments.len != expected_args) {
                        diagPrint("Type error: Method '{s}' expects {d} arguments but got {d}\n", .{ call.method_name, expected_args, call.arguments.len });
                        return error.TypeError;
                    }

                    // Check argument types (skip index 0 which is 'self')
                    for (call.arguments, 0..) |arg, i| {
                        const expected_type = method.param_types[i + 1]; // +1 to skip 'self'
                        const arg_type = try inferExprWithExpected(arg, expected_type, env);
                        // Use isTypeCompatible to allow passing values to union parameters
                        if (!isTypeCompatible(arg_type, expected_type)) {
                            var buf1: [256]u8 = undefined;
                            var buf2: [256]u8 = undefined;
                            diagPrint("Type error: Method '{s}' parameter {d} expects '{s}' but got '{s}'\n", .{ call.method_name, i, typeToString(expected_type, &buf1), typeToString(arg_type, &buf2) });
                            return error.TypeError;
                        }
                    }

                    return method.return_type;
                },
                .generic_instance => |instance| {
                    // Handle generic struct instances like Counter<str>
                    // Look up the generic struct template
                    const template = env.getGenericStruct(instance.base_type) orelse {
                        diagPrint("Type error: Undefined generic struct '{s}'\n", .{instance.base_type});
                        return error.UndefinedVariable;
                    };

                    // Look up the method in the template (iterate through methods array)
                    var found_method: ?*const Stmt.MethodDecl = null;
                    for (template.methods) |*method| {
                        if (std.mem.eql(u8, method.name, call.method_name)) {
                            found_method = method;
                            break;
                        }
                    }

                    const method = found_method orelse {
                        diagPrint("Type error: Struct '{s}' has no method '{s}'\n", .{ instance.base_type, call.method_name });
                        return error.TypeError;
                    };

                    // Check argument count (excluding 'self' which is implicit)
                    const expected_args = method.parameters.len - 1; // -1 for self
                    if (call.arguments.len != expected_args) {
                        diagPrint("Type error: Method '{s}' expects {d} arguments but got {d}\n", .{ call.method_name, expected_args, call.arguments.len });
                        return error.TypeError;
                    }

                    // Check argument types (skip index 0 which is 'self')
                    for (call.arguments, 0..) |arg, i| {
                        // Substitute type parameters in the expected parameter type
                        const expected_type = try substituteTypeAlloc(env.allocator, method.parameters[i + 1].typ, template.type_params, instance.type_args, env); // +1 to skip 'self'
                        const arg_type = try inferExprWithExpected(arg, expected_type, env);
                        // Use isTypeCompatible to allow passing values to union parameters
                        if (!isTypeCompatible(arg_type, expected_type)) {
                            var buf1: [256]u8 = undefined;
                            var buf2: [256]u8 = undefined;
                            diagPrint("Type error: Method '{s}' parameter {d} expects '{s}' but got '{s}'\n", .{ call.method_name, i, typeToString(expected_type, &buf1), typeToString(arg_type, &buf2) });
                            return error.TypeError;
                        }
                    }

                    // Substitute type parameters in the return type using the instance's type args
                    return try substituteTypeAlloc(env.allocator, method.return_type, template.type_params, instance.type_args, env);
                },
                else => {
                    var buf: [256]u8 = undefined;
                    diagPrint("Type error: Cannot call method on non-struct type '{s}'\n", .{typeToString(receiver_type, &buf)});
                    return error.TypeError;
                },
            }
        },
        .array_literal => |literal| {
            // Array literals: [1, 2, 3]
            if (literal.elements.len == 0) {
                diagPrint("Type error: Empty array literal requires an expected array type\n", .{});
                return error.TypeError;
            }

            // Infer type from first element
            const first_type = try inferExpr(literal.elements[0], env);
            literal.resolved_element_type.* = first_type;

            // Check that all elements have the same type
            for (literal.elements[1..], 1..) |elem, i| {
                const elem_type = try inferExpr(elem, env);
                if (!elem_type.eql(first_type)) {
                    var buf1: [256]u8 = undefined;
                    var buf2: [256]u8 = undefined;
                    diagPrint("Type error: Array elements must have same type. Expected '{s}' but element {d} is '{s}'\n", .{ typeToString(first_type, &buf1), i, typeToString(elem_type, &buf2) });
                    return error.TypeError;
                }
            }

            // Allocate array type on heap
            const elem_type_ptr = try env.allocator.create(Type);
            elem_type_ptr.* = first_type;
            try env.allocated_types.append(env.allocator, elem_type_ptr);

            const array_type = Type{ .array = elem_type_ptr };
            literal.resolved_array_type.* = array_type;
            return array_type;
        },
        .array_access => |access| {
            // Array indexing: arr[0]
            const array_type = try inferExpr(access.array, env);
            const index_type = try inferExpr(access.index, env);

            // Check that index is an integer
            if (index_type != .int) {
                var buf: [256]u8 = undefined;
                diagPrint("Type error: Array index must be int, got '{s}'\n", .{typeToString(index_type, &buf)});
                return error.TypeError;
            }

            // Check that we're indexing an array or a string. String
            // indexing yields a one-character string (byte-indexed).
            switch (array_type) {
                .array => |elem_type| {
                    return elem_type.*;
                },
                .string => {
                    return .string;
                },
                else => {
                    var buf: [256]u8 = undefined;
                    diagPrint("Type error: Cannot index non-array type '{s}'\n", .{typeToString(array_type, &buf)});
                    return error.TypeError;
                },
            }
        },
        .is_check => |check| {
            // Type checking expression: x is int, x is not str
            // First, infer the type of the expression being checked
            const expr_type = resolveTypeAlias(try inferExpr(check.expr, env), env);
            const checked_type = resolveTypeAlias(check.check_type, env);
            check.resolved_type.* = checked_type;
            check.resolved_source_type.* = expr_type;

            // Ordinary statically typed values have an exact answer. Tagged
            // optional/union values keep their payload check dynamic.
            check.static_result.* = if (containsGenericType(expr_type) or containsGenericType(checked_type))
                null
            else switch (expr_type) {
                .optional, .union_type, .unknown => null,
                else => expr_type.eql(checked_type),
            };

            return .bool;
        },
        .for_expr => |for_expr| {
            // Infer the type of the iterable
            const iterable_type = try inferExpr(for_expr.iterable, env);

            // Create scoped environment for loop variable
            var scoped_env = TypeEnvironment.initScoped(env.allocator, env);
            defer scoped_env.deinit();
            scoped_env.loop_depth = env.loop_depth + 1;

            if (for_expr.is_range) {
                // Range-based for loop expects integer start and end bounds
                const end_expr = for_expr.range_end orelse {
                    diagPrint("Type error: Range for loop is missing an end bound\n", .{});
                    return error.TypeError;
                };
                const end_type = try inferExpr(end_expr, env);

                if (iterable_type != .int or end_type != .int) {
                    diagPrint("Type error: Range for loop requires int bounds\n", .{});
                    return error.TypeError;
                }

                // Iterator variable is int
                try scoped_env.set(for_expr.iterator, .{ .typ = .int, .mutable = false });
            } else {
                // Array-based for loop expects array type
                if (iterable_type != .array) {
                    diagPrint("Type error: For loop requires array type\n", .{});
                    return error.TypeError;
                }
                // Iterator variable has element type
                const elem_type = iterable_type.array.*;
                try scoped_env.set(for_expr.iterator, .{ .typ = elem_type, .mutable = false });
            }

            // Check body
            _ = try inferExpr(for_expr.body, &scoped_env);

            // For loops return unit
            return .unit;
        },
        .match_expr => |match_expr| {
            // Infer type of expression being matched
            const match_type = try inferExpr(match_expr.expr, env);

            // All arms must return the same type
            if (match_expr.arms.len == 0) {
                diagPrint("Type error: Match expression must have at least one arm\n", .{});
                return error.TypeError;
            }

            // Infer type from first arm
            const first_arm = match_expr.arms[0];
            try checkPatternType(first_arm.pattern, match_type, env);
            var scoped_env = TypeEnvironment.initScoped(env.allocator, env);
            defer scoped_env.deinit();

            // Bind pattern variable if needed
            switch (first_arm.pattern) {
                .variable => |name| try scoped_env.set(name, .{ .typ = match_type, .mutable = false }),
                .type_pattern => |type_pattern| if (type_pattern.binding) |name| {
                    try scoped_env.set(name, .{
                        .typ = resolveTypeAlias(type_pattern.typ, env),
                        .mutable = false,
                    });
                },
                .result_pattern => |result_pattern| if (result_pattern.binding) |name| {
                    const resolved_match = resolveTypeAlias(match_type, env);
                    const payload_type = if (resolved_match == .result)
                        resolveTypeAlias(
                            if (result_pattern.is_ok) resolved_match.result.ok_type.* else resolved_match.result.err_type.*,
                            env,
                        )
                    else
                        .unknown;
                    try scoped_env.set(name, .{ .typ = payload_type, .mutable = false });
                },
                else => {},
            }

            const expected_type = try inferExpr(first_arm.body, &scoped_env);

            // Check all other arms return compatible type
            for (match_expr.arms[1..]) |arm| {
                try checkPatternType(arm.pattern, match_type, env);
                var arm_env = TypeEnvironment.initScoped(env.allocator, env);
                defer arm_env.deinit();

                switch (arm.pattern) {
                    .variable => |name| try arm_env.set(name, .{ .typ = match_type, .mutable = false }),
                    .type_pattern => |type_pattern| if (type_pattern.binding) |name| {
                        try arm_env.set(name, .{
                            .typ = resolveTypeAlias(type_pattern.typ, env),
                            .mutable = false,
                        });
                    },
                    .result_pattern => |result_pattern| if (result_pattern.binding) |name| {
                        const resolved_match = resolveTypeAlias(match_type, env);
                        const payload_type = if (resolved_match == .result)
                            resolveTypeAlias(
                                if (result_pattern.is_ok) resolved_match.result.ok_type.* else resolved_match.result.err_type.*,
                                env,
                            )
                        else
                            .unknown;
                        try arm_env.set(name, .{ .typ = payload_type, .mutable = false });
                    },
                    else => {},
                }

                const arm_type = try inferExpr(arm.body, &arm_env);
                if (!isTypeCompatible(arm_type, expected_type)) {
                    var buf1: [256]u8 = undefined;
                    var buf2: [256]u8 = undefined;
                    diagPrint("Type error: Match arms must return same type, got '{s}' and '{s}'\n", .{ typeToString(expected_type, &buf1), typeToString(arm_type, &buf2) });
                    return error.TypeError;
                }
            }

            try checkMatchExhaustiveness(match_expr, match_type, env);

            return expected_type;
        },
        .field_assignment => |assign| {
            try requireMutableTarget(assign.object, env);

            // Check object type
            const object_type = try inferExpr(assign.object, env);
            const expected_type = switch (object_type) {
                .user_type => |struct_name| blk: {
                    const def = env.getStruct(struct_name) orelse {
                        diagPrint("Type error: Undefined struct '{s}'\n", .{struct_name});
                        return error.UndefinedVariable;
                    };
                    break :blk def.fields.get(assign.field_name) orelse {
                        diagPrint("Type error: Struct '{s}' has no field '{s}'\n", .{ struct_name, assign.field_name });
                        return error.TypeError;
                    };
                },
                .generic_instance => |instance| blk: {
                    const template = env.getGenericStruct(instance.base_type) orelse {
                        diagPrint("Type error: Undefined generic struct '{s}'\n", .{instance.base_type});
                        return error.UndefinedVariable;
                    };
                    var template_type: ?Type = null;
                    for (template.fields) |field| {
                        if (std.mem.eql(u8, field.name, assign.field_name)) {
                            template_type = field.typ;
                            break;
                        }
                    }
                    const field_type = template_type orelse {
                        diagPrint("Type error: Struct '{s}' has no field '{s}'\n", .{ instance.base_type, assign.field_name });
                        return error.TypeError;
                    };
                    break :blk try substituteTypeAlloc(env.allocator, field_type, template.type_params, instance.type_args, env);
                },
                else => {
                    diagPrint("Type error: Cannot access field on non-struct type\n", .{});
                    return error.TypeError;
                },
            };

            const value_type = try inferExprWithExpected(assign.value, expected_type, env);
            if (!isTypeCompatible(value_type, expected_type)) {
                var expected_buf: [256]u8 = undefined;
                var actual_buf: [256]u8 = undefined;
                diagPrint("Type error: Field '{s}' expects '{s}' but got '{s}'\n", .{ assign.field_name, typeToString(expected_type, &expected_buf), typeToString(value_type, &actual_buf) });
                return error.TypeError;
            }

            // Field assignment returns unit
            return .unit;
        },
        .array_assignment => |assign| {
            try requireMutableTarget(assign.array, env);

            // Check array type
            const array_type = try inferExpr(assign.array, env);
            if (array_type != .array) {
                diagPrint("Type error: Cannot index non-array type\n", .{});
                return error.TypeError;
            }

            // Check index is int
            const index_type = try inferExpr(assign.index, env);
            if (index_type != .int) {
                diagPrint("Type error: Array index must be int\n", .{});
                return error.TypeError;
            }

            // Check value type matches element type
            const elem_type = array_type.array.*;
            const value_type = try inferExprWithExpected(assign.value, elem_type, env);
            if (!isTypeCompatible(value_type, elem_type)) {
                var buf1: [256]u8 = undefined;
                var buf2: [256]u8 = undefined;
                diagPrint("Type error: Array element expects '{s}' but got '{s}'\n", .{ typeToString(elem_type, &buf1), typeToString(value_type, &buf2) });
                return error.TypeError;
            }

            // Array assignment returns unit
            return .unit;
        },
    }
}

// Register builtin function signatures for type checking
pub fn registerBuiltins(env: *TypeEnvironment) !void {
    const allocator = env.allocator;

    // print(x: any) -> unit
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .unknown; // Accept any type
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("print", .{ .param_types = param_types, .return_type = .unit });
    }

    // println(x: any) -> unit
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .unknown; // Accept any type
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("println", .{ .param_types = param_types, .return_type = .unit });
    }

    // str_len(s: str) -> int
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .string;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("str_len", .{ .param_types = param_types, .return_type = .int });
    }

    // str_concat(s1: str, s2: str) -> str
    {
        var param_types = try allocator.alloc(Type, 2);
        param_types[0] = .string;
        param_types[1] = .string;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("str_concat", .{ .param_types = param_types, .return_type = .string });
    }

    // str_substring(s: str, start: int, end: int) -> str
    {
        var param_types = try allocator.alloc(Type, 3);
        param_types[0] = .string;
        param_types[1] = .int;
        param_types[2] = .int;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("str_substring", .{ .param_types = param_types, .return_type = .string });
    }

    // abs(x: int | float) -> int | float (we'll use unknown for simplicity)
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .unknown;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("abs", .{ .param_types = param_types, .return_type = .unknown });
    }

    // min(a: int, b: int) -> int OR min(a: float, b: float) -> float
    // For simplicity, we'll accept unknown
    {
        var param_types = try allocator.alloc(Type, 2);
        param_types[0] = .unknown;
        param_types[1] = .unknown;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("min", .{ .param_types = param_types, .return_type = .unknown });
    }

    // max(a: int, b: int) -> int OR max(a: float, b: float) -> float
    {
        var param_types = try allocator.alloc(Type, 2);
        param_types[0] = .unknown;
        param_types[1] = .unknown;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("max", .{ .param_types = param_types, .return_type = .unknown });
    }

    // sqrt(x: float) -> float
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .float;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("sqrt", .{ .param_types = param_types, .return_type = .float });
    }

    // floor(x: float) -> float
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .float;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("floor", .{ .param_types = param_types, .return_type = .float });
    }

    // ceil(x: float) -> float
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .float;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("ceil", .{ .param_types = param_types, .return_type = .float });
    }

    // int_to_str(x: int) -> str
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .int;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("int_to_str", .{ .param_types = param_types, .return_type = .string });
    }

    // float_to_str(x: float) -> str
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .float;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("float_to_str", .{ .param_types = param_types, .return_type = .string });
    }

    // array_len(arr: []T) -> int
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .unknown; // Accept any array type
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("array_len", .{ .param_types = param_types, .return_type = .int });
    }

    // array_push(arr: []T, elem: T) -> []T
    {
        var param_types = try allocator.alloc(Type, 2);
        param_types[0] = .unknown;
        param_types[1] = .unknown;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("array_push", .{ .param_types = param_types, .return_type = .unknown });
    }

    // array_pop(arr: []T) -> []T
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .unknown;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("array_pop", .{ .param_types = param_types, .return_type = .unknown });
    }

    // array_slice(arr: []T, start: int, end: int) -> []T
    {
        var param_types = try allocator.alloc(Type, 3);
        param_types[0] = .unknown;
        param_types[1] = .int;
        param_types[2] = .int;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("array_slice", .{ .param_types = param_types, .return_type = .unknown });
    }

    // str_split(s: str, delimiter: str) -> []str
    {
        var param_types = try allocator.alloc(Type, 2);
        param_types[0] = .string;
        param_types[1] = .string;
        try env.allocated_slices.append(allocator, param_types);
        const elem_type_ptr = try allocator.create(Type);
        elem_type_ptr.* = .string;
        try env.allocated_types.append(allocator, elem_type_ptr);
        try env.setFn("str_split", .{ .param_types = param_types, .return_type = Type{ .array = elem_type_ptr } });
    }

    // str_trim(s: str) -> str
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .string;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("str_trim", .{ .param_types = param_types, .return_type = .string });
    }

    // str_contains(s: str, substring: str) -> bool
    {
        var param_types = try allocator.alloc(Type, 2);
        param_types[0] = .string;
        param_types[1] = .string;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("str_contains", .{ .param_types = param_types, .return_type = .bool });
    }

    // str_to_int(s: str) -> int
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .string;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("str_to_int", .{ .param_types = param_types, .return_type = .int });
    }

    // str_to_float(s: str) -> float
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .string;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("str_to_float", .{ .param_types = param_types, .return_type = .float });
    }

    // bool_to_str(b: bool) -> str
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .bool;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("bool_to_str", .{ .param_types = param_types, .return_type = .string });
    }

    // int_to_float(x: int) -> float
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .int;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("int_to_float", .{ .param_types = param_types, .return_type = .float });
    }

    // float_to_int(x: float) -> int
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .float;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("float_to_int", .{ .param_types = param_types, .return_type = .int });
    }

    // read_line() -> str
    {
        const param_types = try allocator.alloc(Type, 0);
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("read_line", .{ .param_types = param_types, .return_type = .string });
    }

    // get_args() -> []str
    {
        const param_types = try allocator.alloc(Type, 0);
        try env.allocated_slices.append(allocator, param_types);
        const elem_type_ptr = try allocator.create(Type);
        elem_type_ptr.* = .string;
        try env.allocated_types.append(allocator, elem_type_ptr);
        try env.setFn("get_args", .{ .param_types = param_types, .return_type = Type{ .array = elem_type_ptr } });
    }

    // exit(code: int) -> unit (never returns)
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .int;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("exit", .{ .param_types = param_types, .return_type = .unit });
    }

    // assert(condition: bool, message: str) -> unit
    {
        var param_types = try allocator.alloc(Type, 2);
        param_types[0] = .bool;
        param_types[1] = .string;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("assert", .{ .param_types = param_types, .return_type = .unit });
    }

    // str_char_at(s: str, index: int) -> str
    {
        var param_types = try allocator.alloc(Type, 2);
        param_types[0] = .string;
        param_types[1] = .int;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("str_char_at", .{ .param_types = param_types, .return_type = .string });
    }

    // str_byte_at(s: str, index: int) -> int
    {
        var param_types = try allocator.alloc(Type, 2);
        param_types[0] = .string;
        param_types[1] = .int;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("str_byte_at", .{ .param_types = param_types, .return_type = .int });
    }

    // str_from_byte(b: int) -> str
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .int;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("str_from_byte", .{ .param_types = param_types, .return_type = .string });
    }

    // read_file(path: str) -> str
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .string;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("read_file", .{ .param_types = param_types, .return_type = .string });
    }

    // write_file(path: str, content: str) -> unit
    {
        var param_types = try allocator.alloc(Type, 2);
        param_types[0] = .string;
        param_types[1] = .string;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("write_file", .{ .param_types = param_types, .return_type = .unit });
    }

    // file_exists(path: str) -> bool
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .string;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("file_exists", .{ .param_types = param_types, .return_type = .bool });
    }

    // run_command(command: str) -> int
    {
        var param_types = try allocator.alloc(Type, 1);
        param_types[0] = .string;
        try env.allocated_slices.append(allocator, param_types);
        try env.setFn("run_command", .{ .param_types = param_types, .return_type = .int });
    }
}
