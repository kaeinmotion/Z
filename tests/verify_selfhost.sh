#!/bin/bash
set -euo pipefail

work=$(mktemp -d "${TMPDIR:-/tmp}/z-selfhost.XXXXXX")
trap 'rm -rf "$work"' EXIT

if ! ./zbootstrap bootstrap/zc.z "$work/stage2.c"; then
    echo "Self-hosting incomplete. Stage 1 cannot compile bootstrap/zc.z." >&2
    exit 1
fi
clang -std=c11 -D_DEFAULT_SOURCE -Iruntime "$work/stage2.c" -o "$work/stage2"
"$work/stage2" bootstrap/zc.z "$work/stage3.c"
cmp "$work/stage2.c" "$work/stage3.c"
clang -std=c11 -D_DEFAULT_SOURCE -Iruntime "$work/stage3.c" -o "$work/stage3"
"$work/stage3" tests/bootstrap_executable.z "$work/example.c"
clang -std=c11 -D_DEFAULT_SOURCE -Iruntime "$work/example.c" -o "$work/example"
status=0
"$work/example" || status=$?
test "$status" -eq 42
echo "Self-hosting verified through stage 3."
