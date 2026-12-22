#!/usr/bin/env python3
"""Check that the standalone native driver rejects invalid programs."""

import json
import argparse
from pathlib import Path
import platform
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]

CASES = {
    "overflow": """def main() -> i64:
    x: i64 = 9223372036854775807
    return x + 1
""",
    "division": """def main() -> i64:
    x: i64 = 0
    return 1 // x
""",
    "bounds": """def main() -> i64:
    values: mut slice[i64] = alloc_i64(1)
    values[1] = 42
    free_slice(values)
    return 0
""",
    "double_free": """def main() -> i64:
    values: mut slice[i64] = alloc_i64(1)
    free_slice(values)
    free_slice(values)
    return 0
""",
    "leak": """def main() -> i64:
    values: mut slice[i64] = alloc_i64(1)
    return 0
""",
    "recursion": """def forever(n: i64) -> i64:
    return forever(n)

def main() -> i64:
    return forever(1)
""",
    "postcondition": """def wrong() -> i64:
    ensures result > 0
    return 0

def main() -> i64:
    return wrong()
""",
}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--reference", action="store_true")
    args = parser.parse_args()
    target = {("Darwin", "arm64"): "arm64", ("Linux", "x86_64"): "x64"}.get(
        (platform.system(), platform.machine())
    )
    if target is None:
        raise SystemExit("Unsupported native target")
    driver = ROOT / ".z-native" / f"driver-{target}"
    with tempfile.TemporaryDirectory(prefix="z-native-rejections-") as directory:
        work = Path(directory)
        for name, source in CASES.items():
            path, assembly = work / f"{name}.z", work / f"{name}.s"
            path.write_text(source)
            if args.reference:
                reference = subprocess.run(
                    [ROOT / "zbootstrap", path, "--verify-only", "--json"],
                    capture_output=True, text=True,
                )
                if json.loads(reference.stdout)["status"] != "rejected":
                    raise SystemExit(f"Reference unexpectedly accepted {name}")
            native = subprocess.run([driver, path, assembly], capture_output=True, text=True)
            if native.returncode == 0 or assembly.exists() or "E_COMPOSED_" not in native.stdout:
                raise SystemExit(f"Native driver unexpectedly accepted {name}")
    fixtures = sorted((ROOT / "tests").glob("fail_*.z"))
    if not fixtures:
        raise SystemExit("Missing negative regression fixtures")
    for path in fixtures:
        result = subprocess.run(
            ["sh", ROOT / "tools/z_native.sh", path, "--verify-only", "--json"],
            capture_output=True, text=True, timeout=30,
        )
        report = json.loads(result.stdout)
        if result.returncode == 0 or report["status"] != "rejected":
            raise SystemExit(f"Native compiler unexpectedly accepted {path}")
        if not all(item.get("hint") for item in report["diagnostics"]):
            raise SystemExit(f"Native compiler omitted a diagnostic hint for {path}")
    print(f"Rejected {len(CASES) + len(fixtures)} invalid native programs")


if __name__ == "__main__":
    main()
