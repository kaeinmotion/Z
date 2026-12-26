#!/usr/bin/env python3
"""Check native postcondition proofs against an exhaustive finite-domain oracle."""
import json
from pathlib import Path
import random
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
OPS = {
    "+": lambda x, n: x + n,
    "-": lambda x, n: x - n,
    "*": lambda x, n: x * n,
    "//": lambda x, n: x // n,
    "%": lambda x, n: x % n,
}
COMPARISONS = {
    "<": lambda x, n: x < n,
    "<=": lambda x, n: x <= n,
    ">": lambda x, n: x > n,
    ">=": lambda x, n: x >= n,
    "==": lambda x, n: x == n,
    "!=": lambda x, n: x != n,
}


def cases():
    rng = random.Random(48291)
    # Require useful baseline proofs as well as checking arbitrary obligations.
    yield "+", 1, ">=", 0, True
    yield "*", 2, ">=", 0, True
    yield "//", 2, ">=", 0, True
    yield "%", 3, "<", 3, True
    yield "-", 1, ">=", 0, False
    for _ in range(96):
        yield (rng.choice(tuple(OPS)), rng.randint(1, 5),
               rng.choice(tuple(COMPARISONS)), rng.randint(-2, 12), False)


def main():
    accepted = rejected = conservative = 0
    executable_cases = []
    with tempfile.TemporaryDirectory(prefix="z-contract-oracle-") as directory:
        source = Path(directory) / "case.z"
        # Individual upper bounds are unknown. Nonnegative operands make
        # subtraction safe, and their ordering bounds the difference.
        for relation, postcondition, expected in (
                ("a >= b", "result >= 0", True),
                ("a <= b", "result <= 0", True),
                ("a >= b", "result > 0", False),
                ("a <= b", "result < 0", False)):
            program = ("def difference(a: i64, b: i64) -> i64:\n"
                       f"    requires a >= 0 and b >= 0 and {relation}\n"
                       f"    ensures {postcondition}\n    return a - b\n\n"
                       "def main() -> i64:\n    return 0\n")
            source.write_text(program)
            result = subprocess.run(["sh", "tools/z_native.sh", source, "--verify-only", "--json"],
                                    cwd=ROOT, capture_output=True, text=True, timeout=30)
            if (result.returncode == 0) != expected:
                raise AssertionError(f"Incorrect relational proof: {program}\n{result.stdout}")
        for requirement, expected in (("a >= 0 and b >= 0", True),
                                      ("a < 0 and b < 0", True),
                                      ("a >= 0 and b < 0", False),
                                      ("a < 0 and b >= 0", False)):
            program = ("def difference(a: i64, b: i64) -> i64:\n"
                       f"    requires {requirement}\n    return a - b\n\n"
                       "def main() -> i64:\n    return 0\n")
            source.write_text(program)
            result = subprocess.run(["sh", "tools/z_native.sh", source, "--verify-only", "--json"],
                                    cwd=ROOT, capture_output=True, text=True, timeout=30)
            if (result.returncode == 0) != expected:
                raise AssertionError(f"Incorrect subtraction safety: {program}\n{result.stdout}")
        # Exercise both sides of the DBM comparison limit, including false
        # postconditions. The infinity sentinel is deliberately excluded.
        for bound in (-999999998, -100000001, 100000001, 999999998):
            for delta in (-1, 0, 1):
                value = bound + delta
                program = (f"def f() -> i64:\n    ensures result <= {bound}\n"
                           f"    return {value}\n\ndef main() -> i64:\n    return 0\n")
                source.write_text(program)
                result = subprocess.run(["sh", "tools/z_native.sh", source, "--verify-only", "--json"],
                                        cwd=ROOT, capture_output=True, text=True, timeout=30)
                if (result.returncode == 0) != (value <= bound):
                    raise AssertionError(f"Incorrect boundary proof: {program}\n{result.stdout}")
        for op, operand, comparison, bound, required in cases():
            valid = all(COMPARISONS[comparison](OPS[op](x, operand), bound)
                        for x in range(9))
            program = ("def f(x: i64) -> i64:\n"
                       "    requires x >= 0 and x <= 8\n"
                       f"    ensures result {comparison} {bound}\n"
                       f"    return x {op} {operand}\n\n"
                       "def main() -> i64:\n    return 0\n")
            source.write_text(program)
            result = subprocess.run(["sh", "tools/z_native.sh", source, "--verify-only", "--json"],
                                    cwd=ROOT, capture_output=True, text=True, timeout=30)
            report = json.loads(result.stdout)
            proven = report["status"] == "proven"
            if (result.returncode == 0) != proven:
                raise AssertionError(f"Inconsistent compiler status: {report}")
            if proven and not valid:
                witness = next(x for x in range(9)
                               if not COMPARISONS[comparison](OPS[op](x, operand), bound))
                raise AssertionError(f"Unsound proof at x={witness}:\n{program}")
            if required and not proven:
                raise AssertionError(f"Required proof rejected: {report}\n{program}")
            if required:
                executable_cases.append((op, operand))
            accepted += proven
            rejected += not proven
            conservative += valid and not proven
        # Exercise lowering as well as the proof checker for the required cases.
        functions = []
        calls = []
        expected = []
        for index, (op, operand) in enumerate(executable_cases):
            functions.append(f"def f_{index}(x: i64) -> i64:\n"
                             "    requires x >= 0 and x <= 8\n"
                             f"    return x {op} {operand}\n\n")
            for x in range(9):
                calls.append(f"    print(f_{index}({x}))\n")
                expected.append(str(OPS[op](x, operand)))
        source.write_text("".join(functions) + "def main() -> i64:\n" +
                          "".join(calls) + "    return 0\n")
        binary = Path(directory) / "program"
        subprocess.run(["sh", "tools/z_native.sh", source, "-o", binary, "--json"],
                       cwd=ROOT, check=True, capture_output=True, timeout=60)
        actual = subprocess.check_output([binary], text=True, timeout=30).splitlines()
        if actual != expected:
            raise AssertionError("Compiled contract cases disagree with the reference")
    print(f"Contract oracle checked {accepted + rejected} cases, "
          f"{accepted} proven, {rejected} rejected ({conservative} conservative)")


if __name__ == "__main__":
    main()
