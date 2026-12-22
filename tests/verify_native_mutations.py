#!/usr/bin/env python3
"""Exercise malformed source without allowing crashes or partial output."""
from collections import Counter
from pathlib import Path
import json
import random
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SOURCE = b"""def square(x: i64) -> i64:
    requires x >= 0 and x <= 100
    return x * x

def main() -> i64:
    value: i64 = square(12)
    print(value)
    return 0
"""


def main():
    rng = random.Random(90210)
    counts = Counter()
    with tempfile.TemporaryDirectory(prefix="z-mutation-") as directory:
        source = Path(directory) / "case.z"
        output = Path(directory) / "case"
        for index in range(500):
            data = SOURCE
            for _ in range(rng.randint(1, 4)):
                pos = rng.randrange(len(data) + 1)
                operation = rng.randrange(3)
                replacement = rng.choice((b"@", b"\n", b"\t", b"(", b")", b":", b"0", b'"', b"[", b"]", b"\x00", b"\xff"))
                if operation == 0:
                    replacement = b""
                end = pos if operation == 1 else min(pos + 1, len(data))
                data = data[:pos] + replacement + data[end:]
            source.write_bytes(data)
            output.write_bytes(b"sentinel")
            try:
                result = subprocess.run(["sh", "tools/z_native.sh", source, "-o", output, "--json"], cwd=ROOT, capture_output=True, timeout=10)
            except subprocess.TimeoutExpired as exc:
                raise AssertionError(f"case {index} timed out: {data!r}") from exc
            if result.returncode < 0:
                raise AssertionError(f"case {index} crashed: {result.returncode}, {data!r}")
            if result.returncode != 0:
                if output.read_bytes() != b"sentinel":
                    raise AssertionError(f"case {index} changed output on rejection: {data!r}")
                try:
                    report = json.loads(result.stdout)
                    assert report["status"] == "rejected" and report["diagnostics"][0]["code"].startswith("E_")
                except (ValueError, KeyError, IndexError, AssertionError) as exc:
                    raise AssertionError(f"case {index} lacks a diagnostic: {result!r}") from exc
            counts["accepted" if result.returncode == 0 else "rejected"] += 1
    print(f"Checked 500 source mutations: {dict(counts)}")


if __name__ == "__main__":
    main()
