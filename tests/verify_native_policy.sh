#!/bin/sh
# Test the policy source independently of the compiler's reserved symbol.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-policy.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
sed 's/z_native_allocation_valid/test_allocation_valid/g' runtime/native_policy.z > "$work/policy.z"
cat >> "$work/policy.z" <<'Z'
def main() -> i64:
    if not test_allocation_valid(0) or not test_allocation_valid(2305843009213693950):
        return 1
    if test_allocation_valid(-1) or test_allocation_valid(2305843009213693951):
        return 2
    return 0
Z
sh tools/z_native.sh "$work/policy.z" -o "$work/policy" --json > /dev/null
"$work/policy"
