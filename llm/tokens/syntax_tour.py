# every construct of the language, for --emit-ast
from typing import Callable

limit = 100

def double(x: int) -> int:
    return x * 2

def apply(f: Callable[[int], int], x: int) -> int:
    return f(x)

def fact(n: int) -> int:
    return 1 if n <= 1 else n * fact(n - 1)

def is_even(n: int) -> bool:
    return True if n == 0 else is_odd(n - 1)

def is_odd(n: int) -> bool:
    return False if n == 0 else is_even(n - 1)

x = 5
y = apply(double, x)
add = lambda a, b: a + b
def inc(n: int) -> int:
    return n + 1
ok = is_even(y) and (y != 0 or not True)
if ok:
    print(inc(y % 3))
elif x > limit:
    print(0)
else:
    print(1)
print(add(1 + 2 * 3 - -4, y) if ok else fact(3))
