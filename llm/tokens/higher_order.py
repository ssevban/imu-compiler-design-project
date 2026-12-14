from typing import Callable

def double(x: int) -> int:
    return x * 2

def square(x: int) -> int:
    return x * x

def pick(big: bool, x: int) -> int:
    return (square if big else double)(x)

def compose_apply(f: Callable[[int], int], g: Callable[[int], int], x: int) -> int:
    return f(g(x))

twice_value = double

print(pick(True, 5))
print(pick(False, 5))
print(compose_apply(square, double, 3))
h = lambda n: n - 1
print(compose_apply(h, twice_value, 10))
print(twice_value(21))
