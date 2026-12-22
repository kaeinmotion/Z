#!/usr/bin/env python3
"""Keep the z acceptance suite synchronized with its fixture files."""
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]


def main():
    fixtures = json.loads((ROOT / "tests/native_backend/expected.json").read_text())
    for source, result in fixtures.items():
        output = ROOT / (source + ".out")
        recorded = output.read_text() if output.exists() else ""
        if result != {"exit": 0, "stdout": recorded, "stderr": ""}:
            raise SystemExit(f"Golden output differs from reference manifest for {source}")
    expected = set(fixtures)
    expected.update(str(p.relative_to(ROOT)) for p in (ROOT / "tests").glob("fail_*.z"))
    expected.update(("tests/native_stdlib.z", "tests/native_sum_checked.z", "tests/native_sequence.z", "tests/native_runtime_policy.z", "runtime/checks.z"))
    source = (ROOT / "tools/native_test_suite.z").read_text()
    actual = re.findall(r'^[ ]+if not native_case\("([^"]+)"\):$', source, re.MULTILINE)
    if len(actual) != len(set(actual)) or set(actual) != expected:
        raise SystemExit(f"Missing {sorted(expected - set(actual))}, extra {sorted(set(actual) - expected)}")
    print(f"Matched {len(actual)} z acceptance test entries")


if __name__ == "__main__":
    main()
