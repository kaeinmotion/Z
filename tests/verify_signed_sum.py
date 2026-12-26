#!/usr/bin/env python3
"""Compare the signed slice sum helper with an independent integer oracle."""
from pathlib import Path
import random
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
INVALID = 100000001


def main():
    rng = random.Random(91824)
    cases = [[], [-1000], [1000], [-1000, 1000], [-1001], [1001],
             [0, -1, 1], [1000, -1000, -1001]]
    cases.extend([rng.randint(-1000, 1000) for _ in range(rng.randrange(1, 16))]
                 for _ in range(24))
    expected = [sum(values) if all(-1000 <= x <= 1000 for x in values) else INVALID
                for values in cases]
    # Each function owns a fresh slice, keeping allocation names unique.
    functions = []
    calls = []
    for index, values in enumerate(cases):
        body = [f'def case_{index}() -> i64:',
                f'    values: mut slice[i64] = alloc_i64({len(values)})']
        body.extend(f'    values[{i}] = {value}' for i, value in enumerate(values))
        body += ['    result: i64 = sum_signed_bounded_i64(values)',
                 '    free_slice(values)', '    return result', '']
        functions.extend(body)
        calls.append(f'    print(case_{index}())')
    source = f'import "{ROOT}/stdlib/slices.z"\n\n' + '\n'.join(
        functions + ['def main() -> i64:'] + calls + ['    return 0', ''])
    with tempfile.TemporaryDirectory(prefix="z-signed-sum-") as directory:
        program, binary = Path(directory) / "case.z", Path(directory) / "case"
        program.write_text(source)
        subprocess.run(["sh", "tools/z_native.sh", program, "-o", binary, "--json"],
                       cwd=ROOT, check=True, capture_output=True, timeout=60)
        actual = list(map(int, subprocess.check_output([binary], text=True, timeout=30).splitlines()))
        if actual != expected:
            raise AssertionError(f"Signed sums differ: {actual} != {expected}")
    print(f"Matched {len(cases)} signed sum cases")


if __name__ == "__main__":
    main()
