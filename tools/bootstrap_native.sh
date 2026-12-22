#!/bin/sh
# Bootstrap the Z compiler using only generated assembly and platform tools.
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"
case "$(uname -s):$(uname -m)" in
    Darwin:arm64) arch=arm64 ;;
    Linux:x86_64) arch=x64 ;;
    *) echo "Native bootstrap supports macOS ARM64 and Linux x86-64" >&2; exit 1 ;;
esac
mkdir -p .z-native
work=$(mktemp -d "$root/.z-native/bootstrap.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
gzip -dc "bootstrap/seeds/$arch.s.gz" > "$work/seed.s"
sh tools/link_native.sh "$work/seed.s" "$work/stage0"
"$work/stage0" tools/export_selfhost.z "$work/exporter.s"
sh tools/link_native.sh "$work/exporter.s" "$work/exporter"
"$work/stage0" tools/native_build.z "$work/builder.s"
sh tools/link_native.sh "$work/builder.s" "$work/builder"
"$work/stage0" tools/native_diagnostic.z "$work/diagnostic.s"
sh tools/link_native.sh "$work/diagnostic.s" "$work/zdiagnostic"
"$work/stage0" tools/native_compare.z "$work/compare.s"
sh tools/link_native.sh "$work/compare.s" "$work/zcompare"
"$work/exporter" "tools/native_$arch.z" "$work/compiler.z"
if ! "$work/builder" "$work/stage0" "$work/compiler.z" "$work/seed.s" "$work/stage1.s" "$work/stage1" "$work/zcompare"; then
    echo "Native compiler rebuild failed" >&2
    exit 1
fi
mv "$work/stage1" ".z-native/driver-$arch"
mv "$work/exporter" .z-native/zexport
mv "$work/zdiagnostic" .z-native/zdiagnostic
mv "$work/zcompare" .z-native/zcompare
echo "Native $arch compiler and tools bootstrapped from Z-generated assembly"
