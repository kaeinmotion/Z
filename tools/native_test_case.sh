#!/bin/sh
# Execute one z test through the native compiler and platform linker.
set -eu
cd "$(dirname "$0")/.."
source=${1:?provide a test source}
work=$(mktemp -d "${TMPDIR:-/tmp}/z-test-case.XXXXXX")
trap 'rm -rf "$work"' EXIT
case "$source" in
    tests/fail_*.z)
        if sh tools/z_native.sh "$source" --verify-only --json > "$work/proof" 2>&1; then
            echo "Unexpectedly accepted $source" >&2
            exit 1
        fi
        if ! grep -q '"status":"rejected"' "$work/proof"; then
            cat "$work/proof" >&2
            exit 1
        fi
        if ! grep -q '"hint":"' "$work/proof" || grep -q '"hint":""' "$work/proof"; then
            echo "Missing diagnostic hint for $source" >&2
            cat "$work/proof" >&2
            exit 1
        fi
        ;;
    *)
        sh tools/z_native.sh "$source" -o "$work/program" --json > "$work/proof" 2>&1 || {
            cat "$work/proof" >&2
            exit 1
        }
        "$work/program" > "$work/stdout" 2> "$work/stderr"
        if ! .z-native/zcompare /dev/null "$work/stderr"; then
            cat "$work/stderr" >&2
            exit 1
        fi
        expected=/dev/null
        if [ -f "$source.out" ]; then
            expected=$source.out
        fi
        if ! .z-native/zcompare "$expected" "$work/stdout"; then
            echo "Unexpected output for $source" >&2
            exit 1
        fi
        ;;
esac
