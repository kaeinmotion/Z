#!/bin/sh
set -eu
work=$(mktemp -d "${TMPDIR:-/tmp}/z-fuzz-case.XXXXXX")
trap 'rm -rf "$work"' EXIT
sh tools/z_native.sh "$1" -o "$work/program" --json > "$work/proof" || {
    cat "$work/proof" >&2
    exit 1
}
"$work/program" > "$work/stdout" 2> "$work/stderr" || exit 1
.z-native/zcompare /dev/null "$work/stderr" && .z-native/zcompare "$2" "$work/stdout" || {
    echo "Native arithmetic output differs" >&2
    exit 1
}
