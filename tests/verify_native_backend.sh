#!/bin/sh
# Check platform behavior and output preservation using the native compiler.
set -eu
cd "$(dirname "$0")/.."
case "$(uname -s):$(uname -m)" in
    Darwin:arm64) target=arm64 ;;
    Linux:x86_64) target=x64 ;;
    *) echo "Unsupported native target" >&2; exit 1 ;;
esac
work=$(mktemp -d "${TMPDIR:-/tmp}/z-native-test.XXXXXX")
trap 'rm -rf "$work"' EXIT
compile() {
    sh tools/z_native.sh "$1" -o "$2" --json > "$work/proof" || {
        cat "$work/proof" >&2
        return 1
    }
}
compile tests/native_registers.z "$work/registers"
"$work/registers"
for driver in validate_ir validate_capacity; do
    compile "tests/native_backend/drivers/$driver.z" "$work/$driver"
    "$work/$driver"
done
sh tools/native_test_case.sh docs/agent-quickstart.z
for source in tests/native_backend/floats/*.z; do
    sh tools/native_test_case.sh "$source"
done
printf '\000\001\177\200\377' > "$work/input.bin"
compile tests/native_backend/io/copy.z "$work/copy"
"$work/copy" "$work/input.bin" "$work/output.bin" > "$work/copy.out"
printf '0\n1\n127\n128\n255\n' > "$work/copy.expected"
.z-native/zcompare "$work/copy.expected" "$work/copy.out"
.z-native/zcompare "$work/input.bin" "$work/output.bin"
compile tests/native_backend/platform/files.z "$work/files"
"$work/files" "$work/input.bin" "$work/first.bin" > "$work/files.out"
printf '3\n0\n' > "$work/files.expected"
.z-native/zcompare "$work/files.expected" "$work/files.out"
printf '\000' > "$work/first.expected"
.z-native/zcompare "$work/first.expected" "$work/first.bin"
compile tests/native_backend/platform/paths.z "$work/paths"
"$work/paths" "$work/input.bin" > "$work/paths.out"
printf 'true\ntrue\ntrue\ntrue\ntrue\ntrue\n255\n' > "$work/paths.expected"
.z-native/zcompare "$work/paths.expected" "$work/paths.out"
for source in tests/native_backend/unsupported/*.z; do
    if sh tools/z_native.sh "$source" --verify-only --json > "$work/proof"; then
        echo "Native compiler accepted unsupported source: $source" >&2
        exit 1
    fi
done
cp tests/native_backend/arithmetic.z "$work/input.z"
ln "$work/input.z" "$work/alias.z"
if sh tools/native_compile.sh "$work/input.z" "$work/alias.z"; then
    echo "Native compiler accepted an input alias" >&2
    exit 1
fi
.z-native/zcompare tests/native_backend/arithmetic.z "$work/input.z"
mkdir -p "$work/modules/nested"
cp tests/modules/root.z "$work/modules/root.z"
cp tests/modules/nested/*.z "$work/modules/nested/"
compile "$work/modules/root.z" "$work/module"
status=0
"$work/module" || status=$?
test "$status" -eq 2
cp "$work/modules/nested/leaf.z" "$work/leaf-original.z"
if sh tools/native_compile.sh "$work/modules/root.z" "$work/modules/nested/leaf.z"; then
    echo "Native compiler overwrote an imported input" >&2
    exit 1
fi
.z-native/zcompare "$work/leaf-original.z" "$work/modules/nested/leaf.z"
printf 'def main() -> i64:\n    return 1 // 0\n' > "$work/invalid.z"
printf 'preserved\n' > "$work/output"
if sh tools/native_compile.sh "$work/invalid.z" "$work/output"; then
    echo "Native compiler accepted invalid input" >&2
    exit 1
fi
test "$(cat "$work/output")" = preserved
env -i PATH=/nonexistent ".z-native/driver-$target" tests/native_backend/arithmetic.z "$work/standalone.s"
if env -i PATH=/nonexistent ".z-native/driver-$target" "$work/invalid.z" "$work/invalid.s" > "$work/rejection"; then
    echo "Standalone native driver accepted invalid input" >&2
    exit 1
fi
test ! -e "$work/invalid.s"
echo "Native platform and output preservation checks passed"
