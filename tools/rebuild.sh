#!/bin/sh
# Keep the previous compiler until successive builds agree.
set -eu
stage0=${Z_STAGE0:-"$HOME/.local/share/z/zbootstrap"}
if [ ! -f "$stage0" ] || [ ! -x "$stage0" ]; then
    echo "Set Z_STAGE0 to a previous zbootstrap executable" >&2
    exit 1
fi
case "$stage0" in
    /*) ;;
    *) stage0=$PWD/$stage0 ;;
esac
cd "$(dirname "$0")/.."
work=$(mktemp -d ./.z-rebuild.XXXXXX)
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM

native() {
    clang -std=c11 -D_DEFAULT_SOURCE -Wno-parentheses-equality -O2 -Iruntime \
        "$work/$1.c" runtime/z_host.c -o "$work/$1"
}

ln -s "$PWD/runtime" "$work/runtime"
"$stage0" tools/export_selfhost.z "$work/export1.c"
native export1
"$stage0" tools/build_native.z "$work/build-native.c"
native build-native
"$stage0" tools/compare_files.z "$work/compare.c"
"$work/build-native" "$work/compare.c" "$work/compare"
"$work/export1" bootstrap/composed_main.z "$work/compiler.z"
"$stage0" "$work/compiler.z" "$work/stage1.c"
"$work/build-native" "$work/stage1.c" "$work/stage1"
"$work/stage1" tools/export_selfhost.z "$work/export2.c"
"$work/build-native" "$work/export2.c" "$work/export2"
"$work/export2" bootstrap/composed_main.z "$work/rebuilt.z"
"$work/compare" "$work/compiler.z" "$work/rebuilt.z"
"$work/stage1" "$work/rebuilt.z" "$work/stage2.c"
"$work/build-native" "$work/stage2.c" "$work/stage2"
"$work/stage2" "$work/rebuilt.z" "$work/stage3.c"
"$work/compare" "$work/stage2.c" "$work/stage3.c"
mv "$work/export2" ./zexport
mv "$work/stage2" ./zbootstrap
echo "Rebuilt zbootstrap and zexport from Z sources. Stages 2 and 3 agree."
