#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
exporter=${Z_EXPORTER:-./.z-native/zexport}
work=$(mktemp -d "${TMPDIR:-/tmp}/z-exporter.XXXXXX")
trap 'rm -rf "$work"' EXIT
output="$work/exporter-output.z"
"$exporter" tests/exporter/root.z "$output"
grep -q '^def main(' "$output"
grep -q '^def reach_target(' "$output"
grep -q '^def imported_target(' "$output"
if grep -q '^def root_dead(' "$output" || grep -q '^def hidden_target(' "$output"; then
	echo "exporter retained an unreachable function" >&2
	exit 1
fi
cp tests/exporter/*.z "$work/"
for source in root.z dependency.z; do
    ln "$work/$source" "$work/$source.alias"
    if "$exporter" "$work/root.z" "$work/$source.alias"; then
        echo "exporter accepted output aliasing $source" >&2
        exit 1
    fi
    .z-native/zcompare "tests/exporter/$source" "$work/$source"
done
echo "Z exporter reachability and source protection checks passed"
