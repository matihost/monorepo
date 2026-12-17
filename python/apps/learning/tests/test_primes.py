"""Tests of prime number checks."""

import pytest

from learning.common.common import is_prime, is_prime_6k, is_prime_miller_rabin

IMPLEMENTATIONS = [is_prime, is_prime_6k, is_prime_miller_rabin]

KNOWN_PRIMES = [2, 3, 5, 7, 11, 13, 97, 7919, 104729, 2**31 - 1, 10**12 + 39]
KNOWN_COMPOSITES = [-7, -1, 0, 1, 4, 9, 15, 25, 49, 91, 561, 1105, 7917, 2**31 + 1, 10**12 + 1]
# Carmichael numbers and strong pseudoprimes to the first bases fool naive Fermat / small-base tests
PSEUDOPRIMES = [561, 41041, 825265, 3215031751]

# Too big for trial division (it would take minutes or hours), only Miller-Rabin is fast enough
HUGE_PRIMES = [2**61 - 1, 2**89 - 1, 2**127 - 1]
HUGE_COMPOSITES = [2**61 + 1, 3825123056546413051, (2**31 - 1) * (2**61 - 1)]


def _naive(n: int) -> bool:
    return n > 1 and all(n % d for d in range(2, int(n**0.5) + 1))


@pytest.mark.parametrize("func", IMPLEMENTATIONS)
@pytest.mark.parametrize("n", KNOWN_PRIMES)
def test_known_primes(func, n):
    assert func(n) is True


@pytest.mark.parametrize("func", IMPLEMENTATIONS)
@pytest.mark.parametrize("n", KNOWN_COMPOSITES + PSEUDOPRIMES)
def test_known_composites(func, n):
    assert func(n) is False


@pytest.mark.parametrize("func", IMPLEMENTATIONS)
def test_matches_naive_implementation_for_small_numbers(func):
    assert [n for n in range(-10, 5000) if func(n) != _naive(n)] == []


@pytest.mark.parametrize("n", HUGE_PRIMES)
def test_miller_rabin_huge_primes(n):
    assert is_prime_miller_rabin(n) is True


@pytest.mark.parametrize("n", HUGE_COMPOSITES)
def test_miller_rabin_huge_composites(n):
    assert is_prime_miller_rabin(n) is False
