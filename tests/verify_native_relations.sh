#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-relations.XXXXXX")
trap 'rm -rf "$work"' EXIT
sh tools/z_native.sh tools/native_relations.z -o "$work/relations" --json >/dev/null
"$work/relations" "$work/case.z"
