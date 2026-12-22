#!/bin/sh
# Test the policy source independently of the compiler's reserved symbol.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-policy.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
sed -e 's/z_native_allocation_valid/test_allocation_valid/g' -e 's/z_native_path_valid/test_path_valid/g' runtime/native_policy.z > "$work/policy.z"
cat >> "$work/policy.z" <<'Z'
def main() -> i64:
    if not test_allocation_valid(0) or not test_allocation_valid(2305843009213693950):
        return 1
    if test_allocation_valid(-1) or test_allocation_valid(2305843009213693951):
        return 2
    bytes: mut slice[i64] = alloc_i64(3)
    bytes[0] = 65
    bytes[1] = 255
    bytes[2] = 0
    valid: bool = test_path_valid(bytes, 2)
    valid = valid and not test_path_valid(bytes, 0)
    valid = valid and not test_path_valid(bytes, 3)
    valid = valid and not test_path_valid(bytes, 4)
    bytes[0] = 256
    valid = valid and not test_path_valid(bytes, 1)
    bad_byte: i64 = file_open_bytes(bytes, 1)
    bytes[0] = 0
    nul_byte: i64 = file_open_bytes(bytes, 1)
    valid = valid and bad_byte < 0 and nul_byte < 0
    for i in range(0, 300):
        bytes[0] = i
        accepted: bool = test_path_valid(bytes, 1)
        if i > 0 and i <= 255:
            valid = valid and accepted
        else:
            valid = valid and not accepted
    free_slice(bytes)
    if not valid:
        return 3
    return 0
Z
if ! sh tools/z_native.sh "$work/policy.z" -o "$work/policy" --json > "$work/report"; then
    cat "$work/report" >&2
    exit 1
fi
"$work/policy"
cat > "$work/reserved.z" <<'Z'
@pure
def z_native_path_valid(bytes: slice[i64], length: i64) -> bool:
    return True

def main() -> i64:
    return 0
Z
if sh tools/z_native.sh "$work/reserved.z" --verify-only --json > "$work/report"; then
    echo "Accepted a duplicate native runtime policy" >&2
    exit 1
fi
