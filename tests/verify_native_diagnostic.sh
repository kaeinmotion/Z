#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-diagnostic.XXXXXX")
trap 'rm -rf "$work"' EXIT
format() {
    .z-native/zdiagnostic "$work/input" > "$work/lines"
    tr -d '\n' < "$work/lines" > "$work/report"
}
printf 'E_PROOF_POSTCOND\n8\n4\n-999999999\n' > "$work/input"
format
grep -F '"code":"E_PROOF_POSTCOND"' "$work/report" >/dev/null
grep -F '"counterexample":{"result":-999999999}' "$work/report" >/dev/null
printf 'E_PROOF_POSTCOND\n8\n4\n0009\n' > "$work/input"
format
grep -F '"code":"E_COMPOSED_FUNCTION"' "$work/report" >/dev/null
grep -F 'Loop invariants must hold at entry and after each iteration' "$work/report" >/dev/null
grep -F 'Guard slice values before arithmetic' "$work/report" >/dev/null
grep -F 'Use // for integer division' "$work/report" >/dev/null
grep -F '"counterexample":null' "$work/report" >/dev/null
printf 'native compiler: phase\n3\nnative compiler: source line (0 if unavailable)\n17\n' > "$work/input"
format
grep -F '"code":"E_NATIVE_LOWER","phase":3,"line":17,"col":0' "$work/report" >/dev/null
printf 'unrecognized diagnostic\n' > "$work/input"
format
grep -F '"code":"E_NATIVE_COMPILE"' "$work/report" >/dev/null
# This string has the same length and hash as E_LEX_TAB.
printf 'LFZTGDKPU\n2\n1\n' > "$work/input"
format
grep -F '"code":"E_NATIVE_COMPILE"' "$work/report" >/dev/null
echo "Native diagnostic formatter checks passed"
