#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
suite=tools/native_test_suite.z
for source in tests/native_backend/*.z tests/native_backend/floats/*.z tests/native_backend/slices/*.z tests/fail_*.z tests/native_stdlib.z runtime/checks.z; do
    [ -f "$source" ] || { echo "Missing fixture $source" >&2; exit 1; }
    count=$(grep -F -c "native_case(\"$source\")" "$suite" || :)
    [ "$count" -eq 1 ] || { echo "Expected one suite entry for $source" >&2; exit 1; }
done
count=$(grep -c 'if not native_case("' "$suite")
expected=0
for source in tests/native_backend/*.z tests/native_backend/floats/*.z tests/native_backend/slices/*.z tests/fail_*.z tests/native_stdlib.z runtime/checks.z; do
    expected=$((expected + 1))
done
[ "$count" -eq "$expected" ] || { echo "Unexpected suite entries" >&2; exit 1; }
echo "Matched $count z acceptance test entries"
