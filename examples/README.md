# Elba Examples

Executable examples, grouped by topic. Every example is verified for identical
output across the AST interpreter, IR interpreter, generated C, and LLVM
backends by `verify_examples.ps1` (run from the repository root).

| Folder | Contents |
|--------|----------|
| `basics/` | Getting started: hello world, operators, control flow, loops, recursion, checked arithmetic, scalar builtins |
| `data/` | Arrays, strings, structs, and aggregate printing/equality |
| `tagged/` | Optional and union values, `Result` propagation, printable tagged values |
| `generics/` | Generic functions and structs, generic tagged payloads |
| `functions/` | First-class functions, capturing closures, function-value passing |
| `matching/` | `match` expressions, type patterns, `ok`/`err` result patterns |
| `async/` | `async fn`, `await`, and async generics |
| `backends/` | LLVM-focused stress tests and native allocation regressions |

Start with `basics/hello_world.elba`, then browse by the feature you want to see.
