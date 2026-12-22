#!/usr/bin/env python3
"""Keep the z acceptance suite synchronized with its fixture files."""
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]


def main():
    expected = set(json.loads((ROOT / "tests/native_backend/expected.json").read_text()))
    expected.update(str(p.relative_to(ROOT)) for p in (ROOT / "tests").glob("fail_*.z"))
    expected.update(("tests/native_stdlib.z", "runtime/checks.z"))
    source = (ROOT / "tools/native_test_suite.z").read_text()
    actual = re.findall(r'^[ ]+if not native_case\("([^"]+)"\):$', source, re.MULTILINE)
    if len(actual) != len(set(actual)) or set(actual) != expected:
        raise SystemExit(f"Missing {sorted(expected - set(actual))}, extra {sorted(set(actual) - expected)}")
    print(f"Matched {len(actual)} z acceptance test entries")


if __name__ == "__main__":
    main()
