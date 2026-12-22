#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
sh tools/native_test_case.sh docs/agent-histogram.z
work=$(mktemp -d "${TMPDIR:-/tmp}/z-stdlib.XXXXXX")
trap 'rm -rf "$work"' EXIT
for source in tests/native_stdlib.z tests/native_sum_checked.z tests/native_lower_bound.z runtime/checks.z; do
    sh tools/z_native.sh "$source" -o "$work/check" --json >/dev/null
    "$work/check"
done
cat > "$work/invalid.z" <<EOF
import "$PWD/stdlib/math.z"

def main() -> i64:
    return abs_i64(-100000001)
EOF
if sh tools/z_native.sh "$work/invalid.z" --verify-only --json > "$work/proof"; then
    echo "Accepted an out-of-range absolute value" >&2
    exit 1
fi
grep -q '"status":"rejected"' "$work/proof"
echo "Native standard library and runtime checks passed"
