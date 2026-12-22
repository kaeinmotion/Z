#!/bin/sh
# Build release executables for the platform baseline, without host CPU tuning.
set -eu
cd "$(dirname "$0")/.."
destination=${1:?provide an output directory}
mkdir -p "$destination"
work=$(mktemp -d "${TMPDIR:-/tmp}/z-portable.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM

portable_build() {
    clang -std=c11 -D_DEFAULT_SOURCE -Wno-parentheses-equality -O2 -Iruntime \
        "$work/$1.c" runtime/z_host.c -o "$work/$1"
}

./zbootstrap bootstrap/selfhost.z "$work/zbootstrap.c"
portable_build zbootstrap
"$work/zbootstrap" bootstrap/selfhost.z "$work/check.c"
cmp "$work/zbootstrap.c" "$work/check.c"
./zbootstrap tools/export_selfhost.z "$work/zexport.c"
portable_build zexport
"$work/zexport" bootstrap/composed_main.z "$work/exported.z"
cmp bootstrap/selfhost.z "$work/exported.z"
cp "$work/zbootstrap" "$work/zexport" "$destination/"
