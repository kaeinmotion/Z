#!/usr/bin/env python3
"""Check relational subtraction bounds against valid and invalid contracts."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    with tempfile.TemporaryDirectory(prefix="z-relations-") as directory:
        source = Path(directory) / "case.z"
        cases = [
            ("a >= b", "a - b", "result >= 0", True),
            ("a <= b", "a - b", "result <= 0", True),
            ("a >= b", "(a + 2) - (b + 1)", "result >= 1", True),
            ("a <= b", "(a + 1) - (b + 2)", "result <= -1", True),
            ("a >= b", "a - b", "result > 0", False),
            ("a <= b", "a - b", "result < 0", False),
            ("a >= b", "a - b - 1", "result >= 0", False),
            ("a <= b", "a - b + 1", "result <= 0", False),
        ]
        for relation, expression, postcondition, expected in cases:
            source.write_text(f"""def difference(a: i64, b: i64) -> i64:
    requires a >= 0 and a <= 1000
    requires b >= 0 and b <= 1000
    requires {relation}
    ensures {postcondition}
    return {expression}

def main() -> i64:
    return 0
""")
            result = subprocess.run(
                ["sh", ROOT / "tools/z_native.sh", source, "--verify-only", "--json"],
                cwd=ROOT, capture_output=True, text=True,
            )
            if (result.returncode == 0) != expected:
                raise SystemExit(f"{relation}, {expression}, {postcondition}: {result.stdout}")
    print(f"Passed {len(cases)} relational bound checks")


if __name__ == "__main__":
    main()
