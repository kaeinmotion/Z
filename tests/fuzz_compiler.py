#!/usr/bin/env python3
"""Deterministic mutation smoke test for a sanitized compiler executable."""
import concurrent.futures
import os
from pathlib import Path
import random
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
COMPILER = Path(sys.argv[1]).resolve()
SEEDS = [
    (ROOT / "tests" / name).read_bytes()
    for name in (
        "valid_binary_search.z", "valid_structs.z",
        "valid_recursive_termination.z", "valid_dot_product.z",
    )
]


def main():
    rng = random.Random(20261221)
    alphabet = b'abcdef0123456789()[]:+-*/%<>=!@#\n\t "'
    cases = []
    for _ in range(800):
        source = bytearray(rng.choice(SEEDS))
        for _ in range(rng.randint(1, 8)):
            pos = rng.randrange(len(source) + 1)
            if rng.randrange(2) and pos < len(source):
                del source[pos:pos + rng.randint(1, 8)]
            else:
                source[pos:pos] = bytes([rng.choice(alphabet)])
        cases.append(bytes(source))
    cases.extend([
        b"def main() -> i64:\n    return " + b"-" * 500 + b"1\n",
        b"def main() -> i64:\n    return " + b"1+" * 250 + b"1\n",
        b"def main() -> i64:\n    return " + b"(" * 10000 + b"1" + b")" * 10000 + b"\n",
        (b"def main() -> i64:\n" +
         b"".join(b"    " * (i + 1) + b"if True:\n" for i in range(30)) +
         b"    " * 31 + b"pass\n    return 0\n"),
    ])

    env = dict(os.environ, UBSAN_OPTIONS="halt_on_error=1:print_stacktrace=1",
               ASAN_OPTIONS="detect_leaks=0:abort_on_error=1")

    def check(case):
        index, source = case
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "input.z"
            path.write_bytes(source)
            try:
                result = subprocess.run(
                    [str(COMPILER), str(path), "--verify-only", "--json"],
                    capture_output=True, timeout=10, env=env, cwd=ROOT,
                )
            except subprocess.TimeoutExpired:
                return f"mutation {index} timed out"
            if result.returncode not in (0, 1) or b"runtime error:" in result.stderr or b"AddressSanitizer" in result.stderr:
                return f"mutation {index} failed ({result.returncode}): {result.stderr[:2000]!r}"
        return None

    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        for error in pool.map(check, enumerate(cases)):
            if error:
                print(error, file=sys.stderr)
                return 1
    print(f"Passed {len(cases)} sanitized compiler mutations.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
