#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-compiler-san.XXXXXX")
trap 'rm -rf "$work"' EXIT
clang -std=c11 -D_DEFAULT_SOURCE -O1 -g -fsanitize=address,undefined \
    -fno-omit-frame-pointer -Isrc src/main.c src/lexer.c src/parser.c \
    src/typecheck.c src/prover.c src/codegen.c src/smt2.c runtime/z_host.c -o "$work/zc"
python3 tests/fuzz_compiler.py "$work/zc"
