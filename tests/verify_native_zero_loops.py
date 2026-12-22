#!/usr/bin/env python3
"""Compare optimized scalar loops with an independent Python oracle."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    functions = []
    expected = []
    for case in range(64):
        start = case % 5
        end = start + 1 + case % 23
        divisor = 2 + case % 11
        remainder = case % divisor
        initial = 0 if case % 4 == 0 else 7
        functions.append(f"""def case_{case}() -> i64:
    value: i64 = {initial}
    for i in range({start}, {end}):
        if i % {divisor} == {remainder}:
            value = 0
    return value
""")
        expected.append(0 if any(i % divisor == remainder for i in range(start, end)) else initial)
    main_source = "def main() -> i64:\n"
    main_source += "".join(f"    print(case_{case}())\n" for case in range(len(expected)))
    main_source += "    return 0\n"
    with tempfile.TemporaryDirectory(prefix="z-zero-loops-") as directory:
        source = Path(directory) / "cases.z"
        binary = Path(directory) / "cases"
        source.write_text("\n".join(functions) + "\n" + main_source)
        subprocess.run(["sh", "tools/z_native.sh", source, "-o", binary, "--json"],
                       cwd=ROOT, check=True, capture_output=True)
        output = subprocess.run([binary], check=True, capture_output=True, text=True)
        actual = [int(line) for line in output.stdout.splitlines()]
        if actual != expected or output.stderr:
            raise SystemExit("Native zero-loop output differs from the Python oracle")
    print(f"Matched {len(expected)} scalar loop cases")


if __name__ == "__main__":
    main()
