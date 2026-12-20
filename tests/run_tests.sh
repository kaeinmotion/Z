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

./zc tests/valid_recursive_termination.z -o tests/bin/recursive_term --json > tests/bin/recursive_term.json
OUT=$(./tests/bin/recursive_term)
if [ "$OUT" != "0" ]; then
    echo "FAIL: valid_recursive_termination output was '$OUT', expected '0'"
    exit 1
fi
echo "PASS: valid_recursive_termination (output=$OUT)"

./zc tests/valid_mutual_recursion.z -o tests/bin/mutual_recursion --json > tests/bin/mutual_recursion.json
OUT=$(./tests/bin/mutual_recursion)
if [ "$OUT" != "true" ]; then
    echo "FAIL: valid_mutual_recursion output was '$OUT', expected 'true'"
    exit 1
fi
echo "PASS: valid_mutual_recursion (output=$OUT)"

./zc tests/valid_struct_return.z -o tests/bin/struct_return --json > tests/bin/struct_return.json
OUT=$(./tests/bin/struct_return)
if [ "$OUT" != "20" ]; then
    echo "FAIL: valid_struct_return output was '$OUT', expected '20'"
    exit 1
fi
echo "PASS: valid_struct_return (output=$OUT)"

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

./zc tests/valid_file_io.z -o tests/bin/file_io --json > tests/bin/file_io.json
OUT=$(./tests/bin/file_io | tr '\n' ' ')
if [ "$OUT" != "90 122 52 50 32 55 10 -1 -1 " ]; then
    echo "FAIL: valid_file_io output was '$OUT', expected '90 122 52 50 32 55 10 -1 -1 '"
    exit 1
fi
echo "PASS: valid_file_io (output=$OUT)"

./zc tests/valid_file_output.z -o tests/bin/file_output --json > tests/bin/file_output.json
OUT=$(./tests/bin/file_output | tr '\n' ' ')
if [ "$OUT" != "true true " ]; then
    echo "FAIL: valid_file_output output was '$OUT', expected 'true true '"
    exit 1
fi
if [ "$(cat tests/bin/file_output.txt)" != "z" ]; then
    echo "FAIL: valid_file_output did not write expected bytes"
    exit 1
fi
echo "PASS: valid_file_output (output=$OUT)"

./zc tests/valid_bootstrap_io.z -o tests/bin/bootstrap_io --json > tests/bin/bootstrap_io.json
OUT=$(./tests/bin/bootstrap_io | tr '\n' ' ')
if [ "$OUT" != "7 90 122 " ]; then
    echo "FAIL: valid_bootstrap_io output was '$OUT', expected '7 90 122 '"
    exit 1
fi
echo "PASS: valid_bootstrap_io (output=$OUT)"

./zc tests/valid_bootstrap_lexer.z -o tests/bin/bootstrap_lexer --json > tests/bin/bootstrap_lexer.json
OUT=$(./tests/bin/bootstrap_lexer | tr '\n' ' ')
if [ "$OUT" != "7 1 -1 -1 -1 0 2 4 1 5 -1 " ]; then
    echo "FAIL: valid_bootstrap_lexer output was '$OUT', expected '7 1 -1 -1 -1 0 2 4 1 5 -1 '"
    exit 1
fi
echo "PASS: valid_bootstrap_lexer (output=$OUT)"

./zc tests/valid_bootstrap_parser.z -o tests/bin/bootstrap_parser --json > tests/bin/bootstrap_parser.json
OUT=$(./tests/bin/bootstrap_parser | tr '\n' ' ')
if [ "$OUT" != "11 true 15 3 2 45 3 19 4 25 3 30 5 37 3 " ]; then
    echo "FAIL: valid_bootstrap_parser output was '$OUT', expected '11 true 15 3 2 45 3 19 4 25 3 30 5 37 3 '"
    exit 1
fi
echo "PASS: valid_bootstrap_parser (output=$OUT)"

./zc tests/valid_bootstrap_emitter.z -o tests/bin/bootstrap_emitter --json > tests/bin/bootstrap_emitter.json
OUT=$(./tests/bin/bootstrap_emitter)
if [ "$OUT" != "true" ]; then
    echo "FAIL: valid_bootstrap_emitter output was '$OUT', expected 'true'"
    exit 1
fi
if [ "$(cat tests/bin/emitted-span-only.txt)" != "42 " ]; then
    echo "FAIL: valid_bootstrap_emitter did not write the requested source span"
    exit 1
fi
echo "PASS: valid_bootstrap_emitter (output=$OUT)"

./zc tests/valid_relational_precond.z -o tests/bin/relational_precond --json > tests/bin/relational_precond.json
OUT=$(./tests/bin/relational_precond)
if [ "$OUT" != "1" ]; then
    echo "FAIL: valid_relational_precond output was '$OUT', expected '1'"
    exit 1
fi
echo "PASS: valid_relational_precond (output=$OUT)"

echo "=== Running Negative Proof Rejection Tests ==="
for f in tests/fail_oob.z tests/fail_divzero.z tests/fail_overflow.z \
         tests/fail_uaf.z tests/fail_double_free.z tests/fail_leak.z \
         tests/fail_alias.z tests/fail_missing_return.z \
         tests/fail_free_borrowed.z tests/fail_precond.z tests/fail_postcond.z \
         tests/fail_pure.z tests/fail_tab.z tests/fail_term.z tests/fail_import_cycle.z \
         tests/fail_recursive_no_decreases.z tests/fail_recursive_no_progress.z \
         tests/fail_recursive_requires.z tests/fail_recursive_while_condition.z \
         tests/fail_recursive_while_invariant.z; do
    if ./zc "$f" --verify-only --json > /dev/null 2>&1; then
        echo "FAIL: $f should have been rejected by the prover!"
        exit 1
    else
        echo "PASS: $f correctly rejected by prover"
    fi
done

echo "All 34 tests passed!"
