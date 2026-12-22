#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-capacity.XXXXXX")
trap 'rm -rf "$work"' EXIT
sh tools/z_native.sh tools/native_capacity.z -o "$work/capacity" --json >/dev/null
"$work/capacity" "$work/case.z" "$work/expected"
