#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-runtime-export.XXXXXX")
trap 'rm -rf "$work"' EXIT
./zbootstrap tools/export_runtime.z "$work/export.c" "$work/export"
./zbootstrap runtime/checks.z "$work/checks.c"
"$work/export" "$work/checks.c" "$work/checks.inc"
cmp runtime/checks.inc "$work/checks.inc"
cp "$work/checks.c" "$work/original.c"
ln "$work/checks.c" "$work/alias.c"
if "$work/export" "$work/checks.c" "$work/alias.c"; then
    echo "Runtime exporter accepted an input alias" >&2
    exit 1
fi
cmp "$work/checks.c" "$work/original.c"
printf 'invalid\n' > "$work/invalid.c"
if "$work/export" "$work/invalid.c" "$work/invalid.inc"; then
    echo "Runtime exporter accepted incomplete input" >&2
    exit 1
fi
echo "Z runtime exporter checks passed"
