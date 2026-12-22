#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-fuzz.XXXXXX")
trap 'rm -rf "$work"' EXIT
sh tools/z_native.sh tools/native_fuzz.z -o "$work/fuzz" --json >/dev/null
"$work/fuzz" "$work/case.z" "$work/expected"
