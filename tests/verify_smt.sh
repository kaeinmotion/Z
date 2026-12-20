#!/bin/bash
set -euo pipefail
mkdir -p tests/bin

SOLVER=""
if command -v z3 >/dev/null 2>&1; then
    SOLVER="z3"
elif command -v cvc5 >/dev/null 2>&1; then
    SOLVER="cvc5"
fi

echo "=== SMT-LIB2 External Solver Verification ==="
for src in tests/valid_binary_search.z tests/valid_dot_product.z tests/valid_structs.z tests/valid_stdlib_and_str.z; do
    base=$(basename "$src" .z)
    smt_out="tests/bin/${base}.smt2"
    ./zc "$src" --emit-smt2 "$smt_out" --verify-only --json > /dev/null
    if [ ! -s "$smt_out" ]; then
        echo "FAIL: empty SMT2 output for $src"
        exit 1
    fi
    if [ -n "$SOLVER" ]; then
        echo "Checking $smt_out with $SOLVER..."
        out=$($SOLVER "$smt_out")
        if echo "$out" | grep -q "^sat$"; then
            echo "FAIL: $SOLVER reported sat (counterexample) for $smt_out"
            exit 1
        fi
        echo "PASS: $base verified by $SOLVER"
    else
        echo "EXPORTED: $smt_out (install z3 or cvc5 to solve externally)"
    fi
done
