#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/z-core-selfhost.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
cd "$root"

./zc bootstrap/core_compiler.z -o "$tmp/stage1" --json > "$tmp/stage1.json"
grep -q '"status": "proven"' "$tmp/stage1.json"
"$tmp/stage1" bootstrap/core_compiler.z "$tmp/stage2.c"
clang -std=c11 -O2 -Iruntime "$tmp/stage2.c" -o "$tmp/stage2"
"$tmp/stage2" bootstrap/core_compiler.z "$tmp/stage3.c"
clang -std=c11 -O2 -Iruntime "$tmp/stage3.c" -o "$tmp/stage3"
"$tmp/stage3" bootstrap/core_compiler.z "$tmp/stage4.c"
cmp "$tmp/stage2.c" "$tmp/stage3.c"
cmp "$tmp/stage3.c" "$tmp/stage4.c"

./zc tests/core_selfhost_sample.z --verify-only --json > "$tmp/sample.json"
grep -q '"status": "proven"' "$tmp/sample.json"
"$tmp/stage2" tests/core_selfhost_sample.z "$tmp/sample2.c"
"$tmp/stage3" tests/core_selfhost_sample.z "$tmp/sample3.c"
cmp "$tmp/sample2.c" "$tmp/sample3.c"
clang -std=c11 -O2 -Iruntime "$tmp/sample3.c" -o "$tmp/sample"
status=0
"$tmp/sample" || status=$?
test "$status" -eq 42

./zc tests/core_selfhost_functions.z --verify-only --json > "$tmp/functions.json"
grep -q '"status": "proven"' "$tmp/functions.json"
"$tmp/stage2" tests/core_selfhost_functions.z "$tmp/functions2.c"
"$tmp/stage3" tests/core_selfhost_functions.z "$tmp/functions3.c"
cmp "$tmp/functions2.c" "$tmp/functions3.c"
clang -std=c11 -O2 -Iruntime "$tmp/functions3.c" -o "$tmp/functions"
status=0
"$tmp/functions" || status=$?
test "$status" -eq 42

./zc tests/core_selfhost_slices.z --verify-only --json > "$tmp/slices.json"
grep -q '"status": "proven"' "$tmp/slices.json"
"$tmp/stage2" tests/core_selfhost_slices.z "$tmp/slices2.c"
"$tmp/stage3" tests/core_selfhost_slices.z "$tmp/slices3.c"
cmp "$tmp/slices2.c" "$tmp/slices3.c"
clang -std=c11 -O2 -Iruntime "$tmp/slices3.c" -o "$tmp/slices"
status=0
"$tmp/slices" || status=$?
test "$status" -eq 42

# An unchecked input must still trap before an out-of-bounds access.
"$tmp/stage2" tests/core_selfhost_bounds.z "$tmp/bounds.c"
grep -q 'z_core_index(items_len, 1)' "$tmp/bounds.c"
clang -std=c11 -O2 -Iruntime "$tmp/bounds.c" -o "$tmp/bounds"
(
    ulimit -c 0
    if "$tmp/bounds" 2>/dev/null; then
        echo "Core compiler failed to guard an out-of-bounds access" >&2
        exit 1
    fi
)
if "$tmp/stage2" tests/core_selfhost_alloc_unsupported.z "$tmp/alloc.c"; then
    echo "Core compiler accepted an unsupported allocation size" >&2
    exit 1
fi

cat > "$tmp/boolean.z" <<'EOF'
def check(a: bool, b: bool) -> bool:
    return not a and not (b == True) or not (a and b)

def main() -> i64:
    if check(True, True):
        return 0
    else:
        if check(False, True) and not (False == True):
            return 42
        else:
            return 0
EOF
./zc "$tmp/boolean.z" --verify-only --json > "$tmp/boolean.json"
grep -q '"status": "proven"' "$tmp/boolean.json"
"$tmp/stage2" "$tmp/boolean.z" "$tmp/boolean.c"
"$tmp/stage3" "$tmp/boolean.z" "$tmp/boolean3.c"
cmp "$tmp/boolean.c" "$tmp/boolean3.c"
clang -std=c11 -O2 -Iruntime "$tmp/boolean.c" -o "$tmp/boolean"
status=0
"$tmp/boolean" || status=$?
test "$status" -eq 42

# Reject unsupported types and operators instead of silently miscompiling them.
cat > "$tmp/bad_type.z" <<'EOF'
def identity(value: f64) -> f64:
    return value

def main() -> i64:
    return 0
EOF
cat > "$tmp/bad_operator.z" <<'EOF'
def invert(flag: bool) -> bool:
    return not flag == True

def main() -> i64:
    return 0
EOF
cat > "$tmp/malformed_not.z" <<'EOF'
def main() -> i64:
    return not
EOF
for operand in 'not' 'not ()' 'not (True'; do
    printf 'def main() -> i64:\n    return %s\n' "$operand" > "$tmp/malformed_not.z"
    if "$tmp/stage2" "$tmp/malformed_not.z" "$tmp/bad.c"; then
        echo "Core compiler accepted malformed not operand: $operand" >&2
        exit 1
    fi
done
for input in "$tmp/bad_type.z" "$tmp/bad_operator.z"; do
    ./zc "$input" --verify-only --json > "$tmp/valid.json"
    grep -q '"status": "proven"' "$tmp/valid.json"
    if "$tmp/stage2" "$input" "$tmp/bad.c"; then
        echo "Core compiler accepted unsupported syntax in $input" >&2
        exit 1
    fi
done

cat > "$tmp/bad_slice.z" <<'EOF'
def read(values: slice[f64]) -> i64:
    return 0

def main() -> i64:
    return 0
EOF
cat > "$tmp/bad_local.z" <<'EOF'
def main() -> i64:
    values: slice[i64] = alloc_i64(1)
    return 0
EOF
cat > "$tmp/bad_alloc.z" <<'EOF'
def main() -> i64:
    values: mut slice[i64] = alloc_i64(1) + 2
    free_slice(values)
    return 0
EOF
for input in "$tmp/bad_slice.z" "$tmp/bad_local.z" "$tmp/bad_alloc.z"; do
    if "$tmp/stage2" "$input" "$tmp/bad.c"; then
        echo "Core compiler accepted unsupported slice syntax in $input" >&2
        exit 1
    fi
done

# The C adapter rejects incompatible argument types, including read-only slices
# passed to a function that requires a mutable slice.
cat > "$tmp/bad_call.z" <<'EOF'
def mutate(values: mut slice[i64]) -> void:
    return

def read(values: slice[i64]) -> void:
    mutate(values)
    return

def main() -> i64:
    return 0
EOF
"$tmp/stage2" "$tmp/bad_call.z" "$tmp/bad_call.c"
if clang -std=c11 -O2 -Iruntime "$tmp/bad_call.c" -o "$tmp/bad_call" 2>/dev/null; then
    echo "C adapter accepted a read-only slice as mutable" >&2
    exit 1
fi
cat > "$tmp/bad_size.z" <<'EOF'
def main() -> i64:
    size: bool = True
    values: mut slice[i64] = alloc_i64(size)
    free_slice(values)
    return 0
EOF
"$tmp/stage2" "$tmp/bad_size.z" "$tmp/bad_size.c"
if clang -std=c11 -O2 -Iruntime "$tmp/bad_size.c" -o "$tmp/bad_size" 2>/dev/null; then
    echo "C adapter accepted a boolean allocation size" >&2
    exit 1
fi

cat > "$tmp/bad_scalar_call.z" <<'EOF'
def identity(value: i64) -> i64:
    return value

def main() -> i64:
    return identity(True)
EOF
cat > "$tmp/bad_scalar_local.z" <<'EOF'
def main() -> i64:
    value: i64 = True
    return value
EOF
for input in "$tmp/bad_scalar_call.z" "$tmp/bad_scalar_local.z"; do
    "$tmp/stage2" "$input" "$tmp/bad.c"
    if clang -std=c11 -O2 -Iruntime "$tmp/bad.c" -o "$tmp/bad" 2>/dev/null; then
        echo "C adapter accepted a boolean as i64 in $input" >&2
        exit 1
    fi
done

# Ownership failures must be rejected before emitting C.
cat > "$tmp/leak.z" <<'EOF'
def main() -> i64:
    values: mut slice[i64] = alloc_i64(1)
    return 0
EOF
cat > "$tmp/double_free.z" <<'EOF'
def main() -> i64:
    values: mut slice[i64] = alloc_i64(1)
    free_slice(values)
    free_slice(values)
    return 0
EOF
cat > "$tmp/borrowed_free.z" <<'EOF'
def release(values: mut slice[i64]) -> void:
    free_slice(values)
    return

def main() -> i64:
    return 0
EOF
cat > "$tmp/alias.z" <<'EOF'
def mutate(left: mut slice[i64], right: slice[i64]) -> void:
    return

def main() -> i64:
    values: mut slice[i64] = alloc_i64(1)
    mutate(values, values)
    free_slice(values)
    return 0
EOF
cat > "$tmp/branch_leak.z" <<'EOF'
def main() -> i64:
    values: mut slice[i64] = alloc_i64(1)
    if True:
        return 0
    free_slice(values)
    return 0
EOF
cat > "$tmp/use_after_free.z" <<'EOF'
def main() -> i64:
    values: mut slice[i64] = alloc_i64(1)
    free_slice(values)
    return values[0]
EOF
for input in "$tmp/leak.z" "$tmp/double_free.z" "$tmp/borrowed_free.z" "$tmp/alias.z" "$tmp/branch_leak.z" "$tmp/use_after_free.z"; do
    if "$tmp/stage2" "$input" "$tmp/bad.c" || "$tmp/stage3" "$input" "$tmp/bad.c"; then
        echo "Core compiler accepted an ownership violation in $input" >&2
        exit 1
    fi
done
cat > "$tmp/cleanup.z" <<'EOF'
def main() -> i64:
    values: mut slice[i64] = alloc_i64(1)
    if True:
        free_slice(values)
        return 42
    free_slice(values)
    return 0
EOF
./zc "$tmp/cleanup.z" --verify-only --json > "$tmp/cleanup.json"
grep -q '"status": "proven"' "$tmp/cleanup.json"
"$tmp/stage2" "$tmp/cleanup.z" "$tmp/cleanup.c"
clang -std=c11 -O2 -Iruntime "$tmp/cleanup.c" -o "$tmp/cleanup"
status=0
"$tmp/cleanup" || status=$?
test "$status" -eq 42

# Both branches release the same allocation, so their states can merge.
cat > "$tmp/join.z" <<'EOF'
def main() -> i64:
    values: mut slice[i64] = alloc_i64(1)
    condition: bool = True
    if condition:
        free_slice(values)
    else:
        free_slice(values)
    return 42
EOF
./zc "$tmp/join.z" --verify-only --json > "$tmp/join.json"
grep -q '"status": "proven"' "$tmp/join.json"
"$tmp/stage2" "$tmp/join.z" "$tmp/join.c"
"$tmp/stage3" "$tmp/join.z" "$tmp/join3.c"
cmp "$tmp/join.c" "$tmp/join3.c"
clang -std=c11 -O2 -Iruntime "$tmp/join.c" -o "$tmp/join"
status=0
"$tmp/join" || status=$?
test "$status" -eq 42

cat > "$tmp/mismatch.z" <<'EOF'
def main() -> i64:
    values: mut slice[i64] = alloc_i64(1)
    condition: bool = True
    if condition:
        free_slice(values)
    else:
        condition = False
    return 0
EOF
cat > "$tmp/implicit_else.z" <<'EOF'
def main() -> i64:
    values: mut slice[i64] = alloc_i64(1)
    if True:
        free_slice(values)
    return 0
EOF
cat > "$tmp/join_uaf.z" <<'EOF'
def main() -> i64:
    values: mut slice[i64] = alloc_i64(1)
    if True:
        free_slice(values)
    else:
        free_slice(values)
    return values[0]
EOF
for input in "$tmp/mismatch.z" "$tmp/implicit_else.z" "$tmp/join_uaf.z"; do
    if "$tmp/stage2" "$input" "$tmp/bad.c" || "$tmp/stage3" "$input" "$tmp/bad.c"; then
        echo "Core compiler accepted an invalid ownership join in $input" >&2
        exit 1
    fi
done

# Range bounds are evaluated once before iteration.
cat > "$tmp/range.z" <<'EOF'
def main() -> i64:
    start: i64 = 0
    end: i64 = 3
    result: i64 = 0
    for long_index in range(start, end):
        if long_index == 2:
            result = 42
        end = 0
    for index in range(end):
        result = 0
    return result
EOF
./zc "$tmp/range.z" --verify-only --json > "$tmp/range.json"
grep -q '"status": "proven"' "$tmp/range.json"
"$tmp/stage2" "$tmp/range.z" "$tmp/range.c"
"$tmp/stage3" "$tmp/range.z" "$tmp/range3.c"
cmp "$tmp/range.c" "$tmp/range3.c"
clang -std=c11 -O2 -Iruntime "$tmp/range.c" -o "$tmp/range"
status=0
"$tmp/range" || status=$?
test "$status" -eq 42

cat > "$tmp/range_expression.z" <<'EOF'
def main() -> i64:
    for index in range(0, 1 + 2):
        return 42
    return 0
EOF
cat > "$tmp/range_reserved.z" <<'EOF'
def main() -> i64:
    z_core_range_end: i64 = 3
    for index in range(z_core_range_end):
        return 42
    return 0
EOF
for input in "$tmp/range_expression.z" "$tmp/range_reserved.z"; do
    if "$tmp/stage2" "$input" "$tmp/bad.c"; then
        echo "Core compiler accepted an unsupported range in $input" >&2
        exit 1
    fi
done
cat > "$tmp/range_bool.z" <<'EOF'
def main() -> i64:
    for index in range(True):
        return 42
    return 0
EOF
"$tmp/stage2" "$tmp/range_bool.z" "$tmp/range_bool.c"
if clang -std=c11 -O2 -Iruntime "$tmp/range_bool.c" -o "$tmp/range_bool" 2>/dev/null; then
    echo "C adapter accepted a boolean range bound" >&2
    exit 1
fi

cp tests/core_selfhost_sample.z "$tmp/input.z"
ln "$tmp/input.z" "$tmp/hardlink.z"
if "$tmp/stage2" "$tmp/input.z" "$tmp/hardlink.z"; then
    echo "Core compiler accepted an output hardlink to its input" >&2
    exit 1
fi
cmp tests/core_selfhost_sample.z "$tmp/input.z"
if "$tmp/stage2" tests/core_selfhost_unsupported.z "$tmp/unsupported.c"; then
    echo "Core compiler accepted an unsupported postcondition" >&2
    exit 1
fi
echo "Core compiler stage 2, 3 and 4 match; generated sample returns 42."
