#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-lex-diagnostics.XXXXXX")
trap 'rm -rf "$work"' EXIT
check() {
    code=$1
    line=$2
    col=$3
    if sh tools/z_native.sh "$work/input.z" --verify-only --json > "$work/report"; then
        echo "Accepted invalid source for $code" >&2
        exit 1
    fi
    if ! grep -F "\"code\":\"$code\"" "$work/report" >/dev/null ||
        ! grep -F "\"line\":$line,\"col\":$col" "$work/report" >/dev/null ||
        ! grep -F '"hint":"' "$work/report" >/dev/null; then
        cat "$work/report" >&2
        exit 1
    fi
}
printf 'def main() -> i64:\n\treturn 0\n' > "$work/input.z"
check E_LEX_TAB 2 1
printf 'def main() -> i64:\n    if True:\n        return 0\n      return 1\n' > "$work/input.z"
check E_LEX_INDENT 4 7
printf 'def main() -> i64:\n    return 9223372036854775808\n' > "$work/input.z"
check E_LEX_NUMBER 2 12
printf 'def main() -> i64:\n    return (0]\n' > "$work/input.z"
check E_LEX_DELIMITER 2 14
printf 'def main() -> i64:\n    return ?\n' > "$work/input.z"
check E_LEX_TOKEN 2 12
echo "Native lexical diagnostic checks passed"
