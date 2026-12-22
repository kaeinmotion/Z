#!/usr/bin/env python3
"""Run native compiler regression fixtures without a C compiler or legacy Z."""
import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    expected = json.loads((ROOT / "tests/native_backend/expected.json").read_text())
    env = dict(os.environ, Z_NATIVE_HOME=os.environ.get("Z_NATIVE_HOME", str(ROOT / ".z-native")))
    with tempfile.TemporaryDirectory(prefix="z-native-test-") as directory:
        binary = Path(directory) / "program"
        for source, result in expected.items():
            subprocess.run(
                ["sh", "tools/z_native.sh", source, "-o", binary],
                cwd=ROOT, env=env, check=True,
            )
            run = subprocess.run([binary], capture_output=True, text=True)
            actual = {"exit": run.returncode, "stdout": run.stdout, "stderr": run.stderr}
            if actual != result:
                raise SystemExit(f"{source}: expected {result!r}, got {actual!r}")
    print(f"Matched {len(expected)} native regression fixtures")


if __name__ == "__main__":
    main()
