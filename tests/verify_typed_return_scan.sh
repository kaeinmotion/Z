#!/bin/bash
set -euo pipefail

work=$(mktemp -d "${TMPDIR:-/tmp}/z-typed-return.XXXXXX")
trap 'rm -rf "$work"' EXIT

./zc tests/valid_bootstrap_typed_return_scan.z -o "$work/generator" --json > "$work/generator.json"
grep -q '"status": "proven"' "$work/generator.json"
test "$("$work/generator" "$work/candidate.c")" = true
./zc tests/typed_return_reference.z -o "$work/reference" --emit-c "$work/reference.c" --json > "$work/reference.json"
grep -q '"status": "proven"' "$work/reference.json"

clang -std=c11 -Wno-parentheses-equality -D_DEFAULT_SOURCE -Iruntime -Dmain=z_typed_return_reference_main -c "$work/reference.c" -o "$work/reference.o"
clang -std=c11 -D_DEFAULT_SOURCE -Iruntime -Dz_parse_return_literal_between=z_typed_return_candidate -c "$work/candidate.c" -o "$work/candidate.o"
clang -std=c11 -D_DEFAULT_SOURCE -Iruntime tests/typed_return_differential.c "$work/reference.o" "$work/candidate.o" -o "$work/differential"
"$work/differential"
