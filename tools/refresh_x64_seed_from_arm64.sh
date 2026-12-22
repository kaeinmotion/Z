#!/bin/sh
# Generate the Linux seed with the Z x64 emitter on macOS ARM64.
set -eu
cd "$(dirname "$0")/.."
case "$(uname -s):$(uname -m)" in
    Darwin:arm64) ;;
    *) echo "Run this cross-seed refresh on macOS ARM64" >&2; exit 1 ;;
esac
test -x .z-native/driver-arm64
test -x .z-native/zexport
work=$(mktemp -d "${TMPDIR:-/tmp}/z-cross-seed.XXXXXX")
trap 'rm -rf "$work"' EXIT
.z-native/zexport tools/native_x64.z "$work/compiler.z"
.z-native/driver-arm64 "$work/compiler.z" "$work/host.s"
sh tools/link_native.sh "$work/host.s" "$work/host"
"$work/host" "$work/compiler.z" "$work/x64.s"
"$work/host" "$work/compiler.z" "$work/repeat.s"
.z-native/zcompare "$work/x64.s" "$work/repeat.s"
gzip -n -9 -c "$work/x64.s" > "$work/seed.gz"
mv "$work/seed.gz" bootstrap/seeds/x64.s.gz
echo "Updated deterministic x64 seed. Verify the fixed point on Linux."
