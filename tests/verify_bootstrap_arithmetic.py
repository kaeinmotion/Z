"""Check Z verification against concrete signed-64-bit counterexamples."""

import json
import random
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


def make_tree(randomizer: random.Random, depth: int):
    if depth == 0:
        return randomizer.choice(("x", "0", "1", "2", "10", "1000000000"))
    return (
        randomizer.choice(("+", "-", "*", "//", "%")),
        make_tree(randomizer, depth - 1),
        make_tree(randomizer, depth - 1),
    )


def tree_text(tree) -> str:
    if isinstance(tree, str):
        return tree
    op, left, right = tree
    return f"({tree_text(left)} {op} {tree_text(right)})"


def tree_value(tree, x: int) -> int:
    if isinstance(tree, str):
        return x if tree == "x" else int(tree)
    op, left, right = tree
    a, b = tree_value(left, x), tree_value(right, x)
    if op == "+":
        result = a + b
    elif op == "-":
        result = a - b
    elif op == "*":
        result = a * b
    else:
        q = quotient(a, b)
        result = q if op == "//" else a - q * b
    if result < MIN or result > MAX:
        raise ArithmeticError
    return result


def verify_rejected(source: Path, condition: str, expression: str) -> None:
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
    if result.returncode != 1 or json.loads(result.stdout)["status"] != "rejected":
        raise SystemExit(
            f"Expected rejection for {condition}: {expression}; "
            f"exit {result.returncode}: {result.stdout!r} {result.stderr!r}"
        )


def verify_remainders(source: Path) -> int:
    checked = 0
    for value in range(-9, 10):
        remainder = value - quotient(value, 3) * 3
        for operator in ("<", ">=", "=="):
            for bound in (-2, 0, 2):
                source.write_text(
                    f"def main() -> i64:\n    x: i64 = {value}\n"
                    f"    r: i64 = x % 3\n    assert r {operator} {bound}\n"
                    "    return 0\n"
                )
                result = subprocess.run(
                    ["./zbootstrap", str(source), "--verify-only", "--json"],
                    capture_output=True,
                    check=False,
                )
                truth = {"<": remainder < bound, ">=": remainder >= bound,
                         "==": remainder == bound}[operator]
                if result.returncode == 0 and not truth:
                    raise SystemExit(f"Unsound remainder assertion: {value} % 3 {operator} {bound}")
                checked += 1
    return checked


def main() -> None:
    checked = 0
    with tempfile.TemporaryDirectory(prefix="z-arithmetic-") as directory:
        source = Path(directory) / "probe.z"
        for condition_text, condition in CONDITIONS:
            for expression_text, expression in EXPRESSIONS:
                if not unsafe(condition, expression):
                    continue
                verify_rejected(source, condition_text, expression_text)
                checked += 1
        randomizer = random.Random(721)
        for _ in range(500):
            condition_text, condition = randomizer.choice(CONDITIONS)
            tree = make_tree(randomizer, 2)
            if unsafe(condition, lambda x: tree_value(tree, x)):
                verify_rejected(source, condition_text, tree_text(tree))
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
        remainders = verify_remainders(source)
        source.write_text(
            "def main() -> i64:\n    a: f64 = 7.5\n    b: f64 = 2.0\n"
            "    print(a / b)\n    return 0\n"
        )
        result = subprocess.run(
            ["./zbootstrap", str(source), "--verify-only", "--json"],
            capture_output=True, check=False,
        )
        if result.returncode or json.loads(result.stdout)["status"] != "proven":
            raise SystemExit("Expected floating-point division to verify")
        source.write_text(
            "def main() -> i64:\n    a: f64 = 7.5\n    b: f64 = 2.0\n"
            "    print(a // b)\n    return 0\n"
        )
        result = subprocess.run(
            ["./zbootstrap", str(source), "--verify-only", "--json"],
            capture_output=True, check=False,
        )
        if result.returncode == 0 or json.loads(result.stdout)["status"] != "rejected":
            raise SystemExit("Expected floating-point integer division to be rejected")
    print(f"Z verifier rejected all {checked} arithmetic counterexamples")
    print(f"Z verifier checked {remainders} signed remainder assertions")


if __name__ == "__main__":
    main()
