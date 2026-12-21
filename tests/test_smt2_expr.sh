#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/z-smt2-expr.XXXXXX")
output="/tmp/z-smt2-expr-output.$$"
trap 'rm -rf "$tmp"; rm -f "$output"' EXIT HUP INT TERM
cd "$root"

./zc tests/smt2_expr_harness.z -o "$tmp/smt2-expr" --json > "$tmp/compile.json"
grep -q '"status": "proven"' "$tmp/compile.json"

check_expr() {
    name=$1
    expression=$2
    expected=$3
    printf '%s\n' "$expression" > "$tmp/$name.zsrc"
    "$tmp/smt2-expr" "$tmp/$name.zsrc" "$output"
    printf '%s' "$expected" > "$tmp/$name.expected"
    cmp "$tmp/$name.expected" "$output"
}

check_expr precedence 'a + b * c' '(+ a (* b c))'
check_expr subtraction_associativity 'a - b - c' '(- (- a b) c)'
check_expr unary_exclusion '-a + b' '(+ (- a) b)'
check_expr grouped_precedence '(a + b) * c' '(* (+ a b) c)'
check_expr logical_precedence 'a or b and c' '(or a (and b c))'
check_expr logical_associativity 'a and b or c' '(or (and a b) c)'
check_expr not_is_unary 'not a and b' '(and (not a) b)'
check_expr equality 'a == b' '(= a b)'
check_expr less_equal 'a <= b' '(<= a b)'
check_expr not_equal 'a != b' '(distinct a b)'
check_expr division_modulo 'a / b % c' '(mod (div a b) c)'
check_expr boolean_literal 'a == True' '(= a true)'
check_expr numeric_literals '12 + 4' '(+ 12 4)'
check_expr unary_negative '-2' '(- 2)'
check_expr unary_positive '+a' 'a'
check_expr chained_unary_positive '++a' 'a'
check_expr binary_unary_positive 'a + +b' '(+ a b)'
check_expr array_index 'values[i]' '(select values i)'
check_expr array_index_expression 'values[i + 1]' '(select values (+ i 1))'
check_expr chained_array_index 'matrix[i][j]' '(select (select matrix i) j)'
check_expr nested_array_index 'matrix[indexes[i]]' '(select matrix (select indexes i))'
check_expr struct_field 'point.x' 'point__x'
check_expr field_before_index 'point.values[i]' '(select point__values i)'
check_expr field_after_index 'points[i].value' '(select points i)__value'
check_expr mixed_field_index_chain 'points[i].coords[j]' '(select (select points i)__coords j)'
check_expr slice_length 'len(values)' 'values__len'
check_expr single_argument_call 'clamp(value)' '(clamp value)'
check_expr multiple_argument_call 'clamp(value, limit + 1)' '(clamp value (+ limit 1))'
check_expr zero_argument_call 'ready()' '(ready)'
check_expr nested_call 'clamp(value, nested(other + 1))' '(clamp value (nested (+ other 1)))'
check_expr decimal_literal '12.5 + 1.25' '(+ 12.5 1.25)'
check_expr negative_decimal '-2.5' '(- 2.5)'

for expression in '(a + b' 'a +' 'clamp(value, nested(other]' 'len(a + 1)' '"(a + b) or c"'; do
    printf '%s\n' "$expression" > "$tmp/unsupported.zsrc"
    if "$tmp/smt2-expr" "$tmp/unsupported.zsrc" "$output"; then
        printf 'unsupported expression was accepted: %s\n' "$expression" >&2
        exit 1
    fi
done

printf 'SMT expression split checks passed\n'
