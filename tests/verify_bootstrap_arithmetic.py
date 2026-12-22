"""Check Z verification against concrete signed-64-bit counterexamples."""

import json
import subprocess
import tempfile
from pathlib import Path

MIN = -(1 << 63)
MAX = (1 << 63) - 1
VALUES = (MIN, MIN + 1, -100, -10, -2, -1, 0, 1, 2, 9, 10, 100, MAX - 1, MAX)


def quotient(a: int, b: int) -> int:
    if b == 0 or (a == MIN and b == -1):
        raise ArithmeticError
    return (abs(a) // abs(b)) * (-1 if (a < 0) != (b < 0) else 1)


CONDITIONS = (
    ("x < 9223372036854775807", lambda x: x < MAX),
    ("x > -9223372036854775807", lambda x: x > -MAX),
    ("x != 0", lambda x: x != 0),
    ("x > 0", lambda x: x > 0),
    ("x < 0", lambda x: x < 0),
    ("x == 0", lambda x: x == 0),
    ("x < 10", lambda x: x < 10),
    ("x >= -10 and x <= 10", lambda x: -10 <= x <= 10),
)
EXPRESSIONS = (
    ("x + 1", lambda x: x + 1),
    ("x - 1", lambda x: x - 1),
    ("-x", lambda x: -x),
    ("x * 2", lambda x: x * 2),
    ("x * x", lambda x: x * x),
    ("1 // x", lambda x: quotient(1, x)),
    ("1 % x", lambda x: 1 - quotient(1, x) * x),
    ("x // -1", lambda x: quotient(x, -1)),
    ("x % -1", lambda x: x - quotient(x, -1) * -1),
)


def unsafe(condition, expression) -> bool:
    for value in VALUES:
        if condition(value):
            try:
                result = expression(value)
            except ArithmeticError:
                return True
            if result < MIN or result > MAX:
                return True
    return False


def main() -> None:
    checked = 0
    with tempfile.TemporaryDirectory(prefix="z-arithmetic-") as directory:
        source = Path(directory) / "probe.z"
        for condition_text, condition in CONDITIONS:
            for expression_text, expression in EXPRESSIONS:
                if not unsafe(condition, expression):
                    continue
                source.write_text(
                    f"def f(x: i64) -> i64:\n    if {condition_text}:\n"
                    f"        return {expression_text}\n    return 0\n\n"
                    "def main() -> i64:\n    return 0\n"
                )
                result = subprocess.run(
                    ["./zbootstrap", str(source), "--verify-only", "--json"],
                    capture_output=True,
                    check=False,
                )
                if result.returncode != 1 or json.loads(result.stdout)["status"] != "rejected":
                    raise SystemExit(
                        f"Expected rejection for {condition_text}: {expression_text}; "
                        f"exit {result.returncode}: {result.stdout!r} {result.stderr!r}"
                    )
                checked += 1
        for condition, expression in (
            ("x > 0", "x - 1"),
            ("x < 10", "x + 1"),
        ):
            source.write_text(
                f"def f(x: i64) -> i64:\n    if {condition}:\n"
                f"        return {expression}\n    return 0\n\n"
                "def main() -> i64:\n    return 0\n"
            )
            result = subprocess.run(
                ["./zbootstrap", str(source), "--verify-only", "--json"],
                capture_output=True,
                check=False,
            )
            if result.returncode or json.loads(result.stdout)["status"] != "proven":
                raise SystemExit(f"Expected proof for {condition}: {expression}")
    print(f"Z verifier rejected all {checked} arithmetic counterexamples")


if __name__ == "__main__":
    main()
