# 🚀 Elba Programming Language

<div align="center">

**A modern, statically-typed programming language with multiple compilation backends**

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Zig](https://img.shields.io/badge/Zig-0.17.1-orange.svg)](https://ziglang.org/)
[![Status](https://img.shields.io/badge/Status-Alpha-yellow.svg)]()

[Features](#-features) •
[Installation](#-installation) •
[Quick Test](#quick-test) •
[Examples](examples/) •
[Documentation](#documentation)

</div>

---

## 📖 About

Elba is a statically-typed programming language designed for clarity, performance, and developer productivity. It features a powerful type system with generics, type inference, and multiple compilation backends including **LLVM for native code generation**.

### Why Elba?

- 🎯 **Static Typing with Inference** - Type safety without verbose annotations
- ⚡ **Multiple Backends** - From rapid prototyping to native performance  
- 🧩 **Generics** - Write reusable, type-safe code
- 🛡️ **Explicit Optional Values** - Optional and union types make nullable state visible in signatures
- 🔧 **Modern Tooling** - Interactive REPL, error reporting, benchmarks
- 📦 **Module System** - Organize code with file-based imports

## ✨ Features

### Language Features
- ✅ Static type checking with type inference
- ✅ Generic functions and structs with type parameters
- ✅ Optional types (`T?`) for null safety
- ✅ Union types (`A | B | C`)
- ✅ Result types (`Result<T, E>`) with `ok`/`err` and `?` error propagation
- ✅ Async functions returning `Future<T>` with `await`
- ✅ Closures with lexical capture and named-function aliases
- ✅ Type aliases for better code documentation
- ✅ Functions, recursion, and generic calls
- ✅ Checked 64-bit integer arithmetic, exact integer exponentiation, bitwise/shift operators, and compound assignment
- ✅ Arrays with indexing, mutation, iteration, and functional helpers
- ✅ String indexing and I/O builtins (`read_line`, `get_args`, `exit`, `assert`)
- ✅ Structs with methods and typed scalar fields across native backends
- ✅ Module system with imports and exports

### Compiler & Tooling
- 🚀 **Multiple Execution Backends**
  - AST Interpreter (instant execution)
  - IR Interpreter
  - C Code Generator
  - **LLVM Backend** ⚡
    - Control-flow constructs including if/else and loops
    - Native machine code generation
    - Optimized binary output
    - Current backend coverage and limitations: [LANGUAGE_STATUS.md](LANGUAGE_STATUS.md)
  
- 🛠️ **Developer Tools**
  - Interactive REPL with history
  - Comprehensive error messages
  - Performance benchmarking
  - IR visualization
  - Verbose debugging mode

### Standard Library
- 📐 **Math Support** - Numeric helpers plus a source-level math module
- 📝 **String Support** - Concatenation, slicing, splitting, trimming, search, padding, and repetition

## 🚀 Installation

### Prerequisites
- **Zig 0.17.1** ([Download](https://ziglang.org/download/))
- **LLVM 23** for the currently linked compiler backend
- **GCC or Clang** to build native executables through the C or LLVM backends
  (not required for interpreter-only use)
- **PowerShell 7 (`pwsh`)** to run the cross-platform test scripts

### Building from Source

```bash
# Clone the repository
git clone https://github.com/powencu/elba.git
cd elba

# Build the compiler
zig build

# LLVM_ROOT, LLVM roots on PATH, and common install locations are detected automatically.
# If discovery does not find your LLVM installation:
zig build -Dllvm-include-dir=/path/to/llvm/include -Dllvm-lib-dir=/path/to/llvm/lib

# Verify installation
./zig-out/bin/elba --version
```

LLVM 23 development headers and libraries are required. On Windows, `zig build`
installs the LLVM runtime DLLs alongside `elba.exe` so the built compiler and test
scripts can run without a separate `PATH` change. If a custom LLVM distribution
uses additional runtime DLLs, keep its `bin` directory on `PATH`.

### Quick Test

```powershell
# Run an example
./zig-out/bin/elba examples/basics/hello_world.elba

# Start the REPL
./zig-out/bin/elba repl

# Run the test suite
pwsh -File ./run_tests.ps1

# Check exact AST, IR, C, and LLVM output parity
pwsh -File ./verify_examples.ps1

# Check expected failures across every backend
pwsh -File ./verify_failures.ps1
```

## Documentation

- [Language reference](ELBA.md) — grammar, built-ins, and language semantics
- [Language status](LANGUAGE_STATUS.md) — verified backend support and known gaps
- [Development guide](DEVELOPMENT.md) — architecture, build, and test workflows
- [Contributing guide](CONTRIBUTING.md) — contribution and pull request process
- [Changelog](CHANGELOG.md) — project history

## 📜 License

Elba is released under the [MIT License](LICENSE).

---

<div align="center">

**Made with ❤️ by the Elba Community**

</div>
