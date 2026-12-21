#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
exporter=${Z_EXPORTER:-./zexport}
output=tests/bin/exporter-output.z
mkdir -p tests/bin
"$exporter" tests/exporter/root.z "$output"
grep -q '^def main(' "$output"
grep -q '^def reach_target(' "$output"
grep -q '^def imported_target(' "$output"
if grep -q '^def root_dead(' "$output" || grep -q '^def hidden_target(' "$output"; then
	echo "exporter retained an unreachable function" >&2
	exit 1
fi
echo "Z exporter reachability check passed"
