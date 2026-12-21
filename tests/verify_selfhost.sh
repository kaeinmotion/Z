#!/bin/bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
work=$(mktemp -d "${TMPDIR:-/tmp}/z-selfhost.XXXXXX")
trap 'rm -rf "$work"' EXIT

exporter=${Z_EXPORTER:-./zexport}
"$exporter" bootstrap/composed_main.z "$work/selfhost.z"
cmp bootstrap/selfhost.z "$work/selfhost.z"
./zc bootstrap/selfhost.z -o "$work/stage1" --json > "$work/stage1.json"
grep -q '"status": "proven"' "$work/stage1.json"
"$work/stage1" bootstrap/selfhost.z "$work/stage2.c"
clang -std=c11 -D_DEFAULT_SOURCE -Wno-parentheses-equality -O2 -Iruntime "$work/stage2.c" -o "$work/stage2"
"$work/stage2" bootstrap/selfhost.z "$work/stage3.c"
cmp "$work/stage2.c" "$work/stage3.c"
clang -std=c11 -D_DEFAULT_SOURCE -Wno-parentheses-equality -O2 -Iruntime "$work/stage3.c" -o "$work/stage3"
"$work/stage3" bootstrap/selfhost.z "$work/stage4.c"
cmp "$work/stage3.c" "$work/stage4.c"

for input in tests/bootstrap_executable.z tests/valid_structs.z tests/valid_struct_return.z \
    tests/valid_recursive_termination.z tests/valid_mutual_recursion.z tests/valid_composed_loops.z; do
    ./zc "$input" -o "$work/reference" --json > "$work/reference.json"
    grep -q '"status": "proven"' "$work/reference.json"
    "$work/stage3" "$input" "$work/generated.c"
    clang -std=c11 -D_DEFAULT_SOURCE -Wno-parentheses-equality -O2 -Iruntime "$work/generated.c" -o "$work/generated"
    reference_status=0
    generated_status=0
    "$work/reference" > "$work/reference.out" || reference_status=$?
    "$work/generated" > "$work/generated.out" || generated_status=$?
    test "$reference_status" -eq "$generated_status"
    cmp "$work/reference.out" "$work/generated.out"
done
for input in tests/fail_*.z; do
    if "$work/stage3" "$input" "$work/rejected.c" > "$work/rejected.log"; then
        echo "Self-hosted compiler accepted invalid input: $input" >&2
        exit 1
    fi
done
Z_SELFHOST="$work/stage3" python3 tests/verify_hardening.py CompilerHardening.test_selfhost_rejections
echo "Self-hosting verified through stage 4."
