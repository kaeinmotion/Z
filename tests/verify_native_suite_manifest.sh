#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
suite=tools/native_test_suite.z
for source in tests/native_backend/*.z tests/native_backend/floats/*.z tests/native_backend/slices/*.z tests/fail_*.z tests/native_stdlib.z tests/native_sum_checked.z tests/native_sequence.z tests/native_runtime_policy.z runtime/checks.z; do
    [ -f "$source" ] || { echo "Missing fixture $source" >&2; exit 1; }
    count=$(grep -F -c "native_case(\"$source\")" "$suite" || :)
    [ "$count" -eq 1 ] || { echo "Expected one suite entry for $source" >&2; exit 1; }
done
count=$(grep -c 'if not native_case("' "$suite")
expected=0
for source in tests/native_backend/*.z tests/native_backend/floats/*.z tests/native_backend/slices/*.z tests/fail_*.z tests/native_stdlib.z tests/native_sum_checked.z tests/native_sequence.z tests/native_runtime_policy.z runtime/checks.z; do
    expected=$((expected + 1))
done
[ "$count" -eq "$expected" ] || { echo "Unexpected suite entries" >&2; exit 1; }
echo "Matched $count z acceptance test entries"
# Compare the embedded policy with its Z source using only POSIX tools.
awk '
    FNR == NR {
        q = sprintf("%c", 34)
        b = sprintf("%c", 92)
        for (i = 1; i <= length($0); i++) {
            c = substr($0, i, 1)
            if (c == b || c == q) encoded = encoded b
            if (c == sprintf("%c", 9)) encoded = encoded b "t"
            else encoded = encoded c
        }
        encoded = encoded b "n"
        next
    }
    $0 == "    return file_write_str(output, " q b "n" encoded q ")" { matched++ }
    END { if (matched != 1) exit 1 }
' runtime/native_policy.z bootstrap/native_driver.z || {
    echo "Embedded native policy differs from runtime/native_policy.z" >&2
    exit 1
}
