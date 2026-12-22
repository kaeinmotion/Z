#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-cli.XXXXXX")
trap 'rm -rf "$work"' EXIT
sh tools/native_test_case.sh docs/agent-invariants.z
compiler=tools/z_native.sh
cat > "$work/source.z" <<'EOF'
def main() -> i64:
    return 0
EOF
invalid_arguments() {
    code=0
    sh "$compiler" "$@" > "$work/stdout" 2> "$work/stderr" || code=$?
    if [ "$code" -ne 2 ]; then
        echo "Expected usage error, got $code for $*" >&2
        exit 1
    fi
}
sh "$compiler" "$work/source.z" --verify-only --json > "$work/proof"
grep -q '{"status":"proven","diagnostics":\[\]}' "$work/proof"
invalid_arguments
invalid_arguments "$work/source.z"
invalid_arguments "$work/source.z" -o
invalid_arguments "$work/source.z" --verify-only --verify-only
invalid_arguments "$work/source.z" --unknown
invalid_arguments "$work/source.z" -o "$work" --json
invalid_arguments "$work/source.z" -o "$work/output" --unknown
test ! -e "$work/output"
case "$(uname -s):$(uname -m)" in
    Darwin:arm64) arch=arm64 ;;
    Linux:x86_64) arch=x64 ;;
    *) exit 1 ;;
esac
mkdir "$work/home"
ln -s "$PWD/.z-native/driver-$arch" "$work/home/driver-$arch"
ln -s "$PWD/.z-native/zdiagnostic" "$work/home/zdiagnostic"
printf 'exit 1\n' > "$work/home/link_native.sh"
printf 'keep\n' > "$work/output"
if Z_NATIVE_HOME="$work/home" sh "$compiler" "$work/source.z" -o "$work/output" --json > "$work/report"; then
    echo "Compiler accepted a failed linker" >&2
    exit 1
fi
grep -q '"status":"error".*"code":"E_LINK"' "$work/report"
test "$(cat "$work/output")" = keep
if sh "$compiler" "$work/source.z" -o "$work/missing/output" --json > "$work/report" 2> "$work/stderr"; then
    echo "Compiler accepted an invalid output directory" >&2
    exit 1
fi
grep -q '"status":"error".*"code":"E_OUTPUT"' "$work/report"
echo "Native CLI checks passed"
