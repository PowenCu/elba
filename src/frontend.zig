//! Shared Elba frontend: lexer, parser, AST, and typechecker.
//!
//! Exposed as the `elba_frontend` module so tools such as the ELS language
//! server can reuse the frontend without depending on the backends or LLVM.

const std = @import("std");

pub const lexer = @import("frontend/lexer.zig");
pub const parser = @import("frontend/parser.zig");
pub const ast = @import("frontend/ast.zig");
pub const typechecker = @import("frontend/typechecker.zig");
pub const error_reporter = @import("utils/error_reporter.zig");

pub const Lexer = lexer.Lexer;
pub const Token = lexer.Token;
pub const Parser = parser.Parser;
pub const Type = ast.Type;
pub const Expr = ast.Expr;
pub const Stmt = ast.Stmt;
pub const ErrorReporter = error_reporter.ErrorReporter;

test {
    std.testing.refAllDecls(@This());
}
