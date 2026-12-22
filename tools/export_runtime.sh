#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-runtime.XXXXXX")
trap 'rm -rf "$work"' EXIT
./zc runtime/allocation.z --emit-c "$work/allocation.c" --json > "$work/proof"
sed -n '/^Z_PURE int64_t z_runtime_allocation_bytes_8.*{/,/^}/p' "$work/allocation.c" |
    sed 's/^Z_PURE/static inline Z_PURE/; s/z_runtime_allocation_bytes_8/z_rt_allocation_bytes_8/' > "$work/allocation.inc"
test -s "$work/allocation.inc"
if [ "${1:-}" = --check ]; then
    cmp runtime/allocation.inc "$work/allocation.inc"
else
    cp "$work/allocation.inc" runtime/allocation.inc
fi
