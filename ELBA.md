# Elba Language Grammar

Formal grammar specification for the Elba programming language.  
Notation: Extended Backus–Naur Form (EBNF). `*` = zero or more, `+` = one or more, `?` = optional, `|` = alternation, `( )` = grouping.

---

## Top Level

```ebnf
program     ::= statement* EOF

statement   ::= const_decl
              | let_decl
              | fn_decl
              | struct_decl
              | type_alias
              | import_stmt
              | return_stmt
              | expr_stmt
```

---

## Declarations

```ebnf
const_decl  ::= "const" IDENT ( ":" type )? "=" expr ";"

let_decl    ::= "let" IDENT ( ":" type )? "=" expr ";"

fn_decl     ::= "async"? "fn" IDENT type_params? "(" param_list? ")" ( "->" type )? block

struct_decl ::= "struct" IDENT type_params? "{" struct_member* "}"

struct_member ::= field_decl | method_decl

field_decl  ::= IDENT ":" type ";"

method_decl ::= "fn" IDENT "(" param_list? ")" ( "->" type )? block ";"?

type_alias  ::= "type" IDENT "=" type ";"

import_stmt ::= "take" STRING ";"
              | "take" "{" import_list "}" "from" STRING ";"

import_list ::= IDENT ( "," IDENT )*

return_stmt ::= "return" expr? ";"

break_stmt  ::= "break" ";"

continue_stmt ::= "continue" ";"

expr_stmt   ::= expr ( ";" )?
```

> Note: The trailing semicolon is optional after block expressions (`if`, `while`, `for`, `match`, bare blocks).

---

## Parameters & Type Parameters

```ebnf
param_list  ::= param ( "," param )*

param       ::= IDENT ":" type

type_params ::= "<" IDENT ( "," IDENT )* ">"
```

---

## Types

```ebnf
type        ::= base_type "?"?          (* optional wrapping *)
              | base_type ( "|" base_type )+   (* union type *)
              | base_type

base_type   ::= "int"
              | "float"
              | "str"
              | "bool"
              | "[" "]" base_type       (* array type:  []int, []str, … *)
              | "Result" "<" type "," type ">"   (* builtin result type *)
              | "Future" "<" type ">"            (* builtin future type *)
              | "fn" "(" ( type ( "," type )* )? ")" ( "->" type )?   (* function type *)
              | IDENT type_args?        (* user-defined / generic instance *)

type_args   ::= "<" type ( "," type )* ">"
```

---

## Expressions (lowest to highest precedence)

```ebnf
expr        ::= assignment

assignment  ::= IDENT "=" assignment
              | IDENT compound_op "=" assignment
              | coalesce

compound_op ::= "+" | "-" | "*" | "/" | "%" | "**" | "<<" | ">>" | "&" | "|" | "^"

coalesce    ::= logical_or ( "??" coalesce )?

logical_or  ::= logical_and ( "||" logical_and )*

logical_and ::= equality ( "&&" equality )*

equality    ::= bit_or ( ( "==" | "!=" ) bit_or )*

bit_or      ::= bit_xor ( "|" bit_xor )*

bit_xor     ::= bit_and ( "^" bit_and )*

bit_and     ::= comparison ( "&" comparison )*

comparison  ::= shift ( comp_op shift )*
              | shift "is" "not"? type

comp_op     ::= "<" | "<=" | ">" | ">="

shift       ::= add_sub ( ( "<<" | ">>" ) add_sub )*

add_sub     ::= mul_div ( ( "+" | "-" ) mul_div )*

mul_div     ::= power ( ( "*" | "/" | "%" ) power )*

power       ::= unary ( "**" power )?      (* right-associative *)

unary       ::= "!" unary
              | "-" unary
              | "~" unary
              | "await" unary
              | postfix

postfix     ::= primary ( postfix_op )*

postfix_op  ::= "." IDENT "(" arg_list? ")"   (* method call *)
              | "." IDENT                       (* field access *)
              | "[" expr "]"                    (* array index  *)
              | "!"                              (* optional unwrap *)
              | "?"                              (* optional/result propagation *)

primary     ::= INT_LIT
              | FLOAT_LIT
              | STRING_LIT
              | "true" | "false"
              | "null"
              | IDENT type_args? "{" field_init_list "}"   (* struct init *)
              | "ok" "(" expr ")"                          (* result ok   *)
              | "err" "(" expr ")"                         (* result err  *)
              | IDENT type_args? "(" arg_list? ")"         (* fn call     *)
              | IDENT                                       (* variable    *)
              | "(" expr ")"
              | "[" ( expr ( "," expr )* )? "]"            (* array lit   *)
              | block
              | if_expr
              | while_expr
              | for_expr
              | match_expr
```

---

## Compound Expressions

```ebnf
block       ::= "{" statement* expr? "}"

if_expr     ::= "if" "(" expr ")" block ( "else" ( if_expr | block ) )?

while_expr  ::= "while" "(" expr ")" block

for_expr    ::= "for" "(" IDENT "in" expr ( ".." "="? expr )? ")" block

match_expr  ::= "match" "(" expr ")" "{" match_arm ( "," match_arm )* ","? "}"

match_arm   ::= pattern "=>" expr

pattern     ::= "is" type ( "as" IDENT )?        (* type test / payload binding *)
              | ( "ok" | "err" ) "(" ( IDENT | "_" )? ")"   (* result payload binding *)
              | "_"                              (* wildcard *)
              | IDENT                             (* binding *)
              | signed_int ( ".." signed_int )? (* integer literal / range *)
              | signed_float                     (* float literal *)
              | STRING_LIT
              | "true" | "false"
              | "null"

signed_int   ::= "-"? INT_LIT
signed_float ::= "-"? FLOAT_LIT
```

Integer ranges choose their direction from their bounds: `1..5` increments and `5..1` decrements. Adding `=` includes the final bound. `break;` and `continue;` always target the nearest enclosing loop.
Match arms are checked in source order. `is Type` tests a value's runtime type, and `is Type as name` binds the matching value in that arm. Boolean matches may omit a catch-all after covering both values, integer matches may omit one when their literal/range union covers the full signed 64-bit domain, union matches may cover each member with type patterns, optional matches may cover the payload type plus `null`, and `Result` matches may cover both `ok(...)` and `err(...)` payload patterns. Other subject types require a wildcard, binding, or matching type-pattern catch-all.
Inside a function returning an optional type, postfix `?` propagates `null` from an optional expression and unwraps its payload otherwise. The expression must be optional, and its payload must be compatible with the enclosing function's optional return type. Inside a function returning `Result<T, E>`, postfix `?` on a `Result` expression returns the error value unchanged when it is an `err`, and unwraps the `ok` payload otherwise; the result's error type must be compatible with the enclosing function's error type.

`ok(payload)` and `err(payload)` build `Result` values. The unconstrained side of a freshly built value is compatible with any result type whose other side matches, so `ok(42)` may be returned from a function declared `-> Result<int, str>`.

An `async fn` declaration returns `Future<T>` where `T` is its declared return type. Calling an async function executes it eagerly and returns a completed future; `await future` unwraps the completed value. `await` is valid inside async functions and at the top level, and requires a `Future` operand. Async generic functions are supported. `Result` and `Future` are builtin type names and shadow user-defined structs with those names in type position.

Top-level functions can be passed as arguments to parameters declared with function types (for example `operation: fn(int) -> int`) and invoked through those parameters. Nested closures cannot be passed, function values cannot be returned or stored in aggregates, and function values are not comparable.

---

## Initializer Helpers

```ebnf
field_init_list ::= field_init ( ";" field_init )* ";"?

field_init  ::= IDENT ":" expr

arg_list    ::= expr ( "," expr )*
```

---

## Tokens (Lexical Rules)

```ebnf
INT_LIT     ::= [0-9] ( [0-9] | "_" )*
              | "0x" [0-9a-fA-F] ( [0-9a-fA-F] | "_" )*   (* hex *)
              | "0b" [01] ( [01] | "_" )*                  (* binary *)
              | "0o" [0-7] ( [0-7] | "_" )*                (* octal *)

FLOAT_LIT   ::= [0-9] ( [0-9] | "_" )* "." [0-9] ( [0-9] | "_" )*

STRING_LIT  ::= '"' ( [^"\\\r\n] | "\\" ( '"' | "\\" | "n" | "r" | "t" ) )* '"'

IDENT       ::= [a-zA-Z_] [a-zA-Z0-9_]*

COMMENT     ::= "//" [^\n]* "\n"      (* ignored *)

WHITESPACE  ::= [ \t\r\n]+            (* ignored *)
```

### Keywords (reserved — cannot be used as identifiers)

```
const   let     fn      return  break   continue
struct  type
if      else    while   for     in      match
true    false   null    is      not     as
async   await
int     float   str     bool
take    from
```

### Operators & Punctuation

| Token | Literal |
|-------|---------|
| `+` `-` `*` `/` `%` `**` | arithmetic |
| `&` `\|` `^` `<<` `>>` `~` | bitwise (int operands only) |
| `==` `!=` `<` `<=` `>` `>=` | comparison |
| `&&` `\|\|` `!` | logical |
| `=` `+=` `-=` `*=` `/=` `%=` `**=` `<<=` `>>=` `&=` `\|=` `^=` | assignment |
| `->` | return type arrow |
| `=>` | match arm arrow |
| `..` | range separator (in patterns) |
| `?` | optional type modifier |
| `??` | lazy null coalescing |
| `\|` | union type / pipe |
| `(` `)` `{` `}` `[` `]` | grouping / blocks |
| `;` `:` `,` `.` | punctuation |

---

## Operator Precedence Summary

| Level | Operators | Associativity |
|-------|-----------|---------------|
| 1 (lowest) | `=` `+=` `-=` `*=` `/=` `%=` `**=` `<<=` `>>=` `&=` `\|=` `^=` | Right |
| 2 | `??` | Right |
| 3 | `\|\|` | Left |
| 4 | `&&` | Left |
| 5 | `==` `!=` | Left |
| 6 | `\|` (bitwise OR) | Left |
| 7 | `^` (bitwise XOR) | Left |
| 8 | `&` (bitwise AND) | Left |
| 9 | `<` `<=` `>` `>=` `is` `is not` | Left |
| 10 | `<<` `>>` | Left |
| 11 | `+` `-` | Left |
| 12 | `*` `/` `%` | Left |
| 13 | `**` | Right |
| 14 | `!` `-` `~` `await` (prefix unary) | Right |
| 15 | `.field` `.method()` `[index]` postfix `!` `?` | Left |
| 16 (highest) | literals, identifiers, `()`, blocks | — |

---

## Built-in Functions

| Category | Signatures |
|----------|------------|
| Output | `print(value) -> unit`, `println(value) -> unit` (scalars, recursively nested printable arrays/structs, and printable optional, union, `Result`, and `Future` values) |
| Strings | `str_len(str) -> int`, `str_concat(str, str) -> str`, `str_substring(str, int, int) -> str`, `str_char_at(str, int) -> str`, `str_byte_at(str, int) -> int`, `str_from_byte(int) -> str` |
| String helpers | `str_split(str, str) -> []str`, `str_trim(str) -> str`, `str_contains(str, str) -> bool` |
| Input | `read_line() -> str`, `get_args() -> []str` |
| Files | `read_file(str) -> str`, `write_file(str, str) -> unit`, `file_exists(str) -> bool` |
| Process | `exit(int) -> unit`, `assert(bool, str) -> unit`, `run_command(str) -> int` |
| Parsing | `str_to_int(str) -> int`, `str_to_float(str) -> float` |
| Formatting | `int_to_str(int) -> str`, `float_to_str(float) -> str`, `bool_to_str(bool) -> str` |
| Conversion | `int_to_float(int) -> float`, `float_to_int(float) -> int` |
| Math | `abs(T) -> T`, `min(T, T) -> T`, `max(T, T) -> T`, where `T` is `int` or `float` |
| Float math | `sqrt(float) -> float`, `floor(float) -> float`, `ceil(float) -> float` |
| Arrays | `array_len([]T) -> int`, `array_push([]T, T) -> []T`, `array_pop([]T) -> []T`, `array_slice([]T, int, int) -> []T` |

Substring and array-slice end indices are exclusive. `str_split` treats its delimiter as a complete string and rejects an empty delimiter. Parsing consumes the entire input; leading whitespace, trailing characters, overflow, and non-finite float results are runtime errors. `float_to_int` truncates toward zero and rejects non-finite or out-of-range values. Integer `abs` rejects the minimum signed integer because its positive value is not representable. Array helpers are functional: they return a new array and leave the input array unchanged. `array_pop` rejects an empty array. `str_char_at(s, i)` returns the one-character string at byte index `i` (identical to `s[i]`) and rejects out-of-bounds indices. `str_byte_at(s, i)` returns the byte value (0–255) at byte index `i`, and `str_from_byte(b)` builds a one-byte string from a value in 0–255; both reject out-of-range inputs at runtime. `read_line()` reads one line from standard input without its trailing newline (a trailing `\r` is also stripped) and returns `""` at end of input. `get_args()` returns the program arguments given after the script path (`elba program.elba a b` yields `["a", "b"]`); the script path itself is excluded. `exit(code)` terminates the program with the given status code. `assert(condition, message)` does nothing when the condition holds and otherwise reports the message and terminates with a failure status. `read_file(path)` returns the entire file content as a string and is a runtime error when the file cannot be opened; `write_file(path, content)` creates or truncates the file and writes the content; `file_exists(path)` reports whether a file exists at the path. Paths are interpreted relative to the process working directory. `run_command(command)` executes the string through the platform shell (`cmd /c` on Windows, `/bin/sh -c` elsewhere) with inherited standard streams and returns the command's exit code, or `-1` when the command cannot be started.

---

## Notes & Constraints

- **Mutability:** `const` bindings are immutable. `let` bindings are mutable and may be reassigned with `=`.
- **Bitwise operators:** `&`, `|`, `^`, `<<`, `>>`, and prefix `~` operate on `int` operands only and reject other types at compile time. Shift amounts must be between 0 and 63 at runtime; `>>` is an arithmetic (sign-extending) shift and `<<` discards overflowed high bits. In type position `|` still separates union members; in expression position it is bitwise OR.
- **Compound assignment:** `x op= e` is shorthand for `x = x op e` for `op` in `+ - * / % ** << >> & | ^`, and works for variables, struct fields, and array elements. The target expression is duplicated by the desugaring, so a side-effecting target subexpression (such as an index computed by a function call) is evaluated twice.
- **String indexing:** `s[i]` returns a one-character `str` (byte-indexed, bounds-checked like array indexing). Strings are immutable, so `s[i] = c` is not allowed; use `str_concat`/`str_substring` to build new strings.
- **Semicolons:** Required after most statements, but optional after block-valued expressions (`if`, `while`, `for`, `match`, `{ … }`).
- **Struct initialisation:** Fields are separated by `;` (not `,`), e.g. `Point { x: 1; y: 2 }`.
- **Generic type args in expressions:** `<…>` is parsed as type arguments only when immediately followed by `{` (struct init) or `(` (function call); otherwise `<` is treated as a comparison operator.
- **Empty arrays:** An empty literal needs an expected array type, for example `const values: []int = [];`. Context propagates through nested literals, calls, returns, control-flow results, assignments, fields, methods, array helpers, and unambiguous optional/union payloads. `const rows: [][]int = [[1], []];` is valid; `[]int | []str = []` is ambiguous and rejected.
- **`is` / `is not`:** Type-check expressions and always evaluate to `bool`. Array checks compare the complete element type, including nested arrays and aliases. Example: `x is int`, `rows is [][]int`.
- **Optional and union values:** `T?` is the nullable form and may contain `null`; `A | B` contains one listed non-null payload. `null` is not implicitly a member of a union.
- **Optional operations:** `value!` unwraps a present optional and fails at runtime for `null`. `value ?? fallback` evaluates and returns the fallback only when `value` is `null`.
- **Result operations:** `ok(payload)` / `err(payload)` build `Result<T, E>` values. Postfix `?` propagates the error unchanged from a result-returning function. Results compare by side and payload value.
- **Async:** `async fn` calls return `Future<T>`; execution is eager (no scheduler or suspension). `await` unwraps a completed future and is valid inside async functions and at the top level.
- **Equality:** Arrays and structs compare recursively by value. Optional and union equality compares both the active payload type and its value.
- **`for` loops:** Support arrays and integer ranges. Ranges may be ascending or descending and may use an inclusive end (`..=`).
- **Negative number literals:** Represented as unary negation applied to a positive literal (e.g., `0 - 5` or `-5`). There is no standalone negative integer token.
- **Integer literals:** Decimal, hex (`0xFF`), binary (`0b1010`), and octal (`0o17`) forms are supported, with `_` as a digit separator (`1_000_000`). Invalid digits for the chosen base are compile errors. Float literals are decimal only.
- **String escapes:** String literals support `\n`, `\r`, `\t`, `\\`, and `\"`. Other escape sequences are compile errors, and raw newlines are not allowed inside a string literal.
- **Module paths:** Must be string literals; resolved relative to the importing file's directory.
- **Logical operators:** `&&` and `||` short-circuit: the right operand is evaluated only when the left operand does not decide the result.
- **Standard library:** The `std/` directory ships importable modules — `collections.elba` (generic `Vec<T>`, `Stack<T>`, `Queue<T>`, `Map<K, V>`, `Set<T>`), `char.elba` (ASCII classification/conversion), `string.elba` (`join`, `replace`, `count_substr`, `reverse`, `compare`, case conversion, `split_lines`), `sort.elba` (quicksort/binary search for `int`/`float`/`str`), `path.elba` (basename/dirname/extension/join), `io.elba` (line-based file/stdin helpers), `os.elba` (argument and command helpers), `random.elba` (deterministic seeded `Rng`), and `math.elba` (`pow_int`, `gcd`, `lcm`, `factorial`, `clamp_int`, `isqrt`). Import them by relative path, e.g. `import "../std/collections.elba";`.
