const std = @import("std");

/// Arguments passed to the Elba program itself (everything after the script
/// path), exposed to programs through the `get_args()` builtin. Set once by
/// the CLI entry point before execution begins.
pub var args: []const []const u8 = &.{};

/// Process I/O handle used by the `read_line()` builtin. Set once by the CLI
/// entry point before execution begins.
pub var io: ?std.Io = null;

/// Exit code requested by the `exit(code)` builtin in interpreters, where
/// unwinding via an error is required. Native backends call C `exit`
/// directly and never touch this.
pub var exit_code: i32 = 0;

/// Manual stdin buffer shared by the `read_line()` builtin so successive
/// calls continue where the previous one left off. (A `std.Io.File.Reader`
/// cannot be stored by value: its interface context points at the struct
/// itself, so a copy would dangle.)
var stdin_buffer: [8192]u8 = undefined;
var stdin_buffer_len: usize = 0;
var stdin_buffer_pos: usize = 0;
var stdin_eof = false;

pub fn readLine(allocator: std.mem.Allocator) ![]u8 {
    const io_handle = io orelse return try allocator.dupe(u8, "");
    var line = try std.ArrayList(u8).initCapacity(allocator, 64);
    errdefer line.deinit(allocator);

    while (true) {
        if (stdin_buffer_pos >= stdin_buffer_len) {
            if (stdin_eof) break;
            const stdin = std.Io.File.stdin();
            const read_count = stdin.readStreaming(io_handle, &.{&stdin_buffer}) catch break;
            if (read_count == 0) {
                stdin_eof = true;
                break;
            }
            stdin_buffer_len = read_count;
            stdin_buffer_pos = 0;
        }
        const byte = stdin_buffer[stdin_buffer_pos];
        stdin_buffer_pos += 1;
        if (byte == '\n') break;
        try line.append(allocator, byte);
    }

    // Strip a trailing carriage return so CRLF input behaves like LF input.
    if (line.items.len > 0 and line.items[line.items.len - 1] == '\r') {
        line.items.len -= 1;
    }
    return try line.toOwnedSlice(allocator);
}
