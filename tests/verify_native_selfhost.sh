#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
case "$(uname -s):$(uname -m)" in
    Darwin:arm64) arch=arm64 ;;
    Linux:x86_64) arch=x64 ;;
    *) echo "Native self-host check requires a supported native target" >&2; exit 1 ;;
esac
work=$(mktemp -d "${TMPDIR:-/tmp}/z-native-selfhost.XXXXXX")
trap 'rm -rf "$work"' EXIT
".z-native/zexport" "tools/native_$arch.z" "$work/compiler.z"
".z-native/driver-$arch" "$work/compiler.z" "$work/stage2.s"
sh tools/link_native.sh "$work/stage2.s" "$work/stage2"
env -i PATH=/nonexistent "$work/stage2" "$work/compiler.z" "$work/stage3.s"
.z-native/zcompare "$work/stage2.s" "$work/stage3.s"
sh tools/link_native.sh "$work/stage3.s" "$work/stage3"
env -i PATH=/nonexistent "$work/stage3" tests/native_backend/arithmetic.z "$work/example.s"
sh tools/link_native.sh "$work/example.s" "$work/example"
"$work/example" > "$work/actual"
test ! -s "$work/actual"
env -i PATH=/nonexistent "$work/stage3" tests/native_backend/large_literals.z "$work/literals.s"
sh tools/link_native.sh "$work/literals.s" "$work/literals"
test "$("$work/literals")" = "$(printf '1000000000000\n9223372036854775807\n-1000000000000')"
echo "Native compiler stages agree and compile the example"
