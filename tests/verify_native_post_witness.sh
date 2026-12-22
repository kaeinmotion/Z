#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-post-witness.XXXXXX")
trap 'rm -rf "$work"' EXIT
while IFS='|' read -r op bound value; do
    printf 'def f() -> i64:\n    ensures result %s %s\n    return %s\n\ndef main() -> i64:\n    return 0\n' \
        "$op" "$bound" "$value" > "$work/case.z"
    if sh tools/z_native.sh "$work/case.z" --verify-only --json > "$work/report"; then
        echo "Accepted false postcondition $op $bound" >&2
        exit 1
    fi
    grep -F '"code":"E_PROOF_POSTCOND"' "$work/report" >/dev/null
    grep -F "\"counterexample\":{\"result\":$value}" "$work/report" >/dev/null
done <<'EOF'
>|0|-1
>=|2|1
<|0|1
<=|-2|-1
==|3|4
!=|4|4
EOF
printf 'def f() -> i64:\n    ensures result >= -1\n    return 0\n\ndef main() -> i64:\n    return 0\n' > "$work/case.z"
sh tools/z_native.sh "$work/case.z" --verify-only --json > "$work/report"
grep -F '"status":"proven"' "$work/report" >/dev/null
printf 'def f() -> i64:\n    ensures result > 0 or True\n    return -1\n\ndef main() -> i64:\n    return 0\n' > "$work/case.z"
check_no_witness() {
    sh tools/z_native.sh "$work/case.z" --verify-only --json > "$work/report" || :
    grep -E '"status":"(proven|rejected)"' "$work/report" >/dev/null
    if grep -F '"code":"E_PROOF_POSTCOND"' "$work/report" >/dev/null; then
        echo "Unexpected witness for an unsupported function" >&2
        exit 1
    fi
}
check_no_witness
printf 'def f(x: i64) -> i64:\n    requires x > 0\n    ensures result < 0\n    return 1\n\ndef main() -> i64:\n    return 0\n' > "$work/case.z"
check_no_witness
printf 'def f() -> i64:\n    ensures result > 0\n    return -1 + 2\n\ndef main() -> i64:\n    return 0\n' > "$work/case.z"
check_no_witness
echo "Native postcondition witness checks passed"
