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
./zexport tests/native_backend/drivers/validate_capacity.z "$work/capacity.z"
./zbootstrap "$work/capacity.z" "$work/capacity.c" "$work/capacity"
"$work/capacity"
mkdir "$work/platform-tools"
for tool in sh dirname uname mktemp rm cp mv; do
    ln -s "$(command -v "$tool")" "$work/platform-tools/$tool"
done
if [ "$target" = arm64 ]; then
    for tool in xcrun sw_vers realpath; do
        ln -s "$(command -v "$tool")" "$work/platform-tools/$tool"
    done
fi
PATH="$work/platform-tools" /bin/sh tools/native_compile.sh tests/native_backend/arithmetic.z "$work/no-clang"
"$work/no-clang" > "$work/no-clang.out"
echo "PASS $target native linking without clang on PATH"
./zexport tests/native_backend/drivers/literal_lower.z "$work/literal-lower.z"
./zbootstrap "$work/literal-lower.z" "$work/literal-lower.c" "$work/literal-lower"
"$work/literal-lower"
./zexport tests/native_backend/drivers/emit_literals.z "$work/literals.z"
./zbootstrap "$work/literals.z" "$work/literals.c" "$work/literals-emitter"
"$work/literals-emitter" "$work/arm64.s" "$work/x64.s"
sh tools/link_native.sh "$work/$target.s" "$work/literals"
"$work/literals" "$work/literal-data" /usr/bin/true > "$work/literal-output"
printf 'Hi\n1\n3.5\n1\n1\n65\n1\n1\n' > "$work/literal-expected"
cmp "$work/literal-output" "$work/literal-expected"
printf 'OK' > "$work/literal-expected"
cmp "$work/literal-data" "$work/literal-expected"
echo "PASS $target literal and string runtime"
for source in tests/native_backend/*.z tests/native_backend/slices/*.z; do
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

# File tests use only paths inside the temporary directory.
for source in tests/native_backend/io/*.z; do
    name=$(basename "$source" .z)
    ./zbootstrap "$source" --verify-only --json > "$work/proof.json"
    ./zbootstrap "$source" "$work/$name.c" "$work/$name-reference"
    sh tools/native_compile.sh "$source" "$work/$name-native"
done

compare_io_case() {
    expected=$1
    shift
    input=$1
    reference_status=0
    native_status=0
    "$work/copy-reference" "$input" "$work/reference.bin" > "$work/reference.out" || reference_status=$?
    "$work/copy-native" "$input" "$work/native.bin" > "$work/native.out" || native_status=$?
    test "$reference_status" -eq "$expected"
    test "$native_status" -eq "$expected"
    cmp "$work/reference.out" "$work/native.out"
    if [ "$expected" -eq 0 ]; then
        cmp "$work/reference.bin" "$work/native.bin"
        cmp "$input" "$work/native.bin"
    fi
    rm -f "$work/reference.bin" "$work/native.bin"
}
printf '\000\001\177\200\377' > "$work/bytes.bin"
compare_io_case 0 "$work/bytes.bin"
: > "$work/empty.bin"
compare_io_case 0 "$work/empty.bin"
compare_io_case 1 "$work/missing.bin"
reference_status=0
native_status=0
"$work/copy-reference" "$work/bytes.bin" "$work/missing-dir/output" > "$work/reference.out" || reference_status=$?
"$work/copy-native" "$work/bytes.bin" "$work/missing-dir/output" > "$work/native.out" || native_status=$?
test "$reference_status" -eq 2
test "$native_status" -eq 2
cmp "$work/reference.out" "$work/native.out"
"$work/invalid_handles-reference" one two > "$work/reference.out"
"$work/invalid_handles-native" one two > "$work/native.out"
cmp "$work/reference.out" "$work/native.out"
mkdir "$work/literal-reference" "$work/literal-native"
(cd "$work/literal-reference" && "$work/literals-reference") > "$work/reference.out"
(cd "$work/literal-native" && "$work/literals-native") > "$work/native.out"
cmp "$work/reference.out" "$work/native.out"
cmp "$work/literal-reference/literal.bin" "$work/literal-native/literal.bin"
printf 'z native\n' > "$work/expected-literal.bin"
cmp "$work/expected-literal.bin" "$work/literal-native/literal.bin"
echo "PASS $target file I/O"

cp tests/native_backend/arithmetic.z "$work/input.z"
ln "$work/input.z" "$work/alias.z"
if sh tools/native_compile.sh "$work/input.z" "$work/alias.z"; then
    echo "Native compiler accepted an input alias" >&2
    exit 1
fi
cmp tests/native_backend/arithmetic.z "$work/input.z"
mkdir -p "$work/modules/nested"
cp tests/modules/root.z "$work/modules/root.z"
cp tests/modules/nested/*.z "$work/modules/nested/"
sh tools/native_compile.sh "$work/modules/root.z" "$work/module-native"
module_status=0
"$work/module-native" || module_status=$?
test "$module_status" -eq 2
cp "$work/modules/nested/leaf.z" "$work/leaf-original.z"
if sh tools/native_compile.sh "$work/modules/root.z" "$work/modules/nested/leaf.z"; then
    echo "Native compiler overwrote an imported input" >&2
    exit 1
fi
cmp "$work/leaf-original.z" "$work/modules/nested/leaf.z"
printf 'def main() -> i64:\n    return 1 // 0\n' > "$work/invalid.z"
printf 'preserved\n' > "$work/output"
if sh tools/native_compile.sh "$work/invalid.z" "$work/output"; then
    echo "Native compiler accepted invalid input" >&2
    exit 1
fi
test "$(cat "$work/output")" = preserved

# The native driver verifies input without invoking a separate compiler.
env -i PATH=/nonexistent ".z-native/driver-$target" tests/native_backend/arithmetic.z "$work/standalone.s"
if env -i PATH=/nonexistent ".z-native/driver-$target" "$work/invalid.z" "$work/invalid.s" > "$work/rejection"; then
    echo "Standalone native driver accepted invalid input" >&2
    exit 1
fi
test ! -e "$work/invalid.s"
for source in tests/native_backend/unsupported/*.z; do
    ./zbootstrap "$source" --verify-only --json > "$work/proof.json"
    if sh tools/native_compile.sh "$source" "$work/output"; then
        echo "Native compiler accepted unsupported source: $source" >&2
        exit 1
    fi
    test "$(cat "$work/output")" = preserved
done

# Lowering errors identify the original source line without altering the output.
if sh tools/native_compile.sh tests/native_backend/unsupported/float_expression.z "$work/output" 2> "$work/diagnostic"; then
    echo "Native compiler accepted an unsupported float expression" >&2
    exit 1
fi
test "$(sed -n '2p' "$work/diagnostic")" = 3
test "$(sed -n '4p' "$work/diagnostic")" = 4
test "$(cat "$work/output")" = preserved

for source in tests/native_backend/floats/*.z; do
    ./zbootstrap "$source" --verify-only --json > "$work/proof.json"
    ./zbootstrap "$source" "$work/float.c" "$work/float-reference"
    sh tools/native_compile.sh "$source" "$work/float-native"
    "$work/float-reference" > "$work/reference.out"
    "$work/float-native" > "$work/native.out"
    cmp "$work/reference.out" "$work/native.out"
    echo "PASS $target $source"
done

for source in tests/native_backend/platform/*.z; do
    ./zbootstrap "$source" --verify-only --json > "$work/proof.json"
    ./zbootstrap "$source" "$work/platform.c" "$work/platform-reference"
    sh tools/native_compile.sh "$source" "$work/platform-native"
    printf '\000\001\177\200\377' > "$work/platform-input"
    "$work/platform-reference" "$work/platform-input" "$work/reference.bin" > "$work/reference.out"
    "$work/platform-native" "$work/platform-input" "$work/native.bin" > "$work/native.out"
    cmp "$work/reference.out" "$work/native.out"
    if [ "$(basename "$source" .z)" = files ]; then
        cmp "$work/reference.bin" "$work/native.bin"
    fi
    echo "PASS $target $source"
done
