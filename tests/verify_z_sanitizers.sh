#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-sanitizers.XXXXXX")
trap 'rm -rf "$work"' EXIT
for source in tests/valid_modulo_bounds.z tests/valid_decreases_first.z tests/valid_dot_product.z \
    tests/valid_runtime_file_slots.z benchmarks/agent-study/attempt-1/z/*.z; do
    ./zbootstrap "$source" "$work/program.c"
    clang -std=c11 -D_DEFAULT_SOURCE -Wno-parentheses-equality -O2 -Iruntime \
        "$work/program.c" runtime/z_host.c -o "$work/optimized"
    clang -std=c11 -D_DEFAULT_SOURCE -Wno-parentheses-equality -O1 -g \
        -fsanitize=address,undefined -fno-omit-frame-pointer -Iruntime \
        "$work/program.c" runtime/z_host.c -o "$work/sanitized"
    "$work/optimized" > "$work/expected"
    UBSAN_OPTIONS=halt_on_error=1 "$work/sanitized" > "$work/actual"
    cmp "$work/expected" "$work/actual"
done
echo "Z generated programs passed sanitizer and output checks"
