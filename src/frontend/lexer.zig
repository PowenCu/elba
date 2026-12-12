const std = @import("std");

pub const Token = struct {
    tag: Tag,
    loc: Loc,

    pub const Tag = enum {
        eof,
        number,
        float,
        string,
        identifier,
        const_kw,
        let_kw,
        true_kw,
        false_kw,
        null_kw,
        if_kw,
        else_kw,
        while_kw,
        for_kw,
        in_kw,
        match_kw,
        int_kw,
        float_kw,
        str_kw,
        bool_kw,
        fn_kw,
        return_kw,
        break_kw,
        continue_kw,
        struct_kw,
        is_kw,
        not_kw,
        as_kw,
        async_kw,
        await_kw,
        type_kw,
        take_kw,
        from_kw,
        plus,
        minus,
        star,
        slash,
        percent,
        star_star,
        lparen,
        rparen,
        lbrace,
        rbrace,
        lbracket,
        rbracket,
        equal,
        equal_equal,
        plus_equal,
        minus_equal,
        star_equal,
        slash_equal,
        percent_equal,
        star_star_equal,
        less_less_equal,
        greater_greater_equal,
        ampersand_equal,
        pipe_equal,
        caret_equal,
        bang,
        bang_equal,
        less,
        less_equal,
        greater,
        greater_equal,
        ampersand_ampersand,
        ampersand,
        caret,
        tilde,
        less_less,
        greater_greater,
        pipe,
        pipe_pipe,
        semicolon,
        colon,
        comma,
        arrow,
        fat_arrow,
        dot,
        dot_dot,
        question,
        question_question,
        unterminated_string,
        invalid, // For lexer errors
    };

    pub const Loc = struct {
        start: usize,
        end: usize,
    };
};

pub const Lexer = struct {
    source: []const u8,
    index: usize,

    pub fn init(source: []const u8) Lexer {
        return .{
            .source = source,
            .index = 0,
        };
    }

    pub fn next(self: *Lexer) Token {
        while (self.index < self.source.len) {
            const c = self.source[self.index];

            // Skip whitespace
            if (std.ascii.isWhitespace(c)) {
                self.index += 1;
                continue;
            }

            // Skip comments
            if (c == '/' and self.index + 1 < self.source.len and self.source[self.index + 1] == '/') {
                // Skip until end of line or end of source
                while (self.index < self.source.len and self.source[self.index] != '\n') {
                    self.index += 1;
                }
                continue;
            }

            const start = self.index;

            // String literals
            if (c == '"') {
                self.index += 1;
                while (self.index < self.source.len) {
                    switch (self.source[self.index]) {
                        '"' => {
                            self.index += 1;
                            return .{
                                .tag = .string,
                                .loc = .{ .start = start, .end = self.index },
                            };
                        },
                        '\\' => {
                            // Escaped characters cannot terminate the literal. Escape
                            // validity is checked by the parser when it decodes the value.
                            if (self.index + 1 >= self.source.len) {
                                self.index = self.source.len;
                                break;
                            }

                            const escaped = self.source[self.index + 1];
                            if (escaped == '\n' or escaped == '\r') {
                                break;
                            }
                            self.index += 2;
                        },
                        '\n', '\r' => break,
                        else => self.index += 1,
                    }
                }

                return .{
                    .tag = .unterminated_string,
                    .loc = .{ .start = start, .end = self.index },
                };
            }

            // Numbers (including floats). Integer literals may use 0x/0b/0o
            // prefixes; underscores are digit separators and are stripped by
            // the parser. Base-prefixed literals consume the full alphanumeric
            // run so invalid digits are reported against the whole literal.
            if (std.ascii.isDigit(c)) {
                const is_prefixed = c == '0' and self.index + 1 < self.source.len and
                    (self.source[self.index + 1] == 'x' or self.source[self.index + 1] == 'X' or
                        self.source[self.index + 1] == 'b' or self.source[self.index + 1] == 'B' or
                        self.source[self.index + 1] == 'o' or self.source[self.index + 1] == 'O');
                if (is_prefixed) {
                    self.index += 2;
                    while (self.index < self.source.len) {
                        const ch = self.source[self.index];
                        if (std.ascii.isAlphanumeric(ch) or ch == '_') {
                            self.index += 1;
                        } else {
                            break;
                        }
                    }
                    return .{
                        .tag = .number,
                        .loc = .{ .start = start, .end = self.index },
                    };
                }

                var has_dot = false;
                while (self.index < self.source.len) {
                    const ch = self.source[self.index];
                    if (std.ascii.isDigit(ch) or ch == '_') {
                        self.index += 1;
                    } else if (ch == '.' and !has_dot and self.index + 1 < self.source.len and std.ascii.isDigit(self.source[self.index + 1])) {
                        has_dot = true;
                        self.index += 1;
                    } else {
                        break;
                    }
                }
                return .{
                    .tag = if (has_dot) .float else .number,
                    .loc = .{ .start = start, .end = self.index },
                };
            }

            // Identifiers and keywords
            if (std.ascii.isAlphabetic(c) or c == '_') {
                while (self.index < self.source.len) {
                    const ch = self.source[self.index];
                    if (std.ascii.isAlphanumeric(ch) or ch == '_') {
                        self.index += 1;
                    } else {
                        break;
                    }
                }
                const text = self.source[start..self.index];
                const tag: Token.Tag = if (std.mem.eql(u8, text, "const"))
                    .const_kw
                else if (std.mem.eql(u8, text, "let"))
                    .let_kw
                else if (std.mem.eql(u8, text, "true"))
                    .true_kw
                else if (std.mem.eql(u8, text, "false"))
                    .false_kw
                else if (std.mem.eql(u8, text, "null"))
                    .null_kw
                else if (std.mem.eql(u8, text, "if"))
                    .if_kw
                else if (std.mem.eql(u8, text, "else"))
                    .else_kw
                else if (std.mem.eql(u8, text, "while"))
                    .while_kw
                else if (std.mem.eql(u8, text, "for"))
                    .for_kw
                else if (std.mem.eql(u8, text, "in"))
                    .in_kw
                else if (std.mem.eql(u8, text, "match"))
                    .match_kw
                else if (std.mem.eql(u8, text, "int"))
                    .int_kw
                else if (std.mem.eql(u8, text, "float"))
                    .float_kw
                else if (std.mem.eql(u8, text, "str"))
                    .str_kw
                else if (std.mem.eql(u8, text, "bool"))
                    .bool_kw
                else if (std.mem.eql(u8, text, "fn"))
                    .fn_kw
                else if (std.mem.eql(u8, text, "return"))
                    .return_kw
                else if (std.mem.eql(u8, text, "break"))
                    .break_kw
                else if (std.mem.eql(u8, text, "continue"))
                    .continue_kw
                else if (std.mem.eql(u8, text, "struct"))
                    .struct_kw
                else if (std.mem.eql(u8, text, "is"))
                    .is_kw
                else if (std.mem.eql(u8, text, "not"))
                    .not_kw
                else if (std.mem.eql(u8, text, "as"))
                   .as_kw
                else if (std.mem.eql(u8, text, "async"))
                    .async_kw
                else if (std.mem.eql(u8, text, "await"))
                    .await_kw
                else if (std.mem.eql(u8, text, "type"))
                    .type_kw
                else if (std.mem.eql(u8, text, "take"))
                    .take_kw
                else if (std.mem.eql(u8, text, "from"))
                    .from_kw
                else
                    .identifier;
                return .{
                    .tag = tag,
                    .loc = .{ .start = start, .end = self.index },
                };
            }

            // Operators and punctuation
            self.index += 1;
            return switch (c) {
                '+' => blk: {
                    if (self.index < self.source.len and self.source[self.index] == '=') {
                        self.index += 1;
                        break :blk .{ .tag = .plus_equal, .loc = .{ .start = start, .end = self.index } };
                    }
                    break :blk .{ .tag = .plus, .loc = .{ .start = start, .end = self.index } };
                },
                '-' => blk: {
                    if (self.index < self.source.len and self.source[self.index] == '>') {
                        self.index += 1;
                        break :blk .{ .tag = .arrow, .loc = .{ .start = start, .end = self.index } };
                    }
                    if (self.index < self.source.len and self.source[self.index] == '=') {
                        self.index += 1;
                        break :blk .{ .tag = .minus_equal, .loc = .{ .start = start, .end = self.index } };
                    }
                    break :blk .{ .tag = .minus, .loc = .{ .start = start, .end = self.index } };
                },
                '*' => blk: {
                    if (self.index < self.source.len and self.source[self.index] == '*') {
                        self.index += 1;
                        if (self.index < self.source.len and self.source[self.index] == '=') {
                            self.index += 1;
                            break :blk .{ .tag = .star_star_equal, .loc = .{ .start = start, .end = self.index } };
                        }
                        break :blk .{ .tag = .star_star, .loc = .{ .start = start, .end = self.index } };
                    }
                    if (self.index < self.source.len and self.source[self.index] == '=') {
                        self.index += 1;
                        break :blk .{ .tag = .star_equal, .loc = .{ .start = start, .end = self.index } };
                    }
                    break :blk .{ .tag = .star, .loc = .{ .start = start, .end = self.index } };
                },
                '/' => blk: {
                    if (self.index < self.source.len and self.source[self.index] == '=') {
                        self.index += 1;
                        break :blk .{ .tag = .slash_equal, .loc = .{ .start = start, .end = self.index } };
                    }
                    break :blk .{ .tag = .slash, .loc = .{ .start = start, .end = self.index } };
                },
                '%' => blk: {
                    if (self.index < self.source.len and self.source[self.index] == '=') {
                        self.index += 1;
                        break :blk .{ .tag = .percent_equal, .loc = .{ .start = start, .end = self.index } };
                    }
                    break :blk .{ .tag = .percent, .loc = .{ .start = start, .end = self.index } };
                },
                '(' => .{ .tag = .lparen, .loc = .{ .start = start, .end = self.index } },
                ')' => .{ .tag = .rparen, .loc = .{ .start = start, .end = self.index } },
                '{' => .{ .tag = .lbrace, .loc = .{ .start = start, .end = self.index } },
                '}' => .{ .tag = .rbrace, .loc = .{ .start = start, .end = self.index } },
                '[' => .{ .tag = .lbracket, .loc = .{ .start = start, .end = self.index } },
                ']' => .{ .tag = .rbracket, .loc = .{ .start = start, .end = self.index } },
                '=' => blk: {
                    if (self.index < self.source.len and self.source[self.index] == '=') {
                        self.index += 1;
                        break :blk .{ .tag = .equal_equal, .loc = .{ .start = start, .end = self.index } };
                    }
                    if (self.index < self.source.len and self.source[self.index] == '>') {
                        self.index += 1;
                        break :blk .{ .tag = .fat_arrow, .loc = .{ .start = start, .end = self.index } };
                    }
                    break :blk .{ .tag = .equal, .loc = .{ .start = start, .end = self.index } };
                },
                '!' => blk: {
                    if (self.index < self.source.len and self.source[self.index] == '=') {
                        self.index += 1;
                        break :blk .{ .tag = .bang_equal, .loc = .{ .start = start, .end = self.index } };
                    }
                    break :blk .{ .tag = .bang, .loc = .{ .start = start, .end = self.index } };
                },
                '<' => blk: {
                    if (self.index < self.source.len and self.source[self.index] == '=') {
                        self.index += 1;
                        break :blk .{ .tag = .less_equal, .loc = .{ .start = start, .end = self.index } };
                    }
                    if (self.index < self.source.len and self.source[self.index] == '<') {
                        self.index += 1;
                        if (self.index < self.source.len and self.source[self.index] == '=') {
                            self.index += 1;
                            break :blk .{ .tag = .less_less_equal, .loc = .{ .start = start, .end = self.index } };
                        }
                        break :blk .{ .tag = .less_less, .loc = .{ .start = start, .end = self.index } };
                    }
                    break :blk .{ .tag = .less, .loc = .{ .start = start, .end = self.index } };
                },
                '>' => blk: {
                    if (self.index < self.source.len and self.source[self.index] == '=') {
                        self.index += 1;
                        break :blk .{ .tag = .greater_equal, .loc = .{ .start = start, .end = self.index } };
                    }
                    if (self.index < self.source.len and self.source[self.index] == '>') {
                        self.index += 1;
                        if (self.index < self.source.len and self.source[self.index] == '=') {
                            self.index += 1;
                            break :blk .{ .tag = .greater_greater_equal, .loc = .{ .start = start, .end = self.index } };
                        }
                        break :blk .{ .tag = .greater_greater, .loc = .{ .start = start, .end = self.index } };
                    }
                    break :blk .{ .tag = .greater, .loc = .{ .start = start, .end = self.index } };
                },
                '&' => blk: {
                    if (self.index < self.source.len and self.source[self.index] == '&') {
                        self.index += 1;
                        break :blk .{ .tag = .ampersand_ampersand, .loc = .{ .start = start, .end = self.index } };
                    }
                    if (self.index < self.source.len and self.source[self.index] == '=') {
                        self.index += 1;
                        break :blk .{ .tag = .ampersand_equal, .loc = .{ .start = start, .end = self.index } };
                    }
                    break :blk .{ .tag = .ampersand, .loc = .{ .start = start, .end = self.index } };
                },
                '^' => blk: {
                    if (self.index < self.source.len and self.source[self.index] == '=') {
                        self.index += 1;
                        break :blk .{ .tag = .caret_equal, .loc = .{ .start = start, .end = self.index } };
                    }
                    break :blk .{ .tag = .caret, .loc = .{ .start = start, .end = self.index } };
                },
                '~' => .{ .tag = .tilde, .loc = .{ .start = start, .end = self.index } },
                '|' => blk: {
                    if (self.index < self.source.len and self.source[self.index] == '|') {
                        self.index += 1;
                        break :blk .{ .tag = .pipe_pipe, .loc = .{ .start = start, .end = self.index } };
                    }
                    if (self.index < self.source.len and self.source[self.index] == '=') {
                        self.index += 1;
                        break :blk .{ .tag = .pipe_equal, .loc = .{ .start = start, .end = self.index } };
                    }
                    break :blk .{ .tag = .pipe, .loc = .{ .start = start, .end = self.index } };
                },
                ';' => .{ .tag = .semicolon, .loc = .{ .start = start, .end = self.index } },
                ':' => .{ .tag = .colon, .loc = .{ .start = start, .end = self.index } },
                ',' => .{ .tag = .comma, .loc = .{ .start = start, .end = self.index } },
                '.' => blk: {
                    if (self.index < self.source.len and self.source[self.index] == '.') {
                        self.index += 1;
                        break :blk .{ .tag = .dot_dot, .loc = .{ .start = start, .end = self.index } };
                    }
                    break :blk .{ .tag = .dot, .loc = .{ .start = start, .end = self.index } };
                },
                '?' => blk: {
                    if (self.index < self.source.len and self.source[self.index] == '?') {
                        self.index += 1;
                        break :blk .{ .tag = .question_question, .loc = .{ .start = start, .end = self.index } };
                    }
                    break :blk .{ .tag = .question, .loc = .{ .start = start, .end = self.index } };
                },
                else => .{ .tag = .invalid, .loc = .{ .start = start, .end = self.index } },
            };
        }

        return .{
            .tag = .eof,
            .loc = .{ .start = self.index, .end = self.index },
        };
    }
};

test "lexer keeps escaped quotes inside string literals" {
    const source = "\"She said \\\"Elba\\\".\";";
    var lexer = Lexer.init(source);

    const string_token = lexer.next();
    try std.testing.expectEqual(Token.Tag.string, string_token.tag);
    try std.testing.expectEqualStrings("\"She said \\\"Elba\\\".\"", source[string_token.loc.start..string_token.loc.end]);
    try std.testing.expectEqual(Token.Tag.semicolon, lexer.next().tag);
}

test "lexer reports unterminated string literals" {
    var eof_lexer = Lexer.init("\"missing end");
    try std.testing.expectEqual(Token.Tag.unterminated_string, eof_lexer.next().tag);

    var newline_lexer = Lexer.init("\"line one\nline two\"");
    const token = newline_lexer.next();
    try std.testing.expectEqual(Token.Tag.unterminated_string, token.tag);
    try std.testing.expectEqualStrings("\"line one", newline_lexer.source[token.loc.start..token.loc.end]);
}

test "lexer distinguishes optional and coalescing question marks" {
    var lexer = Lexer.init("int? value ?? fallback");
    try std.testing.expectEqual(Token.Tag.int_kw, lexer.next().tag);
    try std.testing.expectEqual(Token.Tag.question, lexer.next().tag);
    try std.testing.expectEqual(Token.Tag.identifier, lexer.next().tag);
    try std.testing.expectEqual(Token.Tag.question_question, lexer.next().tag);
    try std.testing.expectEqual(Token.Tag.identifier, lexer.next().tag);
}
