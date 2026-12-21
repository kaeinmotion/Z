#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/z-expr-ast.XXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM
cd "$root"

./zc tests/expr_ast_harness.z -o "$work/expr-ast" --json > "$work/build.json"
grep -q '"status": "proven"' "$work/build.json"

valid() {
	expression=$1
	expectation=$2
	printf '%s' "$expression" > "$work/input.z"
	"$work/expr-ast" "$work/input.z" > "$work/output.txt"
	python3 - "$work/output.txt" "$expectation" <<'PY'
import sys

lines = [int(line) for line in open(sys.argv[1], encoding="utf-8")]
spec = sys.argv[2].split(";")
root = int(spec[0].split("=")[1])
assert lines[0] == root, (lines[0], root)
rows = [lines[1 + index * 6:1 + (index + 1) * 6] for index in range(root + 1)]
for item in spec[1:]:
	index, expected = item.split("=")
	op, left, right = map(int, expected.split(","))
	actual = rows[int(index)]
	assert actual[1:4] == [op, left, right], (index, actual, expected)
PY
}

invalid() {
	printf '%s' "$1" > "$work/input.z"
	"$work/expr-ast" "$work/input.z" > "$work/output.txt"
	test "$(cat "$work/output.txt")" = -1
}

valid 'a + b * c' '4=4;4=-1,0,3;3=-3,1,2'
valid 'a - b - c' '4=4;4=-2,2,3;2=-2,0,1'
valid '(a + b) * c' '4=4;4=-3,2,3;2=-1,0,1'
valid 'a and b or c' '4=4;4=-13,2,3;2=-12,0,1'
valid 'not a == b' '3=3;3=-14,-1,2;2=-10,0,1'
valid '-a * b' '3=3;3=-3,1,2;1=-15,-1,0'
valid '+a * b' '3=3;3=-3,1,2;1=-16,-1,0'
valid '++a' '2=2;2=-16,-1,1'
valid 'a // b' '2=2;2=-4,0,1'
valid 'a % b' '2=2;2=-5,0,1'
valid 'a < b' '2=2;2=-6,0,1'
valid 'a <= b' '2=2;2=-7,0,1'
valid 'a > b' '2=2;2=-8,0,1'
valid 'a >= b' '2=2;2=-9,0,1'
valid 'a == b' '2=2;2=-10,0,1'
valid 'a != b' '2=2;2=-11,0,1'
valid 'True or False' '2=2;2=-13,0,1'
invalid 'a +'
invalid '(a'
invalid 'a b'
invalid 'a * / b'
invalid 'a = b'

echo 'Z expression AST checks passed.'
