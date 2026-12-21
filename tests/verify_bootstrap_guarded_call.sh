#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
bootstrap=${ZBOOTSTRAP:-./zbootstrap}
tmp=$(mktemp -d "${TMPDIR:-/tmp}/z-guarded-call.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

./zc tests/valid_bootstrap_guarded_call.z --verify-only --json > "$tmp/proof.json"
grep -q '"status": "proven"' "$tmp/proof.json"
"$bootstrap" tests/valid_bootstrap_guarded_call.z "$tmp/generated.c"
cat > "$tmp/harness.c" <<'C'
#define main z_fixture_main
#include "generated.c"
#undef main
int main(void) {
    int64_t data[2] = {0};
    if (z_checked(data, 2, 2, 1) != 42) return 1;
    if (z_checked(data, 2, 2, 2) != 0) return 2;
    if (z_checked(data, 2, 3, 0) != 0) return 3;
    if (z_checked(data, 2, 2, -1) != 0) return 4;
    return 0;
}
C
clang -std=c11 -Iruntime "$tmp/harness.c" -o "$tmp/harness"
"$tmp/harness"

sed 's/pos >= count:/pos > count:/; s/pos < count:/pos <= count:/' tests/valid_bootstrap_guarded_call.z > "$tmp/off_by_one.z"
sed 's/count > len(source)/count < len(source)/' tests/valid_bootstrap_guarded_call.z > "$tmp/wrong_length.z"
cat > "$tmp/mixed.z" <<'Z'
@pure
def bounded(x: i64) -> i64:
    requires x >= 0
    return x

@pure
def unsafe(x: i64, y: i64) -> i64:
    if x >= 0 and y > 0 or y == 0:
        return bounded(x)
    return 0

def main() -> i64:
    return 42
Z
cat > "$tmp/changed.z" <<'Z'
@pure
def bounded(x: i64) -> i64:
    requires x >= 0
    return x

@pure
def unsafe(x: i64) -> i64:
    requires x >= 0
    x = -1
    return bounded(x)

def main() -> i64:
    return 42
Z
cat > "$tmp/wrong_branch.z" <<'Z'
@pure
def bounded(x: i64) -> i64:
    requires x >= 0
    return x

@pure
def unsafe(x: i64) -> i64:
    if x < 0:
        return bounded(x)
    return 0

def main() -> i64:
    return 42
Z
for input in "$tmp/off_by_one.z" "$tmp/wrong_length.z" "$tmp/mixed.z" "$tmp/changed.z" "$tmp/wrong_branch.z"; do
    if "$bootstrap" "$input" "$tmp/bad.c"; then
        echo "Bootstrap accepted an unproved call in $input" >&2
        exit 1
    fi
done
echo "Guarded call tests passed."
