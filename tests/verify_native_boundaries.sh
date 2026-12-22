#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-boundaries.XXXXXX")
trap 'rm -rf "$work"' EXIT
sh tools/z_native.sh tools/native_boundaries.z -o "$work/boundaries" --json >/dev/null
"$work/boundaries" "$work/case.z"
