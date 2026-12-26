#!/usr/bin/env python3
"""Check constant signed remainders against an independent integer reference."""
from pathlib import Path
import random
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    rng = random.Random(6127)
    divisors = sorted({*(1 << bit for bit in range(16)),
                       3, 7, 31, 97, 255, 257, 1023, 65521, 65535})
    values = [-(2**63 - 1), -(2**63 - 2), -65536, -257, -1, 0, 1, 257, 65536, 2**63 - 1]
    values += [rng.randrange(-(2**63) + 1, 2**63) for _ in range(10)]
    source = []
    for divisor in divisors:
        source += [f"def rem_{divisor}(x: i64) -> i64:", f"    return x % {divisor}", ""]
    expected = []
    for divisor in divisors:
        source.append(f"def check_{divisor}() -> void:")
        for value in values:
            source.append(f"    print(rem_{divisor}({value}))")
            expected.append(str((abs(value) % divisor) * (-1 if value < 0 else 1)))
        source.append("")
    source.append("def main() -> i64:")
    for divisor in divisors:
        source.append(f"    check_{divisor}()")
    source.append("    return 0")
    with tempfile.TemporaryDirectory(prefix="z-remainder-reference-") as directory:
        program = Path(directory) / "program.z"
        binary = Path(directory) / "program"
        program.write_text("\n".join(source) + "\n")
        subprocess.run(["sh", "tools/z_native.sh", str(program), "-o", str(binary), "--json"], cwd=ROOT, check=True)
        actual = subprocess.check_output([binary], text=True).splitlines()
    if actual != expected:
        for index, (got, want) in enumerate(zip(actual, expected)):
            if got != want:
                raise AssertionError(f"case {index}: got {got}, expected {want}")
        raise AssertionError(f"output length {len(actual)}, expected {len(expected)}")
    print(f"Matched {len(expected)} signed remainder cases")


if __name__ == "__main__":
    main()
