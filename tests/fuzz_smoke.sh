#!/bin/bash
set -euo pipefail
mkdir -p tests/bin/fuzz

check_no_crash() {
    local name="$1"
    local file="$2"
    set +e
    ./zc "$file" --verify-only --json > /dev/null 2>&1
    local rc=$?
    set -e
    if [ "$rc" -ge 126 ]; then
        echo "FAIL: zc crashed (rc=$rc) on $name"
        exit 1
    fi
    echo "PASS: $name (rc=$rc)"
}

check_reject() {
    local name="$1"
    local file="$2"
    set +e
    ./zc "$file" --verify-only --json > /dev/null 2>&1
    local rc=$?
    set -e
    if [ "$rc" -ne 1 ]; then
        echo "FAIL: expected clean rejection (rc=1) on $name, got rc=$rc"
        exit 1
    fi
    echo "PASS: $name cleanly rejected (rc=1)"
}

echo "=== Running Compiler Crash-Safety Stress Tests ==="
: > tests/bin/fuzz/empty.z
check_no_crash "empty_file" tests/bin/fuzz/empty.z

printf "def (\n" > tests/bin/fuzz/trunc.z
check_reject "truncated_def" tests/bin/fuzz/trunc.z

printf "def f() -> i64:\n    return 999999999999999999999999999999999\n" > tests/bin/fuzz/huge_int.z
check_reject "huge_int" tests/bin/fuzz/huge_int.z

printf "def f(x: i64) -> i64:\n    return (((((((((((((((((((x)))))))))))))))))))\n" > tests/bin/fuzz/deep_paren.z
check_no_crash "deep_paren" tests/bin/fuzz/deep_paren.z

printf "def f() -> i64:\n    \x01\x02\xff\xfe\n" > tests/bin/fuzz/garbage.z
check_reject "binary_garbage" tests/bin/fuzz/garbage.z

printf "def f(a: i64) -> i64:\n    if a > 0:\n        if a > 1:\n            if a > 2:\n                return 3\n" > tests/bin/fuzz/nested_if.z
check_reject "nested_if_missing_ret" tests/bin/fuzz/nested_if.z

printf "struct S:\n    a: S\n" > tests/bin/fuzz/self_struct.z
check_reject "self_struct" tests/bin/fuzz/self_struct.z

echo "All 7 crash-safety stress tests passed!"
