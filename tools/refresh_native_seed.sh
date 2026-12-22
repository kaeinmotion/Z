#!/bin/sh
# Use the previous native compiler to produce and verify a new seed.
set -eu
cd "$(dirname "$0")/.."
case "$(uname -s):$(uname -m)" in
    Darwin:arm64) arch=arm64 ;;
    Linux:x86_64) arch=x64 ;;
    *) echo "Native bootstrap supports macOS ARM64 and Linux x86-64" >&2; exit 1 ;;
esac
compiler=".z-native/driver-$arch"
exporter=.z-native/zexport
if [ ! -x "$compiler" ] || [ ! -x "$exporter" ]; then
    echo "Build the previous native compiler and exporter first" >&2
    exit 1
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/z-refresh.XXXXXX")
trap 'rm -rf "$work"' EXIT
"$exporter" "tools/native_$arch.z" "$work/compiler.z"
"$compiler" "$work/compiler.z" "$work/stage1.s"
sh tools/link_native.sh "$work/stage1.s" "$work/stage1"
env -i PATH=/nonexistent "$work/stage1" "$work/compiler.z" "$work/stage2.s"
sh tools/link_native.sh "$work/stage2.s" "$work/stage2"
env -i PATH=/nonexistent "$work/stage2" "$work/compiler.z" "$work/stage3.s"
.z-native/zcompare "$work/stage2.s" "$work/stage3.s"
gzip -n -9 -c "$work/stage3.s" > "$work/seed.gz"
mv "$work/seed.gz" "bootstrap/seeds/$arch.s.gz"
echo "Updated verified $arch seed"
