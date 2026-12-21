#!/bin/bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
work=$(mktemp -d "${TMPDIR:-/tmp}/z-composed.XXXXXX")
trap 'rm -rf "$work"' EXIT

for input in tests/bootstrap_executable.z tests/valid_structs.z tests/valid_struct_return.z \
    tests/valid_recursive_termination.z tests/valid_mutual_recursion.z tests/valid_composed_loops.z \
    tests/valid_composed_division.z; do
    ./zc "$input" -o "$work/reference" --json > "$work/reference.json"
    grep -q '"status": "proven"' "$work/reference.json"
    ./zcomposed "$input" "$work/generated.c"
    clang -std=c11 -D_DEFAULT_SOURCE -Wno-parentheses-equality -O2 -Iruntime "$work/generated.c" -o "$work/generated"
    reference_status=0
    generated_status=0
    "$work/reference" > "$work/reference.out" || reference_status=$?
    "$work/generated" > "$work/generated.out" || generated_status=$?
    test "$reference_status" -eq "$generated_status"
    cmp "$work/reference.out" "$work/generated.out"
done

for input in tests/fail_*.z; do
    if ./zcomposed "$input" "$work/rejected.c" > "$work/rejected.log"; then
        echo "Compositional compiler accepted invalid input: $input" >&2
        exit 1
    fi
done
echo "Compositional compiler smoke checks passed."
