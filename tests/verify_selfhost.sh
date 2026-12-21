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
"$work/stage3" bootstrap/zc.z "$work/stage4.c"
cmp "$work/stage3.c" "$work/stage4.c"
"$work/stage3" tests/bootstrap_executable.z "$work/example.c"
clang -std=c11 -D_DEFAULT_SOURCE -Iruntime "$work/example.c" -o "$work/example"
status=0
"$work/example" || status=$?
test "$status" -eq 42

for input in tests/valid_binary_search.z tests/valid_dot_product.z tests/valid_structs.z \
    tests/valid_struct_return.z tests/valid_recursive_termination.z \
    tests/valid_mutual_recursion.z tests/valid_stdlib_and_str.z; do
    ./zc "$input" -o "$work/reference" --json > "$work/reference.json"
    grep -q '"status": "proven"' "$work/reference.json"
    "$work/stage3" "$input" "$work/generated.c"
    clang -std=c11 -D_DEFAULT_SOURCE -O2 -Iruntime "$work/generated.c" -o "$work/generated"
    "$work/reference" > "$work/reference.out"
    "$work/generated" > "$work/generated.out"
    cmp "$work/reference.out" "$work/generated.out"
done

for input in tests/fail_*.z; do
    if "$work/stage3" "$input" "$work/rejected.c"; then
        echo "Self-hosted compiler accepted invalid input: $input" >&2
        exit 1
    fi
done
echo "Self-hosting verified through stage 4."
