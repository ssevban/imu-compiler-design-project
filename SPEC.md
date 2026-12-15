# Imu Language Specification

Imu is a small, strictly typed, purely functional language with C-like syntax: `int`, `bool` and
function types, immutable variables, no loops. Source files use `.imu`; the compiler is `fplc`.
Only the notation is C-like: `T x = e1; rest` corresponds to `let x = e1 in rest`, `c ? a : b` to
`if c then a else b`, `(int x) => e` to `fun (x: int) -> e`, and `int(int)` to `int -> int`.

## 1. Tokens

- Whitespace (space, tab, CR, LF) is ignored; `//` starts a comment to the end of the line.
- Keywords: `int bool true false if else return`. Identifiers: `[A-Za-z_][A-Za-z0-9_]*`, not a keyword.
- Integers: decimal, no leading zero (except `0` itself), at most `2147483647`.
- Operators and punctuation: `+ - * / % < <= > >= == != && || ! ? : = => ( ) { } , ;`
- Lexical errors: leading zeros (`007`), digits followed by letters (`9lives`), literals above
  `2147483647`, a single `&` or `|`, non-ASCII or any other character, markdown fences.
  A source file is plain program text: never wrap it in markdown code fences (```` ``` ````).

## 2. Grammar (EBNF)

```ebnf
program = { item } ;                                  (* must define int main() *)
item    = type IDENT "(" [ params ] ")" block          (* function *)
        | type IDENT "=" expr ";" ;                    (* global constant *)
type    = ( "int" | "bool" ) { "(" [ type { "," type } ] ")" } ;
params  = type IDENT { "," type IDENT } ;     block = "{" { stmt } "}" ;
stmt    = type IDENT "=" expr ";"                      (* declaration *)
        | "return" expr ";" | if_stmt | block | expr ";" ;
if_stmt = "if" "(" expr ")" block [ "else" ( block | if_stmt ) ] ;
expr    = "(" [ params ] ")" "=>" ( expr | block ) | cond ;   (* lambda or cond *)
cond    = or [ "?" expr ":" cond ] ;
or      = and { "||" and } ;          and  = eq { "&&" eq } ;
eq      = rel [ ( "==" | "!=" ) rel ] ;
rel     = add [ ( "<" | "<=" | ">" | ">=" ) add ] ;
add     = mul { ( "+" | "-" ) mul } ;  mul  = unary { ( "*" | "/" | "%" ) unary } ;
unary   = ( "-" | "!" ) unary | call ;
call    = atom { "(" [ expr { "," expr } ] ")" } ;
atom    = INT | "true" | "false" | IDENT | "(" expr ")" ;
```

## 3. Precedence (lowest to highest)

lambda `=>` (body extends as far right as possible) < `?:` (right-associative) < `||` < `&&` <
`== !=` < `< <= > >=` < `+ -` < `* / %` < unary `- !` < call `f(...)`.
Binary operators are left-associative, except comparisons, which do not chain: `a < b < c` and
`a == b == c` are errors (write `a < b && b < c`).

## 4. Types

`int` (32-bit signed, wraps on overflow), `bool`, and function types `R(T1, ..., Tn)`, return type
first: `int(int, bool)` takes an int and a bool and returns an int. Return types are `int` or
`bool`: functions take functions as arguments but never return them.

Typing rules:

- `c ? a : b`: `c : bool`, `a` and `b` have the same type `T`, result `T`. `if (c) ...`: `c : bool`.
- `T x = e;`: `e : T`, then `x : T` for the rest of the block. `return e;`: `e` has the function's
  declared return type.
- `(T1 x1, ..., Tn xn) => e` has type `R(T1, ..., Tn)`, where `R` is the type of `e` (or of every
  `return` in a block body).
- `f(a1, ..., an)`: `f : R(T1, ..., Tn)`, each `ai : Ti`, exactly n arguments, result `R`.
- `+ - * / %` and unary `-`: `int` operands, result `int`. `< <= > >=`: `int` operands, result
  `bool`. `== !=`: both `int` or both `bool`, result `bool`. `&& || !`: `bool` operands, result `bool`.

Scoping and definitions:

- Top-level names are visible everywhere (no prototypes, any order, mutual recursion), are defined
  once, and cannot be `print_int` or `print_bool`.
- Variables are immutable: there is no assignment. A block opens a scope; a name is declared at
  most once per block (parameters belong to the function's outermost block); inner blocks may
  shadow it. In `T x = e;` the initializer `e` still sees the outer `x`.
- A lambda may use only its own parameters and locals, top-level names and built-ins; using a
  variable of the enclosing function (capture) is an error.
- Every path of a function or block-bodied lambda ends in `return`; code after a statement that
  always returns is an error.
- `int main()` is required and takes no parameters. Built-ins `print_int : int(int)` and
  `print_bool : int(bool)` print the value and a newline, return `0`, and can be passed as values.

## 5. Semantics

- Strict, left-to-right, call-by-value. `&&`, `||` and `?:` evaluate only what they need.
  No partial application: every call supplies all arguments.
- `/` truncates toward zero; `%` has the sign of the dividend. Division or remainder by zero prints
  `runtime error: division by zero` to stderr and exits with code 1. `-2147483648 / -1` wraps to
  `-2147483648`; `-2147483648 % -1` is `0`.
- Global constants are evaluated once, before `main`, in dependency order; a constant that depends
  on itself, directly or through function calls, is an error. The program exits 0 after `main`.
- An `if` without `else`, or a branch without `return`, runs for its effects and continues.
- Any compile error: `file:line:col: error: message` on stderr (`--diagnostics=json` for JSON),
  exit code 1, no output file. Syntax errors are recovered at `;` (the role of `in`), `}`, `)`, a
  type keyword starting the next top-level definition (the role of `let`) and end of input, so
  independent errors are reported in one run. Expressions nest at most 1000 levels deep.

## 6. Examples

Five complete programs (separate files), one feature each:

```c
// 1. recursion: prints 120
int fact(int n) {
    if (n <= 1) { return 1; }
    return n * fact(n - 1);
}
int main() {
    print_int(fact(5));
    return 0;
}

// 2. a function as an argument and a lambda: prints 42, then 81
int twice(int(int) f, int x) { return f(f(x)); }
int inc(int x) { return x + 1; }
int main() {
    print_int(twice(inc, 40));
    print_int(twice((int y) => y * y, 3));
    return 0;
}

// 3. mutual recursion without prototypes: prints true
bool is_even(int n) { return n == 0 ? true : is_odd(n - 1); }
bool is_odd(int n) { return n == 0 ? false : is_even(n - 1); }
int main() {
    print_bool(is_even(10));
    return 0;
}

// 4. global constant, % and shadowing in an inner block: prints 6, then 16
int base = 48;
int gcd(int a, int b) { return b == 0 ? a : gcd(b, a % b); }
int main() {
    int x = gcd(base, 18);
    print_int(x);
    {
        int x = x + 10;
        print_int(x);
    }
    return 0;
}

// 5. block-bodied lambda with an early return: prints 100, then 7
int main() {
    int(int) clamp = (int v) => {
        if (v > 100) { return 100; }
        return v;
    };
    print_int(clamp(250));
    print_int(clamp(7));
    return 0;
}
```
