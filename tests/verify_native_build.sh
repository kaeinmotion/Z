#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-native-build.XXXXXX")
trap 'rm -rf "$work"' EXIT
sh tools/z_native.sh tools/native_build.z -o "$work/builder" --json >/dev/null
printf 'source\n' > "$work/source"
printf 'different\n' > "$work/seed"
if "$work/builder" /usr/bin/false "$work/source" "$work/seed" "$work/output" "$work/binary" "$PWD/.z-native/zcompare" > "$work/log" 2>&1; then
    echo "Builder accepted a failed compiler" >&2
    exit 1
fi
if "$work/builder" /bin/cp "$work/source" "$work/seed" "$work/output" "$work/binary" "$PWD/.z-native/zcompare" > "$work/log" 2>&1; then
    echo "Builder accepted a mismatched seed" >&2
    exit 1
fi
test ! -e "$work/binary"
echo "Native build failure checks passed"
