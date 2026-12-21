#!/bin/sh
set -eu
work=$(mktemp -d "${TMPDIR:-/tmp}/z-struct-test.XXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM
bootstrap=${ZBOOTSTRAP:-./zbootstrap}
for name in valid_struct_return valid_structs; do
    ./zc "tests/$name.z" -o "$work/original" --json > "$work/original.json"
    "$bootstrap" "tests/$name.z" "$work/generated.c"
    clang -std=c11 -Wall -Wextra -Werror "$work/generated.c" -o "$work/generated"
    clang -std=c11 -O1 -g -fsanitize=address,undefined -fno-omit-frame-pointer \
        "$work/generated.c" -o "$work/sanitized"
    "$work/original" > "$work/expected"
    "$work/generated" > "$work/actual"
    cmp "$work/expected" "$work/actual"
    "$work/sanitized" > "$work/actual"
    cmp "$work/expected" "$work/actual"
done
reject() {
    if "$bootstrap" "$work/invalid.z" "$work/rejected.c"; then
        echo "Unexpected acceptance: $1" >&2
        exit 1
    fi
    if [ -s "$work/rejected.c" ]; then
        echo "Partial output on rejection: $1" >&2
        exit 1
    fi
}
cat > "$work/invalid.z" <<'SRC'
struct P:
    x: i64
def main() -> i64:
    p: P = P(1.0)
    return 0
SRC
reject 'constructor type'
cat > "$work/invalid.z" <<'SRC'
struct P:
    x: i64
def main() -> i64:
    p: P = P(1)
    print(p.missing)
    return 0
SRC
reject 'unknown field'
cat > "$work/invalid.z" <<'SRC'
struct P:
    x: i64
    x: i64
def main() -> i64:
    return 0
SRC
reject 'duplicate field'
cat > "$work/invalid.z" <<'SRC'
struct P:
    x: i64
@pure
def f(p: P) -> i64:
    return f(p)
def main() -> i64:
    return 0
SRC
reject 'recursive call'
cat > "$work/invalid.z" <<'SRC'
struct P:
    x: i64
@pure
def f(p: P) -> i64:
    print(p.x)
    return p.x
def main() -> i64:
    return 0
SRC
reject 'impure body'
cat > "$work/invalid.z" <<'SRC'
struct P:
    x: i64
def main() -> i64:
    p: P = P(1)
    p.x = 1.0
    return 0
SRC
reject 'field type'
cat > "$work/invalid.z" <<'SRC'
struct P:
    x: i64
def main() -> i64:
    p: P = P(1)
    print(p.x + 1)
    return 0
SRC
reject 'unproved integer arithmetic'
cat > "$work/invalid.z" <<'SRC'
struct P:
    x: i64
def main() -> i64:
    p: P = P(1)
    1 = 2
    return 0
SRC
reject 'non-lvalue'
echo 'Struct program checks passed'
