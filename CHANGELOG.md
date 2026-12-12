# Changelog

All notable changes to the Elba programming language will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- 📍 **AST Source Spans**
  - Every expression and statement node now carries a source span populated by the parser; typechecker diagnostics report precise ranges (used by the language server for accurate squiggles)
- ✨ **`elba fmt` Formatter**
  - `elba fmt <file>` formats a source file in place: 4-space brace indentation, trailing-whitespace trimming, single trailing newline; comments and literals preserved

## [0.4.0] - 2026-12-12

### Added
- 📁 **File I/O and Command Execution**
  - `read_file(path)`, `write_file(path, content)`, and `file_exists(path)` for whole-file access relative to the working directory, plus `run_command(command)` which runs a shell command with inherited stdio and returns its exit code — the pieces needed for a self-hosted compiler driver
- 🔢 **Non-Decimal Integer Literals**
  - Hex (`0xFF`), binary (`0b1010`), and octal (`0o17`) literals with underscore separators (`1_000_000`), including in match patterns; invalid digits are compile errors
- 🔤 **Byte-Level String Access**
  - `str_byte_at(s, i) -> int` and `str_from_byte(b) -> str` for lexer-style character classification without lookup tables
- 📚 **Standard Library Modules** (`std/`)
  - `collections.elba` — generic `Vec<T>`, `Stack<T>`, `Queue<T>`, `Map<K, V>`, and `Set<T>` with mutating methods
  - `char.elba` — ASCII classification and case conversion; `string.elba` gains `join`, `replace`, `count_substr`, `reverse`, `compare`, case conversion, and `split_lines`
  - `sort.elba` — quicksort and binary search for `int`/`float`/`str` arrays; `path.elba` — basename/dirname/extension/join helpers
  - `io.elba`, `os.elba`, `random.elba` — line-based I/O helpers, argument/command helpers, and a deterministic seeded RNG; `math.elba` gains `pow_int`, `gcd`, `lcm`, `factorial`, `clamp_int`, and `isqrt`

### Fixed
- ⚡ **Short-Circuit Logical Operators**
  - `&&` and `||` now short-circuit in the AST and IR backends (previously both operands were always evaluated), so guard patterns like `i < len && arr[i] == x` are safe
- 🧬 **Generic Equality in the IR Backend**
  - Equality on unresolved type parameters (e.g. `Vec<T>.contains`) and on optionals of generic payloads now compares values instead of vacuously returning `true` or comparing inconsistent type descriptors
- ✏️ **Method `self` Mutability and `-> unit`**
  - Non-generic methods can now mutate `self` fields, and `-> unit` return annotations parse as the builtin unit type
- 🧰 **Shared Frontend Module and Diagnostic Sink**
  - The lexer/parser/typechecker are exported as the `elba_frontend` module so tools such as the ELS language server can reuse them; the typechecker gained a `diagnostic_sink` hook and `suppress_diagnostics` flag for tools that own their output channel

## [0.3.0] - 2026-12-11

### Added
- 🔢 **Bitwise Operators and Compound Assignment**
  - `&`, `|`, `^`, `<<`, `>>`, and prefix `~` on `int` operands with runtime-checked shift amounts (0–63), plus `+=`, `-=`, `*=`, `/=`, `%=`, `**=`, `<<=`, `>>=`, `&=`, `|=`, `^=` for variables, struct fields, and array elements, across all backends
- ⌨️ **I/O and Process Builtins**
  - `read_line()` reads a stdin line (empty at EOF), `get_args()` returns the program arguments after the script path, `exit(code)` terminates with a status code, and `assert(condition, message)` fails with a message when the condition is false
  - Positional CLI arguments after the script path are now program arguments instead of overwriting the file path
- 🔤 **String Indexing**
  - `s[i]` and `str_char_at(s, i)` return a one-character string at a byte index with bounds checks on all backends
- 🧩 **Result Match Patterns**
  - `ok(payload)` / `err(payload)` patterns bind or discard result payloads in `match`, with exhaustiveness requiring both sides or a catch-all
- ⏳ **Async Generic Functions**
  - `async fn` declarations may now use type parameters; calls return `Future<T>` with `T` substituted at the call site
- 🔗 **Function-Value Passing**
  - Top-level functions (and aliases to them) can be passed to parameters declared with function types such as `fn(int) -> int` and invoked through those parameters, across all backends

- 🖨️ **Printable Tagged Values**
  - `print`/`println` now accept optional, union, `Result`, and `Future` values (including nested in arrays and structs) with identical output across the AST, IR, C, and LLVM backends; optionals print their payload or `null`, results print as `ok(payload)`/`err(payload)`, and futures print as `future(payload)`
- 📦 **Release Checksums**
  - The release workflow now publishes a `.sha256` sidecar file next to each binary archive
- 📊 **Backend-Comparison Benchmarks**
  - `benchmark_examples.ps1 -Backends` measures AST, IR, C, and LLVM execution time per example and verifies output parity against the AST backend

### Fixed
- 🐛 **AST Interpreter Generic Lookup**
  - Generic function templates are now found through enclosing scopes, so generic-to-generic calls work in the AST interpreter
- 🐛 **IR-Gen Generic Return Substitution**
  - Type parameters inside wrapper return types (such as `Future<T>`) are now substituted at call sites instead of leaking unresolved parameter types
- 🐛 **Async Early-Return Wrapping (AST Interpreter)**
  - Async functions returning via an explicit `return` statement now correctly wrap the result in a `Future` in the AST interpreter, matching the other backends

## [0.2.1] - 2026-12-11

### Changed
- 🔧 **LLVM 23 Toolchain**
  - Updated the build to detect and link the newest installed LLVM (23 preferred, 22 still supported) instead of hardcoding version 22
  - Windows runtime installation now copies the detected `libLLVM-<version>.dll` and aliases `zlib1.dll` as `libz-1.dll` for LLVM 23 imports

### Fixed
- 🐧 **Linux PIE Linking**
  - LLVM objects are now emitted as position-independent code so they link into PIE executables (Ubuntu/Debian gcc default)
- 🧮 **Generated C Finite Guards**
  - Removed `fast-math` from the generated C optimization pragma; it allowed gcc to optimize away `isfinite()` checks, accepting non-finite float parsing/conversion on Linux
- 🤖 **CI Reliability**
  - Windows CI installs the MSYS2 `llvm-tools` package (ships `llvm-config.exe`) and resolves the MSYS2 location from the setup action output instead of a hardcoded path
  - Added an automated release workflow that builds Windows/Linux binaries and publishes a GitHub Release with CHANGELOG notes on version tags

## [0.2.0] - 2026-12-10

### Added

- 🧩 **Closures and Function Values**
  - Added inferred named-function aliases (`let operation = add;`) callable through the alias across AST, IR, C, and LLVM
  - Added lexical capture for nested `fn` declarations: visible values are snapshotted at declaration time and are immutable inside the closure
  - Function values remain restricted to direct local aliases; passing, returning, comparing, or storing them in aggregates is rejected

- 🎯 **Match Type Patterns and Aggregate Printing**
  - Added `is Type` and `is Type as name` match patterns with type checking and exhaustiveness across all backends
  - Extended `print`/`println` to recursively nested arrays and structs with printable fields

- ❔ **Optional Propagation**
  - Added postfix `?` inside optional-returning functions: propagates `null` early or unwraps the payload

- 🧯 **Result Values and Error Propagation**
  - Added builtin `Result<T, E>` with `ok(payload)` / `err(payload)` constructors
  - Postfix `?` inside result-returning functions returns the error value unchanged or unwraps the `ok` payload; error types must be compatible
  - Results compare by side and payload value across AST, IR, C, and LLVM

- ⏳ **Async Functions and Futures**
  - Added `async fn` declarations returning `Future<T>` and `await` unwrapping (valid inside async functions and at the top level)
  - Async calls execute eagerly and return completed futures; there is no scheduler or suspension yet, and async generic functions are rejected
  - `Result` and `Future` are builtin type names that shadow user structs with those names in type position

- 🧭 **Exhaustive and Checked Match Patterns**
  - Added signed integer and float literal patterns, including the full `i64` minimum value
  - Added interval-based exhaustiveness for integer patterns and ranges, alongside complete `true`/`false` boolean matches
  - Added diagnostics for duplicate literals, empty ranges, fully covered arms, and arms after an exhaustive catch-all
  - Made dynamic string and negative-float matching value-correct across AST, IR, C, and LLVM

- 🪆 **Exact and Contextual Array Types**
  - Made `is []T` compare the complete static array type, including aliases, empty arrays, and nested element types
  - Propagated array context through nested literals, calls, returns, control-flow results, assignments, fields, methods, and array helpers
  - Extended context through optional and union payloads when exactly one array type is possible, while rejecting ambiguous array unions
  - Added positive and rejection coverage for nested array aliases, mixed nested elements, and four-backend parity

- ❔ **Optional Unwrap and Null Coalescing**
  - Added postfix `value!` to explicitly unwrap an optional, with compile-time rejection for non-optional operands and runtime rejection for `null`
  - Added right-associative `value ?? fallback` with lazy fallback evaluation and checked payload compatibility
  - Implemented scalar and aggregate optional operations across AST, IR, C, and LLVM

- 🏷️ **Tagged Optional and Union Values**
  - Preserved `null` separately from zero-bit payloads such as `0`, `false`, `0.0`, and `""` in IR, C, and LLVM
  - Added canonical runtime type descriptors for user-defined and generic union variants
  - Completed `is` / `is not` checks for primitive, struct, and concrete generic payloads stored in unions
  - Added parity coverage for optional/union variables, parameters, returns, fields, mutation, equality, and invalid payloads

- 🟰 **Structural Aggregate Equality**
  - Defined recursive value equality for arrays and structs, including nested arrays, string fields, generic structs, and tagged aggregate payloads
  - Lowered aggregate equality to ordinary typed IR control flow so AST, IR, C, and LLVM share one semantic implementation
  - Added focused aggregate-equality tests and refined the arrays, structs, and tagged-values examples

- 🧯 **Checked Integer Arithmetic**
  - Defined checked `i64` semantics for addition, subtraction, multiplication, division, modulo, unary negation, and integer exponentiation
  - Integer division/modulo reject zero and the unrepresentable `MIN_INT / -1` case; integer power rejects negative exponents
  - Added a four-backend expected-failure verifier and boundary coverage for exact powers and inclusive ranges at both signed endpoints

- 🧱 **Typed Aggregate Scalar Coverage**
  - Preserved concrete scalar representations through struct fields, array indexing, float-array returns and parameters, and generic aggregate instances
  - Added call-site substitution for generic scalar and array return types, including generic `first<T>` and `singleton<T>` operations on floats and strings
  - Added `aggregate_floats.elba` plus a matching language regression covering methods, functional slices, loops, `Box<float>` fields/results, and `Bucket<float>` elements

- 🧮 **Typed Scalar IR and Complete Builtin Lowering**
  - Added compact operand-type metadata for native arithmetic, comparisons, overloaded math, and scalar output
  - Added native mixed integer/float arithmetic, float remainder/power/negation, string `+`, and value-based string equality
  - Completed C and LLVM lowering for all registered string, conversion, math, and functional array builtins
  - Added strict native string parsing and runtime bounds guards for substring, array indexing, and slicing

- 🧪 **Builtin and Safety Examples**
  - Added scalar-builtin coverage and expanded operator, string, and array examples
  - Added positive language tests and expected-failure fixtures for invalid parsing, invalid builtin types, empty split delimiters, and bounds violations
  - The normal test runner now verifies both positive programs and every `expect_fail_` rejection fixture

- 🧩 **Expression and Literal Completeness**
  - Match subjects now accept ordinary expressions and function calls instead of only bare variables
  - Empty array literals can use an explicit declaration type as element-type context

- 🔁 **Loop Control Statements**
  - Added `break;` and `continue;` for `while`, array `for`, and integer-range `for` loops
  - Loop control targets the nearest enclosing loop across the AST, IR, C, and LLVM backends
  - Added diagnostics when loop control is used outside a loop

- ↩️ **Complete Return Statements**
  - Added bare `return;` for unit-returning functions and methods
  - Return expressions are checked against their declared return type
  - Non-unit functions now reject control-flow paths that can finish without returning a value

- 🔤 **String Escape Sequences**
  - Added `\n`, `\r`, `\t`, `\\`, and `\"` decoding for string literals
  - Escapes now work consistently in expressions, match patterns, and module paths
  - Added diagnostics for unsupported escapes and unterminated string literals

- ⚡ **LLVM Backend: Full Control Flow Support**
  - If-else expressions now compile to native code
  - While loops fully functional in LLVM backend
  - Nested control structures work correctly (tested 5+ levels deep)
  - Added temp_slot mechanism for passing values across basic blocks
  - New example: `llvm_control_flow.elba` demonstrating all features

- 🎯 **LLVM Backend: Array Support**
  - Array creation with `array_new` instruction
  - Array element access with `array_get`
  - Array element mutation with `array_set`
  - Proper memory allocation using malloc
  - Arrays store size metadata in first element

- 📝 **New Examples**
  - `examples/backends/llvm_test_suite.elba` - Comprehensive test suite for LLVM features

### Fixed

- 🐛 **Optional and Union Type Safety**
  - Optional return values now accept compatible payloads while rejecting incompatible payload assignments
  - `null` is accepted only by optional types, not ordinary or union types
  - Comparisons between `null` and non-optional values are now compile-time errors

- 🐛 **Range Endpoint Overflow and LLVM Conditional Branching**
  - Range direction checks no longer subtract signed endpoints, so full-domain bounds cannot overflow during loop setup
  - Inclusive ranges exit before incrementing their final endpoint, including `MAX_INT..=MAX_INT` and `MIN_INT..=MIN_INT` with `continue`
  - Completed LLVM `jump_if_true` lowering and added checked-overflow intrinsics for native integer operations

- 🐛 **C Stack Carrier and Array Mutation Semantics**
  - Replaced cross-member union reads with a stable 64-bit carrier for integers, floats, strings, booleans, and pointers
  - Aligned generated C `array_set` stack effects with the IR interpreter and LLVM backend
  - Sequenced zero-argument function results before updating the shared operand stack, removing undefined C evaluation order

- 🐛 **Descending Range and LLVM Local Lowering**
  - Integer range loops now select `+1` or `-1` from their bounds in IR, C, and LLVM
  - `continue;` in descending ranges advances in the correct direction
  - LLVM locals are allocated in function entry blocks so branch-local first assignments dominate later uses

- 🐛 **Numeric Conversion and Runtime Consistency**
  - String parsing now rejects integer/float overflow and non-finite float results consistently
  - Float-to-int conversion now rejects non-finite and out-of-range values before truncation
  - Integer `abs` now rejects the unrepresentable minimum signed integer
  - Aligned the boxed runtime's array push/pop behavior with the language's functional array API

- 🐛 **Critical: Generic Type Substitution**
  - Fixed method return types on generic struct instances (e.g., `Box<int>.get()` now correctly returns `int`)
  - Fixed generic function return types with nested generic params (e.g., `swap<A,B>()` returning `Pair<B,A>`)
  - Fixed field access on generic structs with complex types (arrays, optionals)
  - Added `substituteTypeAlloc()` for proper recursive type substitution
  - All generic features now work correctly including nested generics

- 🐛 **LLVM Backend: Control flow value handling**
  - Fixed SSA form issues with basic block merging
  - Proper handling of values across conditional branches
  - Correct terminator placement in all basic blocks

- 🐛 **LLVM Backend: Memory management**
  - Fixed HashMap key lifecycle for basic_blocks labels
  - Proper cleanup of allocated label strings
  - Eliminated memory corruption in deeply nested control flow
  - Deep nesting (4+ levels) now works reliably

- 🐛 **Test Suite Fixes**
  - Fixed stdlib test module import paths
  - Renamed expected-fail tests to prevent false failures

### Improved

- 🚀 **Performance**: LLVM backend now handles real-world programs
- ✅ **Reliability**: Extensive testing with complex control flow patterns
- ✅ **Test Suite**: Positive and expected-failure programs are checked across the supported backends
- 📊 **Coverage**: Most common programming patterns now supported

## [0.1.0] - 2025-10-19

### Added

- 🚀 **Complete compiler implementation**
  - Lexer with full token support
  - Recursive descent parser
  - Static type checker with type inference
  - IR (Intermediate Representation) generator
  - IR optimizer with multiple optimization passes
  
- 🎯 **Multiple execution backends**
  - AST interpreter for rapid development
  - IR interpreter with optimization support
  - C code generator with feature detection
  - **LLVM backend for native code compilation** ⚡
  
- 📚 **Language features**
  - Static typing with type inference
  - Generic functions and structs
  - Optional types (`T?`)
  - Union types (`A | B`)
  - Type aliases
  - Arrays and array operations
  - Structs with methods
  - First-class functions
  - Pattern matching basics
  - Module system with imports/exports
  
- 🛠️ **Developer tools**
  - Interactive REPL with history
  - Comprehensive error reporting
  - Performance benchmarking suite
  - Verbose compilation mode
  - IR visualization
  
- 📖 **Standard library**
  - Math module (sin, cos, sqrt, abs, pow, etc.)
  - String module (manipulation, trimming, padding)
  
- 📝 **Documentation and examples**
  - 9+ working example programs
  - Comprehensive test suite (25+ tests)
  - README with usage instructions
  - LLVM backend implementation guide
  
### Technical Details

#### Compiler Pipeline

```md
Source Code → Lexer → Parser → Type Checker → IR Generator → 
  → Optimizer → Backend (AST/IR/C/LLVM) → Output
```

### Dependencies

- Zig 0.17.1
- LLVM 22 (linked by the current compiler build)
- GCC or Clang (for C code compilation, optional)

### Historical 0.1.x Limitations

- Control flow (if-else, loops) not yet fully supported in LLVM backend
- Recursion works but may have stack limitations
- No garbage collection (manual memory management required)
- Limited error recovery in parser
- Module system is basic

### Notes

This is the initial public release of Elba. The language is functional and
suitable for educational purposes, experimentation, and small projects.

Production use should carefully consider the known limitations and test
thoroughly.

## Future Roadmap

### Planned

- Garbage collection or reference counting
- Package manager
- Language server protocol (LSP) support
- More comprehensive standard library
- Async/await support
- Better error messages with suggestions

---

**Legend:**

- 🚀 Major feature
- ⚡ Performance improvement
- 🐛 Bug fix
- 📚 Documentation
- 🛠️ Tooling
- ⚠️ Breaking change
