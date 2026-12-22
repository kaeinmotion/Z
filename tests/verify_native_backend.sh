#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
case "$(uname -s):$(uname -m)" in
    Darwin:arm64) target=arm64 ;;
    Linux:x86_64) target=x64 ;;
    *) echo "SKIP native backend on $(uname -s) $(uname -m)"; exit 0 ;;
esac
work=$(mktemp -d "${TMPDIR:-/tmp}/z-native-test.XXXXXX")
trap 'rm -rf "$work"' EXIT
./zbootstrap tests/native_backend/drivers/validate_ir.z --verify-only --json > "$work/validate.json"
./zbootstrap tests/native_backend/drivers/validate_ir.z "$work/validate.c" "$work/validate"
"$work/validate"
echo "PASS native IR validation"
for source in tests/native_backend/*.z; do
    ./zbootstrap "$source" --verify-only --json > "$work/proof.json"
    ./zbootstrap "$source" "$work/reference.c" "$work/reference"
    sh tools/native_compile.sh "$source" "$work/native"
    reference_status=0
    native_status=0
    "$work/reference" > "$work/reference.out" || reference_status=$?
    "$work/native" > "$work/native.out" || native_status=$?
    if [ "$reference_status" -ne "$native_status" ]; then
        echo "Exit mismatch: $source ($reference_status vs $native_status)" >&2
        exit 1
    fi
    cmp "$work/reference.out" "$work/native.out"
    echo "PASS $target $source"
done

cp tests/native_backend/arithmetic.z "$work/input.z"
ln "$work/input.z" "$work/alias.z"
if sh tools/native_compile.sh "$work/input.z" "$work/alias.z"; then
    echo "Native compiler accepted an input alias" >&2
    exit 1
fi
cmp tests/native_backend/arithmetic.z "$work/input.z"
printf 'def main() -> i64:\n    return 1 // 0\n' > "$work/invalid.z"
printf 'preserved\n' > "$work/output"
if sh tools/native_compile.sh "$work/invalid.z" "$work/output"; then
    echo "Native compiler accepted invalid input" >&2
    exit 1
fi
test "$(cat "$work/output")" = preserved
for source in tests/native_backend/unsupported/*.z; do
    ./zbootstrap "$source" --verify-only --json > "$work/proof.json"
    if sh tools/native_compile.sh "$source" "$work/output"; then
        echo "Native compiler accepted unsupported source: $source" >&2
        exit 1
    fi
    test "$(cat "$work/output")" = preserved
done
