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
echo "Native CLI checks passed"
