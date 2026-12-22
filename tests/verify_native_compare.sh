#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-compare.XXXXXX")
trap 'rm -rf "$work"' EXIT
printf '\000\001\177\200\377' > "$work/first"
cp "$work/first" "$work/second"
.z-native/zcompare "$work/first" "$work/second"
.z-native/zcompare /dev/null /dev/null
printf '\000\001\177\200' > "$work/second"
status=0
.z-native/zcompare "$work/first" "$work/second" || status=$?
test "$status" -eq 1
status=0
.z-native/zcompare "$work/first" "$work/missing" || status=$?
test "$status" -eq 2
echo "Native file comparison checks passed"
