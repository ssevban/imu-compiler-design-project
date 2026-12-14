# Imu Language Specification

A small, strictly typed, purely functional language with C-like syntax: `int`, `bool` and
function types, immutable variables, no loops. Source files use `.imu`; the compiler is `fplc`.

## 1. Tokens

| Class | Definition |
|---|---|
| Whitespace | space, tab, CR, LF (ignored) |
| Comment | `//` to end of line |
| Keywords | `int bool true false if else return` |
| Identifier | `[A-Za-z_][A-Za-z0-9_]*`, not a keyword |
| Integer | decimal, `0` or no leading zero, at most `2147483647` |
| Operators | `+ - * / % < <= > >= == != && \|\| ! ? : = => ( ) { } , ;` |

Lexical errors: leading zeros (`007`), digits followed by letters (`9lives`), literals above
`2147483647`, single `&` or `\|`, markdown fences (```` ``` ````), non-ASCII or any other character.
A source file is plain program text: never wrap it in markdown code fences (```` ``` ````).

## 2. Grammar (EBNF)

```ebnf
program  = { item } ;                               (* must define int main() *)
item     = type IDENT "(" [ params ] ")" block       (* function *)
         | type IDENT "=" expr ";" ;                 (* global constant *)
type     = ( "int" | "bool" ) { "(" [ type { "," type } ] ")" } ;
params   = type IDENT { "," type IDENT } ;
block    = "{" { stmt } "}" ;
stmt     = type IDENT "=" expr ";"                   (* declaration *)
         | "return" expr ";"
         | "if" "(" expr ")" block [ "else" ( block | if_stmt ) ]
         | block
         | expr ";" ;
expr     = "(" [ params ] ")" "=>" ( expr | block )   (* lambda *)
         | cond ;
cond     = or [ "?" expr ":" cond ] ;
or       = and { "||" and } ;
and      = eq { "&&" eq } ;
eq       = rel [ ( "==" | "!=" ) rel ] ;
rel      = add [ ( "<" | "<=" | ">" | ">=" ) add ] ;
add      = mul { ( "+" | "-" ) mul } ;
mul      = unary { ( "*" | "/" | "%" ) unary } ;
unary    = ( "-" | "!" ) unary | call ;
call     = atom { "(" [ expr { "," expr } ] ")" } ;
atom     = INT | "true" | "false" | IDENT | "(" expr ")" ;
```

## 3. Precedence (lowest to highest)

| Level | Operators | Associativity |
|---|---|---|
| 1 | lambda `=>` | body extends as far right as possible |
| 2 | `?:` | right |
| 3 | `\|\|` | left |
| 4 | `&&` | left |
| 5 | `== !=` | none (`a == b == c` is an error) |
| 6 | `< <= > >=` | none (`a < b < c` is an error) |
| 7 | `+ -` | left |
| 8 | `* / %` | left |
| 9 | unary `- !` | prefix |
| 10 | call `f(...)` | left |

## 4. Types

`int` (32-bit signed, wraps on overflow), `bool`, and function types `R(T1, ..., Tn)`: return type
first, then parameter types. `int(int, bool)` takes an int and a bool and returns an int.
Return types are `int` or `bool`: functions take functions but never return them.

| Construct | Rule |
|---|---|
| `c ? a : b : T` | `c : bool`, `a : T`, `b : T` |
| `if (c) ...` | `c : bool` |
| `T x = e;` | `e : T`; `x : T` for the rest of the block |
| `(T1 x1, ..., Tn xn) => e` | `R(T1, ..., Tn)` where `R` is the type of `e` (or of every `return` in a block body) |
| `f(a1, ..., an) : R` | `f : R(T1, ..., Tn)`, `ai : Ti`, exactly n arguments |
| `+ - * / %`, unary `-` | `int` operands, result `int` |
| `< <= > >=` | `int` operands, result `bool` |
| `== !=` | both `int` or both `bool`, result `bool` |
| `&& \|\|`, `!` | `bool` operands, result `bool` |
| `return e;` | `e` has the function's declared return type |

Scoping and definitions:
- All top-level names are visible everywhere: no prototypes, any order, (mutual) recursion allowed.
  A top-level name is defined once and cannot be `print_int` or `print_bool`.
- Variables are immutable: there is no assignment. A block opens a scope; a name may be declared
  once per block (parameters belong to the function's outermost block) and inner blocks may shadow
  it. In `T x = e;` the initializer `e` still sees the outer `x`.
- A lambda may use only its own parameters and locals, top-level names and built-ins. Using a
  variable of the enclosing function (capture) is an error.
- Every path of a function or block-bodied lambda must end in `return`. Statements after a
  statement that always returns are an error.
- `int main()` is required, takes no parameters and returns `int`.
- Built-ins `print_int : int(int)` and `print_bool : int(bool)` print the value and a newline and
  return `0`. They can be passed as function values.

## 5. Semantics

- Strict, left-to-right, call-by-value. `&&`, `||` and `?:` evaluate only what they need.
- No partial application: every call supplies all arguments.
- `/` truncates toward zero; `%` has the sign of the dividend. Division or remainder by zero prints
  `runtime error: division by zero` to stderr and exits with code 1. `-2147483648 / -1` wraps to
  `-2147483648`; `-2147483648 % -1` is `0`.
- Global constants are evaluated once, before `main`, in dependency order; a constant that depends
  on itself, directly or through function calls, is an error. Then `main` runs; the program exits 0
  (main's return value is ignored).
- `if` without `else`, or a branch without `return`, runs for its effects and continues after it.
- Any compile error: `file:line:col: error: message` on stderr, exit code 1, no output file.
  Syntax errors are recovered at `;` (the role of `in`), `}` (end of a block), `)`, a type keyword
  starting the next top-level definition (the role of `let`) and end of input, so independent errors
  are reported in one run. Expressions may nest at most 1000 levels deep.

## 6. Examples

```c
// 1. recursion: prints 120
int fact(int n) {
    if (n <= 1) { return 1; }
    return n * fact(n - 1);
}
int main() { print_int(fact(5)); return 0; }
```

```c
// 2. function values and a lambda: prints 42 then 81
int twice(int(int) f, int x) { return f(f(x)); }
int inc(int x) { return x + 1; }
int main() {
    print_int(twice(inc, 40));
    print_int(twice((int y) => y * y, 3));
    return 0;
}
```

```c
// 3. mutual recursion, no prototypes: prints true
bool is_even(int n) { return n == 0 ? true : is_odd(n - 1); }
bool is_odd(int n) { return n == 0 ? false : is_even(n - 1); }
int main() { print_bool(is_even(10)); return 0; }
```

```c
// 4. global constant, %, shadowing in an inner block: prints 6, 16, true
int base = 48;
int gcd(int a, int b) { return b == 0 ? a : gcd(b, a % b); }
int main() {
    int x = gcd(base, 18);
    print_int(x);
    { int x = x + 10; print_int(x); }
    print_bool(x != 0 && 100 / x > 5);
    return 0;
}
```

```c
// 5. block-bodied lambda with early return, if without else: prints 100 then 7
int apply(int(int) f, int x) { return f(x); }
int main() {
    int(int) clamp = (int v) => {
        if (v > 100) { return 100; }
        return v;
    };
    print_int(apply(clamp, 250));
    if (apply(clamp, 7) < 10) { print_int(7); }
    return 0;
}
```
