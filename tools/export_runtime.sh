#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-runtime.XXXXXX")
trap 'rm -rf "$work"' EXIT
./zbootstrap runtime/checks.z "$work/checks.c"
for name in allocation_fits_8 file_handle_valid path_bytes_valid; do
    sed -n "/^bool z_runtime_${name}.*{/p" "$work/checks.c" |
        sed "s/^bool /static inline bool /; s/z_runtime_${name}/z_rt_${name}/; s/ Z_RESTRICT//g" > "$work/$name"
    test "$(wc -l < "$work/$name")" -eq 1
done
cat "$work/allocation_fits_8" "$work/file_handle_valid" "$work/path_bytes_valid" > "$work/checks.inc"
if [ "${1:-}" = --check ]; then
    cmp runtime/checks.inc "$work/checks.inc"
else
    cp "$work/checks.inc" runtime/checks.inc
fi
