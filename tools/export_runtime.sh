#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-runtime.XXXXXX")
trap 'rm -rf "$work"' EXIT
./zbootstrap runtime/checks.z "$work/checks.c"
./zbootstrap tools/export_runtime.z "$work/export.c" "$work/export"
"$work/export" "$work/checks.c" "$work/checks.inc"
if [ "${1:-}" = --check ]; then
    cmp runtime/checks.inc "$work/checks.inc"
else
    cp "$work/checks.inc" runtime/checks.inc
fi
