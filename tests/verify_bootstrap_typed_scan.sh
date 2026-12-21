#!/bin/sh
set -eu
mkdir -p tests/bin
work=$(mktemp -d "${TMPDIR:-/tmp}/z-typed-scan.XXXXXX")
trap 'rm -rf "$work"' EXIT
./zc tests/valid_bootstrap_typed_scan.z -o "$work/fixture" --json
"$work/fixture"
./zc tests/invalid_bootstrap_typed_scan_mutations.z -o "$work/mutations" --json
"$work/mutations"
./zc bootstrap/parser.z --emit-c "$work/reference.c" --json
clang -std=c11 -D_DEFAULT_SOURCE -Iruntime -Wno-parentheses-equality \
    -Dz_parse_signature=z_parse_signature_ref \
    -Dz_parse_function_header=z_parse_function_header_ref \
    -c "$work/reference.c" -o "$work/reference.o"
for part in signature wrapper; do
    clang -std=c11 -D_DEFAULT_SOURCE -Iruntime \
        -include tests/bootstrap_typed_scan_proto.h -Wall -Wextra -Werror -Wno-unused-parameter \
        -c "tests/bin/typed-scan-$part.c" -o "$work/$part.o"
    clang -std=c11 -D_DEFAULT_SOURCE -Iruntime \
        "tests/bootstrap_typed_scan_${part}_harness.c" "$work/$part.o" "$work/reference.o" -o "$work/$part"
    "$work/$part"
done
