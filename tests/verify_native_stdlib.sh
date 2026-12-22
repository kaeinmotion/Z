#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-stdlib.XXXXXX")
trap 'rm -rf "$work"' EXIT
for source in tests/native_stdlib.z runtime/checks.z; do
    sh tools/z_native.sh "$source" -o "$work/check" --json >/dev/null
    "$work/check"
done
echo "Native standard library and runtime checks passed"
