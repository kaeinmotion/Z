#!/usr/bin/env python3
"""Compare generated native floating-point expressions with Python arithmetic."""
import math
from pathlib import Path
import random
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    rng = random.Random(87)
    expressions = []
    for _ in range(80):
        operands = [rng.choice(("a", "b", "c", "-a", "-b", "-c")) for _ in range(3)]
        operators = [rng.choice("+-*/") for _ in range(2)]
        expressions.append(
            f"{operands[0]} {operators[0]} {operands[1]} {operators[1]} {operands[2]}"
        )
    for _ in range(80):
        operands = [rng.choice(("a", "b", "c", "-a", "-b", "-c")) for _ in range(4)]
        operators = [rng.choice("+-*") for _ in range(3)]
        expressions.append(
            f"({operands[0]} {operators[0]} {operands[1]}) "
            f"{operators[1]} ({operands[2]} {operators[2]} {operands[3]})"
        )
    calls = []
    for _ in range(60):
        left = rng.choice(("mix(a, 2)", "mix(-b, -3)", "scale()", "mix(c, 12)", "mix(scale() + a, 2 * 3)", "mix(to_f64(3 + 2), 4 - 1)"))
        right = rng.choice(("mix(b, 1)", "scale()", "a", "-c"))
        calls.append(f"{left} {rng.choice('+-*')} {right}")
    expressions.extend(calls)
    source = [
        "@pure", "def scale() -> f64:", "    return 2.5", "",
        "@pure", "def mix(x: f64, n: i64) -> f64:",
        "    converted: f64 = to_f64(n)", "    return x + converted", "",
        "def call_cases(a: f64, b: f64, c: f64) -> void:",
    ]
    source.extend(f"    print({expression})" for expression in calls)
    source.extend(["", "def main() -> i64:", "    a: f64 = 2.0", "    b: f64 = 3.0", "    c: f64 = 4.0"])
    source.extend(f"    print({expression})" for expression in expressions[:-len(calls)])
    source.extend(["    call_cases(a, b, c)", "    return 0"])
    with tempfile.TemporaryDirectory(prefix="z-float-reference-") as directory:
        work = Path(directory)
        program = work / "program.z"
        binary = work / "program"
        program.write_text("\n".join(source) + "\n")
        subprocess.run(["sh", "tools/z_native.sh", program, "-o", binary, "--json"],
                       cwd=ROOT, check=True, capture_output=True, text=True)
        output = subprocess.check_output([binary], text=True).splitlines()
    if len(output) != len(expressions):
        raise AssertionError("Unexpected number of results")
    for expression, actual in zip(expressions, output):
        # Expressions consist exclusively of the generated names and operators above.
        expected = eval(expression, {"__builtins__": {}}, {"a": 2.0, "b": 3.0, "c": 4.0, "scale": lambda: 2.5, "mix": lambda x, n: x + n, "to_f64": float})
        if not math.isclose(float(actual), expected, rel_tol=1e-13, abs_tol=1e-13):
            raise AssertionError(f"{expression}: got {actual}, expected {expected}")
    print(f"Matched {len(expressions)} native floating-point expressions")


if __name__ == "__main__":
    main()
