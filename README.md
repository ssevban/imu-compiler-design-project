# Imu: a small functional language compiled to LLVM IR

BIL 463 final project. Solo project.

- Implementation path: **A** (C + flex + Bison, emits LLVM IR as `.ll` text)
- Language: **Imu**, source files `.imu`. Full definition in [SPEC.md](SPEC.md).

## Imu is a functional language with C-like syntax

The assignment fixes the semantics and leaves the syntax free ("You choose the name, syntax, and
personality of your language"). Imu keeps every functional rule of the assignment and only writes
it in a C-like surface so that it reads like the code most people and LLMs have seen:

| Functional core (assignment) | Imu | Note |
|---|---|---|
| `let x = e1 in e2`, lexical scope, shadowing | `int x = e1;` followed by the rest of the block | the name is bound once and never changes: no assignment exists, `x = 2;` is a compile error. Each binding becomes one SSA value, no `alloca`. Shadowing needs an inner block: declaring `x` twice in the same block is an error, as in C |
| `if e1 then e2 else e3` as an expression | `e1 ? e2 : e3` | both branches must have the same type; compiled to `br` + `phi` |
| `fun (x: int) -> e` | `(int x) => e` | anonymous function, may not capture (error), lifted to a top-level LLVM function |
| `int -> int`, higher-order functions | `int(int)` | functions are values: passed as arguments, stored in variables, called through `ptr`. They cannot be returned: without closures (not required by the assignment) a returned function could not capture anything, so return types are only `int` or `bool` |
| no loops, no mutation | no `for`, no `while`, no `=` on variables | repetition is recursion (also mutual recursion) |
| strict, left-to-right, call-by-value, no partial application | same | `&&`, `\|\|`, `?:` short-circuit |

The assignment's own example program, written in Imu, prints `10` like the original:

```c
int double(int x) { return x * 2; }
int apply(int(int) f, int x) { return f(x); }      // takes a function as an argument
int fact(int n) {
    return n <= 1 ? 1 : n * fact(n - 1);            // if-then-else as an expression
}
int answer() {
    int x = 5;                                       // let x = 5 in
    int y = apply(double, x);                        // let y = apply double x in
    return y > fact(3) ? y : fact(3);                // if y > fact 3 then y else fact 3
}
int main() {
    print_int(answer());
    return 0;
}
```

Its IR has the same shape as the example in the assignment: `int x = 5;` emits no instruction
(the constant flows straight into `call @fpl.apply(ptr @fpl.double, i32 5)`), and `?:` becomes
`br` to `then`/`else` blocks joined by `phi i32 [ %t.1, %then.1 ], [ %t.4, %else.1 ]`.
The compiler handles `return` and statement-level `if` directly, but each has an expression
equivalent: a body `{ int x = e; ...; return r; }` means `let x = e in ... r`,
`if (c) { return a; } return b;` means `c ? a : b`, and `print_int(x);` means
`let _ = print_int x in ...`. Printing is the only side effect, and nothing can change state.

## Toolchain (tested on macOS 27, arm64)

| Tool | Version | Used for |
|---|---|---|
| LLVM (`opt`) | 22.1.3 (Homebrew) | `opt -passes=verify` on every generated `.ll` |
| clang | Apple clang 21.0.0 | compiling and linking `.ll` with `runtime.c` |
| flex | 2.6.4 | lexer generator |
| GNU Bison | 3.8.2 (3.8 or newer is required; macOS ships 2.3) | parser generator |
| C compiler | any C11 compiler (`cc`) | building the compiler |

`Makefile` and `run_tests.sh` default to the Homebrew paths
`/opt/homebrew/opt/bison/bin/bison` and `/opt/homebrew/opt/llvm/bin/opt`. Override them if your
paths differ: `make BISON=bison` and `OPT=opt ./run_tests.sh`.

## Build and run

```bash
make                                         # builds ./fplc
./fplc examples/factorial.imu --emit-ll -o factorial.ll
clang factorial.ll runtime.c -o factorial
./factorial                                  # prints 120
```

The generated IR names no target triple, so it stays target-independent; clang fills in its own
target and may warn "overriding the module target triple" (harmless, `-w` silences it).

## Command line

```bash
./fplc prog.imu --emit-ast                   # print the AST as a tree
./fplc prog.imu --emit-ll -o prog.ll         # write LLVM IR (stdout without -o)
./fplc prog.imu --check                      # parse and type check only
./fplc prog.imu --interp                     # run with the reference interpreter
./fplc prog.imu --emit-dot -o ast.dot        # AST as a Graphviz graph
./fplc prog.imu --emit-png -o ast.png        # AST rendered to PNG (needs Graphviz `dot`)
./fplc prog.imu --check --diagnostics=json   # errors as one JSON document (bonus)
```

Errors are printed to stderr as `file:line:col: error: message`, the exit code is 1 and no output
file is written. Independent errors are all reported in one run. Exit code 0 means success.

## Tests

```bash
./run_tests.sh                               # builds fplc, runs every test, prints PASS/FAIL
```

| Directory | Contents | Check |
|---|---|---|
| `tests/valid/` | 19 programs + `.expected` stdout (hand-computed) | `opt -verify`, run at `-O0` and `-O2`, and with the reference interpreter; all must match |
| `tests/errors/` | 29 programs (10 syntax, 19 type) + `.expected` stderr | exit code 1, exact diagnostics |
| `tests/recovery/` | 7 programs with several independent errors | exit code 1, exact diagnostics, no cascades |
| `tests/runtime/` | division and remainder by zero | nonzero exit, stderr and stdout before the error |
| `tests/json/` | 4 programs for `--diagnostics=json` | exact JSON, and parsed as JSON |
| (all valid programs) | truncation test | every byte prefix of every valid program and example must not crash or hang the compiler |
| `examples/` | 3 demo programs | `.ll` regenerated and verified on every run |

`src/interp.c` is a reference interpreter that shares only the parser and type checker with the
code generator, so expected outputs are never validated against the compiler itself.

## Layout

```
SPEC.md            language specification
src/lexer.l        flex lexer
src/parser.y       Bison grammar, AST construction, panic-mode error recovery
src/ast.c/.h       AST, --emit-ast / --emit-dot printers
src/typecheck.c/.h type checker
src/codegen.c/.h   LLVM IR generator
src/interp.c/.h    reference interpreter
src/diag.c/.h      diagnostics (text and JSON)
src/main.c         command-line driver
runtime.c          print built-ins and the division-by-zero handler
run_tests.sh       one-command test runner
tests/             valid/ errors/ recovery/ runtime/ json/
examples/          demo programs and their generated .ll files
llm/               LLM experiment: tasks, scripts, results, token counts
REPORT.pdf         project report
```

## LLM experiment

`llm/run.sh <round>` gives an LLM (Claude Haiku, through `claude -p` with no tools) only `SPEC.md`
and one task, then compiles, runs and records the result (`llm/results/<round>/results.tsv`),
with one repair round that feeds the compiler's diagnostics back. `llm/repair_raw.sh` runs the
repair loop on the unmodified replies. `llm/tokens/` compares tiktoken counts against Python and
OCaml. Results are summarized in the report.
