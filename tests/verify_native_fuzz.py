#!/usr/bin/env python3
"""Compare deterministic scalar programs against the C-emitting Z backend."""

import argparse
import platform
import random
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def run(args):
    try:
        return subprocess.run([str(a) for a in args], cwd=ROOT, capture_output=True, timeout=60)
    except subprocess.TimeoutExpired as error:
        raise RuntimeError(f"Command timed out: {args}") from error


def checked(args):
    result = run(args)
    if result.returncode:
        raise RuntimeError(f"{args}: {result.stderr.decode(errors='replace')} {result.stdout.decode(errors='replace')}")
    return result.stdout


def programs(seed, count):
    rng = random.Random(seed)
    for index in range(count):
        a, b, c = (rng.randint(-12, 12) for _ in range(3))
        divisor = rng.randint(1, 9)
        op = rng.choice(("+", "-", "*"))
        comparison = rng.choice(("<", "<=", ">", ">=", "==", "!="))
        if index % 3 == 1:
            yield f"""def choose(a: i64, b: i64) -> i64:
    if a {comparison} b:
        return a
    else:
        return b

def main() -> i64:
    x: i64 = {a}
    y: i64 = {b}
    result: i64 = choose(x, y)
    print(result)
    for i in range({c}, {c + divisor}):
        print(i)
    return 0
"""
            continue
        if index % 3 == 2:
            yield f"""def main() -> i64:
    x: i64 = {a}
    y: i64 = {b}
    z: i64 = {c}
    value: i64 = x {op} (y + z)
    print(value)
    print(-x + (y * z))
    print(x - y - z)
    print(x + y * z)
    return 0
"""
            continue
        yield f"""def main() -> i64:
    x: i64 = {a}
    y: i64 = {b}
    z: i64 = {c}
    value: i64 = (x {op} y) + z
    quotient: i64 = value // {divisor}
    remainder: i64 = value % {divisor}
    print(value)
    print(quotient)
    print(remainder)
    if value {comparison} z:
        print(-value)
    else:
        print(value)
    return 0
"""


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--count", type=int, default=24)
    parser.add_argument("--seed", type=int, default=92741)
    args = parser.parse_args()
    target = {("Darwin", "arm64"): "arm64", ("Linux", "x86_64"): "x64"}.get(
        (platform.system(), platform.machine())
    )
    if not target:
        raise SystemExit("Native backend is unsupported on this platform")
    compiler = ROOT / "zbootstrap"
    with tempfile.TemporaryDirectory(prefix="z-native-fuzz-") as directory:
        work = Path(directory)
        driver = ROOT / ".z-native" / f"driver-{target}"
        if not driver.is_file():
            raise SystemExit("Run make native-tools first")
        source, assembly, native = (work / name for name in ("input.z", "program.s", "native"))
        ref_c, reference = work / "reference.c", work / "reference"
        for index, program in enumerate(programs(args.seed, args.count)):
            source.write_text(program)
            try:
                checked([compiler, source, "--verify-only", "--json"])
                checked([compiler, source, ref_c, reference])
                checked([driver, source, assembly, compiler])
                checked(["sh", ROOT / "tools/link_native.sh", assembly, native])
                expected, actual = run([reference]), run([native])
                if (expected.returncode, expected.stdout) != (actual.returncode, actual.stdout):
                    raise RuntimeError(f"reference {expected.returncode} {expected.stdout!r}, native {actual.returncode} {actual.stdout!r}")
            except RuntimeError as error:
                raise SystemExit(f"Case {index}, seed {args.seed}: {error}\n{program}") from error
    print(f"Matched {args.count} native programs (seed {args.seed}, {target})")


if __name__ == "__main__":
    main()
