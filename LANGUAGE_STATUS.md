# Elba Language Status

This file separates working language behavior from syntax or IR operations that are still partial. The executable examples are the compatibility contract: `verify_examples.ps1` runs each one through the AST interpreter, IR interpreter, generated C, and LLVM, then compares their output exactly.

## Verified across every backend

- Checked integer arithmetic, exact integer power, mixed numeric coercion, float arithmetic, comparisons, boolean operators, and precedence for typed scalar expressions
- Bitwise operators (`&`, `|`, `^`, `<<`, `>>`, `~`) on `int` operands with runtime-checked shift amounts (0–63), and compound assignment (`+=`, `-=`, `*=`, `/=`, `%=`, `**=`, `<<=`, `>>=`, `&=`, `|=`, `^=`) for variables, struct fields, and array elements via parser desugaring
- I/O and process builtins: `read_line()` (stdin line without newline, `""` at EOF), `get_args()` (program arguments after the script path), `exit(code)`, `assert(condition, message)`, `read_file`/`write_file`/`file_exists` (whole-file access relative to the working directory), and `run_command(command)` (shell execution with inherited stdio, returning the exit code)
- Hex (`0x`), binary (`0b`), and octal (`0o`) integer literals with underscore separators, including in match patterns
- `const` and `let`, assignment, lexical block scope, and recursive calls
- `if`/`else`, `while`, array `for`, ascending/descending integer-range `for`, and nearest-loop `break`/`continue`
- Functions, early returns, recursion, inferred named-function aliases with indirect call syntax, and generic functions with concrete call-site scalar/array return representations plus direct generic tagged optional/union payloads
- Arrays, recursively context-typed empty literals in expected-type and unambiguous tagged-payload positions, exact `is []T` identity, checked indexing, mutable element assignment, length-based iteration, functional push/pop/slice helpers, typed scalar element loads, and recursive structural equality
- Struct construction, field access, mutable field assignment, methods, generic structs, concrete scalar field/method representations (including `Box<float>`-style instances), and recursive structural equality
- String literals, supported escapes, value equality, concatenation, substring bounds, split/trim/search, byte-indexed `s[i]` and `str_char_at(s, i)` one-character access with bounds checks, `str_byte_at`/`str_from_byte` byte-value access, scalar printing, parsing, formatting, and numeric conversions
- Numeric `abs`/`min`/`max`, square root, floor, and ceiling
- Match subjects including computed expressions and calls; signed integer/float, string, boolean, and null literals; integer ranges; wildcard and variable-binding arms; `is Type` runtime type patterns with optional payload binding; and exhaustive boolean/full-`i64`, union-member, and optional-payload coverage
- Primitive `is` / `is not` checks plus concrete struct and generic-instance checks for tagged union payloads
- Type aliases, tagged optional/union storage with distinct `null` and zero-bit payloads, postfix optional unwrap and optional-return propagation, lazy null coalescing, optional/union equality, selective imports, full imports, and stdlib imports
- `Result<T, E>` values built with `ok(payload)` / `err(payload)`, postfix `?` error propagation from result-returning functions (the error value is returned unchanged), and result equality across all backends
- `async fn` declarations returning `Future<T>`, `await` inside async functions (and at top level), and `is Future<T>` checks; async calls execute eagerly and `await` unwraps the completed future
- Short-circuit `&&`/`||` evaluation in the AST and IR backends (native backends lower through the same IR), so guard patterns such as `i < len && arr[i] == x` do not evaluate the right operand when the left decides the result
- Standard library modules in `std/`: `collections.elba` (generic `Vec<T>`, `Stack<T>`, `Queue<T>`, `Map<K, V>`, `Set<T>`), `char.elba` (ASCII classification/conversion), `string.elba` (`join`, `replace`, `count_substr`, `reverse`, `compare`, case conversion, `split_lines`), `sort.elba` (quicksort/binary search for `int`/`float`/`str`), `path.elba` (basename/dirname/extension/join), `io.elba` (line-based file/stdin helpers), `os.elba` (argument/command helpers), `random.elba` (deterministic seeded `Rng`), and `math.elba` (`pow_int`, `gcd`, `lcm`, `factorial`, `clamp_int`, `isqrt`)
- AST source spans on every expression/statement node (parser-populated), with span-aware typechecker diagnostics; `elba fmt <file>` line-based formatter (brace indentation, trailing-whitespace trim, comments preserved)

The full AST test corpus also has matching IR-interpreter output. Native C/LLVM parity is enforced for the programs in `examples/`.

## Partial or not yet implemented

- String and float matches still require a catch-all arm. Nested type-destructuring patterns are not implemented; `is Type as name` binds the matched value directly.
- Tagged unions retain precise primitive, user-struct, and concrete generic-instance payload identity, including generic-instance payloads produced by generic functions (`generics/generic_payload_identity.elba`). Type patterns can test and bind these payloads in matches, with union-member exhaustiveness checked across all backends.
- Generic tagged optional/union payloads use runtime type descriptors and scalar tags across IR, C, and LLVM. Nested descriptors such as `Box<T>?` are covered by the `generics/generic_nested_tagged_values.elba` parity regression.
- Typed IR metadata preserves scalar arithmetic and call representations through literals, locals, parameters, generic call-site results, struct fields, array indexing, and tagged optional/union boundaries.
- All registered builtins have AST, IR, C, and LLVM lowering. Scalars and recursively nested arrays/structs whose fields are printable have cross-backend output parity, including directly instantiated generic fields. Optional, union, `Result`, and `Future` values are printable as well (`tagged/printable_tagged_values.elba`); optionals print their payload or `null`, unions print the active payload, results print as `ok(payload)`/`err(payload)`, and futures print as `future(payload)`.
- LLVM control-flow joins spill live simulated-stack values through entry-block slots and require consistent stack depths on incoming edges. The parity corpus covers nested value branches, early returns, loop-containing argument expressions, matches inside loops, early exits from nested loops, and values carried across loop joins (`backends/llvm_control_flow_joins.elba`, `backends/llvm_join_stress.elba`).
- Nested named functions capture lexical values at declaration time and can be stored in direct local aliases and invoked across the AST, IR, C, and LLVM backends. Captures are immutable within the closure; function values are not comparable, cannot be returned, and cannot be stored in aggregates. Top-level functions (and aliases to them) can be passed to parameters declared with function types such as `fn(int) -> int` and invoked through those parameters (`functions/function_value_passing.elba`); nested closures cannot be passed. Anonymous closures are not implemented.
- Async execution is eager: an `async fn` call runs to completion immediately and returns a completed `Future<T>`; there is no scheduler, suspension, or concurrency. Async generic functions are supported (`async/async_generics.elba`). `Result` and `Future` are builtin type names and shadow user-defined structs with those names in type position.
- Postfix `?` propagates optional nulls and result errors. `ok(payload)` / `err(payload)` match patterns bind the payload (or discard it with `_` / `()`), with exhaustiveness requiring both sides or a catch-all (`matching/result_match_patterns.elba`).
- Native memory ownership is process-lifetime: the C backend tracks allocations and frees them at exit, while the LLVM backend relies on OS reclamation at exit. See the runtime memory ownership section in [DEVELOPMENT.md](DEVELOPMENT.md).

## Verification

```powershell
# Frontend unit tests
zig build test-frontend

# Language test corpus
powershell -ExecutionPolicy Bypass -File .\run_tests.ps1

# Exact output parity for all executable examples
powershell -ExecutionPolicy Bypass -File .\verify_examples.ps1

# Rejection/runtime-failure parity for every expected-failure fixture
powershell -ExecutionPolicy Bypass -File .\verify_failures.ps1
```

Elba currently targets Zig 0.17.1.
