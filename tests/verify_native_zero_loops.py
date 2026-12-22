#!/usr/bin/env python3
"""Compare optimized scalar loops with an independent Python oracle."""
from pathlib import Path
import argparse
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def cases(count, extended=False):
    functions = []
    expected = []
    for case in range(count):
        start = case % 13 - 6
        end = start + 1 + case % 23
        divisor = 2 + case % 11
        remainder = case % 3 - 1 if not extended else case % (2 * divisor - 1) - (divisor - 1)
        initial = 7 if not extended else (0 if case % 4 == 0 else 7)
        functions.append(f"""def case_{case}() -> i64:
    value: i64 = {initial}
    for i in range({start}, {end}):
        if i % {divisor} == {remainder}:
            value = 0
    return value
""")
        expected.append(0 if any((abs(i) % divisor) * (-1 if i < 0 else 1) == remainder
                                 for i in range(start, end)) else initial)
    if extended:
        functions.append("""def nested() -> i64:
    value: i64 = 7
    for outer in range(0, 4):
        for inner in range(-3, 4):
            if inner == outer:
                value = 0
    return value
""")
    main_source = "def main() -> i64:\n"
    main_source += "".join(f"    print(case_{case}())\n" for case in range(len(expected)))
    if extended:
        main_source += "    print(nested())\n"
        expected.append(0)
    main_source += "    return 0\n"
    return "\n".join(functions) + "\n" + main_source, expected


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check-fixture", action="store_true")
    args = parser.parse_args()
    if args.check_fixture:
        source, expected = cases(48)
        fixture = ROOT / "tests/native_backend/zero_loop_signed.z"
        golden = fixture.with_suffix(".z.out")
        prefix = "# Signed remainder and bounded scalar loop regression cases.\n"
        if fixture.read_text() != prefix + source or golden.read_text() != "".join(f"{x}\n" for x in expected):
            raise SystemExit("Signed loop fixture differs from the reference generator")
        print("Signed loop fixture matches the reference generator")
        return
    program, expected = cases(128, extended=True)
    with tempfile.TemporaryDirectory(prefix="z-zero-loops-") as directory:
        source = Path(directory) / "cases.z"
        binary = Path(directory) / "cases"
        source.write_text(program)
        subprocess.run(["sh", "tools/z_native.sh", source, "-o", binary, "--json"],
                       cwd=ROOT, check=True, capture_output=True)
        output = subprocess.run([binary], check=True, capture_output=True, text=True)
        actual = [int(line) for line in output.stdout.splitlines()]
        if actual != expected or output.stderr:
            raise SystemExit("Native zero-loop output differs from the Python oracle")
    print(f"Matched {len(expected)} signed scalar loop cases, including a nested loop")


if __name__ == "__main__":
    main()
