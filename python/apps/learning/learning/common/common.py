"""Learning common classes.

Various common classes.
"""

from math import isqrt


class MyError(Exception):
    """My Error."""

    def __init__(self, *args):
        """Init constructor."""
        super().__init__(*args)

    def get_my_description(self) -> str:
        """Get my description."""
        # return self.__str__()
        # return self
        return str(self)


def fibonacci(i: int = 0):
    if i < 2:
        return i
    else:
        return fibonacci(i - 1) + fibonacci(i - 2)


fib_cache: dict[int, int] = {}


def fast_fib(i: int = 0):
    if i in fib_cache:
        # or
        # if fib_cache.get(i) is not None:
        return fib_cache[i]
    if i < 2:
        fib_cache[i] = i
    else:
        fib_cache[i] = fast_fib(i - 1) + fast_fib(i - 2)
    return fib_cache[i]


def fib_seq(n):
    a, b = 0, 1
    for _ in range(n):
        yield b
        a, b = b, a + b


def generate_all_fibonacci(n):
    for i in range(0, n + 1):
        yield fast_fib(i)


def get_single_argument(arguments):
    if len(arguments) < 1 or len(arguments) > 2:
        raise MyError("Function must contain a single argument as input")
    return arguments[0]


def get_single_number(arguments):
    try:
        number = int(get_single_argument(arguments))
    except Exception as e:
        raise MyError("Function parameter must be an int") from e
    return number


class Counter:
    """My Counter."""

    def __init__(self, limit):
        """My Counter costructor."""
        self.limit = limit
        self.current = 0

    def __iter__(self):
        """My Counter costructor."""
        return self

    def __next__(self):
        """My Counter costructor."""
        if self.current < self.limit:
            val = self.current
            self.current += 1
            return val
        raise StopIteration


def is_prime(n: int) -> bool:
    """Check primality by trial division by odd numbers up to sqrt(n). Simple, O(sqrt(n))."""
    if n < 2:
        return False
    if n == 2:
        return True
    if n % 2 == 0:
        return False

    for divisor in range(3, isqrt(n) + 1, 2):
        if n % divisor == 0:
            return False
    return True


def is_prime_6k(n: int) -> bool:
    """Check primality by trial division, only by numbers 6k-1 and 6k+1.

    Every prime above 3 has the form 6k-1 or 6k+1, so multiples of 2 and 3 are skipped.
    About 1.5x faster than is_prime, still O(sqrt(n)).
    """
    if n < 4:
        return n > 1
    if n % 2 == 0 or n % 3 == 0:
        return False
    for divisor in range(5, isqrt(n) + 1, 6):
        if n % divisor == 0 or n % (divisor + 2) == 0:
            return False
    return True


# The first 12 primes as Miller-Rabin witnesses give an exact answer for every n < 3.3 * 10**24
_MILLER_RABIN_WITNESSES = (2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37)


def is_prime_miller_rabin(n: int) -> bool:
    """Check primality by Miller-Rabin test, polylogarithmic in n instead of O(sqrt(n)).

    Deterministic and exact for n < 3.3 * 10**24. Above that limit a composite number
    can in theory pass all the witnesses, so the answer is only probabilistic.
    """
    if n < 2:
        return False
    for p in _MILLER_RABIN_WITNESSES:
        if n % p == 0:
            return n == p
    # n is odd, n - 1 = d * 2**s with d odd
    d, s = n - 1, 0
    while d % 2 == 0:
        d //= 2
        s += 1
    for a in _MILLER_RABIN_WITNESSES:
        x = pow(a, d, n)
        if x in (1, n - 1):
            continue
        for _ in range(s - 1):
            x = x * x % n
            if x == n - 1:
                break
        else:
            return False
    return True
