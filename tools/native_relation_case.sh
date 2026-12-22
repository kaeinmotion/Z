#!/bin/sh
set -eu
source=$1
expected=$2
if report=$(sh tools/z_native.sh "$source" --verify-only --json); then
    actual=proven
else
    actual=rejected
fi
case "$report" in
    *'"status":"'"$expected"'"'*) ;;
    *) echo "Unexpected proof status for $source: $report" >&2; exit 1 ;;
esac
if [ "$actual" != "$expected" ]; then
    echo "Unexpected exit status for $source: $report" >&2
    exit 1
fi
