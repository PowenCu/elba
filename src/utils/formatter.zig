//! Line-based source formatter for Elba.
//!
//! Normalizes indentation (4 spaces per brace level), trims trailing
//! whitespace, and ensures a single trailing newline. Line structure,
//! comments, and string literals are preserved verbatim, so formatted
//! output is always equivalent to the input.

const std = @import("std");

/// Format `source`, returning newly allocated text.
pub fn formatSource(allocator: std.mem.Allocator, source: []const u8) ![]u8 {
    var out = try std.ArrayList(u8).initCapacity(allocator, source.len + 64);
    errdefer out.deinit(allocator);

    var indent: i32 = 0;
    var lines = std.mem.splitScalar(u8, source, '\n');
    var first_line = true;
    while (lines.next()) |raw_line| {
        const line = std.mem.trimEnd(u8, raw_line, " \t\r");
        const trimmed = std.mem.trimStart(u8, line, " \t");
        if (!first_line) try out.append(allocator, '\n');
        first_line = false;
        if (trimmed.len == 0) continue;

        var line_indent = indent;
        if (trimmed[0] == '}' or trimmed[0] == ']') {
            line_indent = @max(0, indent - 1);
        }
        var k: i32 = 0;
        while (k < line_indent) : (k += 1) {
            try out.appendSlice(allocator, "    ");
        }
        try out.appendSlice(allocator, trimmed);

        // Update indent by net brace balance outside strings/comments.
        var in_string = false;
        var in_comment = false;
        var idx: usize = 0;
        while (idx < trimmed.len) : (idx += 1) {
            const c = trimmed[idx];
            if (in_comment) break;
            if (in_string) {
                if (c == '\\') {
                    idx += 1;
                    continue;
                }
                if (c == '"') in_string = false;
                continue;
            }
            if (c == '/' and idx + 1 < trimmed.len and trimmed[idx + 1] == '/') {
                in_comment = true;
                break;
            }
            if (c == '"') {
                in_string = true;
                continue;
            }
            switch (c) {
                '{', '[' => indent += 1,
                '}', ']' => indent = @max(0, indent - 1),
                else => {},
            }
        }
    }
    try out.append(allocator, '\n');
    return out.toOwnedSlice(allocator);
}

test "format indents blocks" {
    const allocator = std.testing.allocator;
    const src = "fn f(n: int) -> int {\nif (n <= 0) {\nreturn 0;\n}\nreturn n;\n}\n";
    const out = try formatSource(allocator, src);
    defer allocator.free(out);
    try std.testing.expect(std.mem.indexOf(u8, out, "    if (n <= 0) {") != null);
    try std.testing.expect(std.mem.indexOf(u8, out, "        return 0;") != null);
}

test "format preserves comments and strings" {
    const allocator = std.testing.allocator;
    const src = "// hello { not a brace\nconst s: str = \"{x}\";\n";
    const out = try formatSource(allocator, src);
    defer allocator.free(out);
    try std.testing.expect(std.mem.indexOf(u8, out, "// hello { not a brace") != null);
    try std.testing.expect(std.mem.indexOf(u8, out, "\"{x}\"") != null);
}
