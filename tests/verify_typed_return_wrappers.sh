#!/bin/bash
set -euo pipefail
work=$(mktemp -d "${TMPDIR:-/tmp}/z-typed-return-wrappers.XXXXXX")
trap 'rm -rf "$work"' EXIT
./zc tests/valid_bootstrap_typed_return_wrappers.z -o "$work/generator" --json > "$work/generator.json"
grep -q '"status": "proven"' "$work/generator.json"
test "$("$work/generator" "$work/candidate.c")" = true
./zc tests/typed_return_reference.z -o "$work/reference" --emit-c "$work/reference.c" --json > "$work/reference.json"
grep -q '"status": "proven"' "$work/reference.json"
clang -std=c11 -fsanitize=address,undefined -fno-omit-frame-pointer -Wno-parentheses-equality -D_DEFAULT_SOURCE -Iruntime \
    -Dmain=z_reference_main -Dz_parse_return_literal_from=z_ref_return_literal_from \
    -Dz_parse_return_literal=z_ref_return_literal -c "$work/reference.c" -o "$work/reference.o"
clang -std=c11 -fsanitize=address,undefined -fno-omit-frame-pointer -D_DEFAULT_SOURCE -Iruntime -c "$work/candidate.c" -o "$work/candidate.o"
clang -std=c11 -fsanitize=address,undefined -fno-omit-frame-pointer -D_DEFAULT_SOURCE tests/typed_return_wrappers_differential.c \
    "$work/reference.o" "$work/candidate.o" -o "$work/differential"
"$work/differential"
