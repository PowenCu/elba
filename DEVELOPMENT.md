# Development Guide for Elba Contributors

This guide covers the Elba codebase structure and the build and test workflow.

## Project Structure

```
elba/
├── src/
│   ├── main.zig              # Entry point and CLI handling
│   ├── frontend/             # Compiler frontend
│   │   ├── lexer.zig         # Tokenization
│   │   ├── parser.zig        # Parsing (tokens → AST)
│   │   ├── ast.zig           # Abstract syntax tree definitions
│   │   └── typechecker.zig   # Type checking and inference
│   ├── backend/              # IR and execution backends
│   │   ├── ir.zig            # Intermediate representation (IR) opcodes and builder
│   │   ├── ir_gen.zig        # AST to IR code generation
│   │   ├── ir_optimizer.zig  # IR optimization passes
│   │   ├── interpreter.zig   # AST direct interpreter
│   │   ├── ir_interpreter.zig # IR stack-based interpreter
│   │   └── llvm_codegen.zig  # LLVM IR generation and compilation
│   ├── codegen/
│   │   └── c_codegen.zig     # C code generation backend
│   └── utils/                # Utility modules
│       ├── cli.zig           # Command-line interface
│       ├── error_reporter.zig # Error reporting with line/column info
│       ├── repl.zig          # Interactive REPL mode
│       └── benchmark.zig     # Performance benchmarking
├── std/                      # Standard library (math, strings, etc.)
├── examples/                 # Example programs
├── tests/                    # Test suite
├── build.zig                 # Zig build configuration
└── run_tests.ps1             # Automated test runner
```

## Compilation Pipeline

```
Source Code (*.elba)
    ↓
Lexer (lexer.zig)
    ↓ [Tokens]
Parser (parser.zig)
    ↓ [AST]
Type Checker (typechecker.zig)
    ↓ [Checked AST]
IR Generator (ir_gen.zig)
    ↓ [IR Instructions]
IR Optimizer (ir_optimizer.zig)  [Optional]
    ↓ [Optimized IR]
    ├→ AST Interpreter (interpreter.zig)
    ├→ IR Interpreter (ir_interpreter.zig)
    ├→ C Code Generator (c_codegen.zig) → C Code → Compiler → Binary
    └→ LLVM Codegen (llvm_codegen.zig) → LLVM object file → GCC/Clang linker → Binary
```

## Building and Running

```bash
# Build the compiler
zig build

# Run an example
./zig-out/bin/elba examples/basics/hello_world.elba

# Run the REPL
./zig-out/bin/elba repl

# Type check without executing
./zig-out/bin/elba --check program.elba

# Run with verbose output
./zig-out/bin/elba --verbose program.elba

# Compile with optimizations
./zig-out/bin/elba --compile -O program.elba
```

## Testing

```powershell
# Run all tests
pwsh -File ./run_tests.ps1

# Run lexer and parser unit tests without linking LLVM
zig build test-frontend

# Verify successful examples and expected failures across every backend
pwsh -File ./verify_examples.ps1
pwsh -File ./verify_failures.ps1

# Run tests with verbose output
pwsh -File ./run_tests.ps1 -Verbose

# Benchmark examples
pwsh -File ./benchmark_examples.ps1
```

## Source Release Checklist

1. Set the same semantic version in `VERSION` and `build.zig.zon`.
2. Move the completed `CHANGELOG.md` entries from `[Unreleased]` under a dated
   version heading, then leave a fresh `[Unreleased]` section.
3. Run `zig build`, `zig build test-frontend`, `zig build test`,
   `run_tests.ps1`, `verify_examples.ps1`, and `verify_failures.ps1` on Windows
   and Linux.
4. Create and push a `vX.Y.Z` tag matching `VERSION`. CI checks the version/tag
   match and validates both platforms before publication.
5. After CI passes, publish the GitHub release from that tag. Until runtime
   dependencies are packaged and validated, publish source archives rather than
   claiming the build output is a self-contained binary release.

## Common Patterns

### Adding a New Language Feature

1. **Lexer** (`frontend/lexer.zig`): Add token type
2. **Parser** (`frontend/parser.zig`): Add grammar rule
3. **Type Checker** (`frontend/typechecker.zig`): Add type checking logic
4. **IR Generator** (`backend/ir_gen.zig`): Generate IR code
5. **IR Interpreter** (`backend/ir_interpreter.zig`): Implement execution
6. **Backends**: Add to C codegen, LLVM codegen, etc.
7. **Tests**: Add test files in `tests/`

## Runtime Memory Ownership

Native backends use a process-lifetime allocation model; there is no per-value
freeing or garbage collection.

- **C backend**: every allocation goes through `elba_malloc`, which records the
  pointer in a growable registry. `elba_cleanup` frees all registered pointers
  and runs via `atexit` and on runtime-error exits. Allocation failure is fatal.
- **LLVM backend**: allocations use raw `malloc` and are intentionally not
  tracked or freed; the operating system reclaims memory when the process
  exits. Long-running or embedding use is therefore not supported.
- **Interpreters**: the AST and IR interpreters allocate through the caller's
  allocator (arena-backed in the CLI/REPL), so memory lives as long as the
  execution environment.

`examples/backends/native_allocation_growth.elba` is the regression test for registry
growth under many allocations across all backends.

## Performance Considerations

- **IR Interpreter and LLVM Backend**: Performance depends on workload; no verified relative speedup is published.
- **Optimization**: Use `-O` flag to enable IR optimizations
- **Benchmarking**: `benchmark_examples.ps1` measures the default interpreter; it is not a backend comparison.

## Debugging Tips

```bash
# Show AST structure
./zig-out/bin/elba --ast program.elba

# Show IR code
./zig-out/bin/elba --compile --show-ir program.elba

# Type checking only
./zig-out/bin/elba --check program.elba

# Verbose output
./zig-out/bin/elba --verbose program.elba
```

## Current Limitations

See [LANGUAGE_STATUS.md](LANGUAGE_STATUS.md) for verified language and backend
support. Native programs currently use process-lifetime ownership; long-lived
embedding and tracing collection are not supported.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for contribution and pull request guidance.
