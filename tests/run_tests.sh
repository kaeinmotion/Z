#!/bin/bash
set -euo pipefail
mkdir -p tests/bin

echo "=== Running Positive Verification & Execution Tests ==="
./zc tests/valid_binary_search.z -o tests/bin/bsearch --json > tests/bin/bsearch.json
OUT=$(./tests/bin/bsearch)
if [ "$OUT" != "42" ]; then
    echo "FAIL: binary_search output was '$OUT', expected '42'"
    exit 1
fi
echo "PASS: valid_binary_search (output=$OUT)"

./zc tests/valid_dot_product.z -o tests/bin/dot --json > tests/bin/dot.json
OUT=$(./tests/bin/dot)
if [ "$OUT" != "90" ]; then
    echo "FAIL: dot_product output was '$OUT', expected '90'"
    exit 1
fi
echo "PASS: valid_dot_product (output=$OUT)"

./zc tests/valid_structs.z -o tests/bin/structs --json > tests/bin/structs.json
OUT=$(./tests/bin/structs)
if [ "$OUT" != "23" ]; then
    echo "FAIL: valid_structs output was '$OUT', expected '23'"
    exit 1
fi
echo "PASS: valid_structs (output=$OUT)"

./zc tests/valid_structs.z --ast-json > tests/bin/structs_ast.json
if ! grep -q '"Vec2"' tests/bin/structs_ast.json; then
    echo "FAIL: --ast-json missing Vec2"
    exit 1
fi
echo "PASS: --ast-json canonical AST dump"

./zc tests/valid_stdlib_and_str.z -o tests/bin/stdlib_str --json > tests/bin/stdlib_str.json
OUT=$(./tests/bin/stdlib_str | tr '\n' ' ')
if [ "$OUT" != "z-stdlib-ok 42 " ]; then
    echo "FAIL: valid_stdlib_and_str output was '$OUT', expected 'z-stdlib-ok 42 '"
    exit 1
fi
echo "PASS: valid_stdlib_and_str (imports + stdlib/math.z + str)"

echo "=== Running Negative Proof Rejection Tests ==="
for f in tests/fail_oob.z tests/fail_divzero.z tests/fail_overflow.z \
         tests/fail_uaf.z tests/fail_double_free.z tests/fail_leak.z \
         tests/fail_alias.z tests/fail_missing_return.z \
         tests/fail_free_borrowed.z tests/fail_precond.z tests/fail_postcond.z \
         tests/fail_pure.z tests/fail_tab.z tests/fail_term.z tests/fail_import_cycle.z; do
    if ./zc "$f" --verify-only --json > /dev/null 2>&1; then
        echo "FAIL: $f should have been rejected by the prover!"
        exit 1
    else
        echo "PASS: $f correctly rejected by prover"
    fi
done

echo "All 20 tests passed!"
