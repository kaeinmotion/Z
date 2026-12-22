#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-zero-loops.XXXXXX")
trap 'rm -rf "$work"' EXIT
sh tools/z_native.sh tests/native_backend/zero_loop_signed.z -o "$work/test" --json >/dev/null
"$work/test" > "$work/actual"
.z-native/zcompare tests/native_backend/zero_loop_signed.z.out "$work/actual"
echo "Signed scalar loop cases matched"
