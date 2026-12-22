#!/bin/sh
set -eu
work=$(mktemp -d "${TMPDIR:-/tmp}/z-capacity-case.XXXXXX")
trap 'rm -rf "$work"' EXIT
if [ "$2" = reject ]; then
    if sh tools/z_native.sh "$1" --verify-only --json > "$work/proof"; then
        echo "Oversized program was accepted" >&2
        exit 1
    fi
    grep -q '"status":"rejected"' "$work/proof"
    exit
fi
sh tools/z_native.sh "$1" -o "$work/program" --json > "$work/proof" || {
    cat "$work/proof" >&2
    exit 1
}
"$work/program" > "$work/stdout" 2> "$work/stderr" || exit 1
.z-native/zcompare /dev/null "$work/stderr" && .z-native/zcompare "$2" "$work/stdout" || {
    echo "Native capacity output differs" >&2
    exit 1
}
