#!/bin/sh
# Keep the previous compiler until successive builds agree.
set -eu
stage0=${Z_STAGE0:-}
if [ -z "$stage0" ]; then
    if [ -x ./zbootstrap ]; then
        stage0=./zbootstrap
    else
        stage0="$HOME/.local/share/z/zbootstrap"
    fi
fi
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
"$work/export1" bootstrap/composed_main.z "$work/compiler.z"
"$stage0" "$work/compiler.z" "$work/stage1.c"
native stage1
"$work/stage1" tools/build_native.z "$work/build-native.c"
native build-native
Z_BUILD_TOOL=$work/build-native
Z_BUILD_CLANG=$(command -v clang)
Z_BUILD_RUNTIME=$work/runtime
Z_BUILD_RESPONSE=$work/args.rsp
export Z_BUILD_TOOL Z_BUILD_CLANG Z_BUILD_RUNTIME Z_BUILD_RESPONSE
cat > "$work/build" <<'EOF'
#!/bin/sh
exec "$Z_BUILD_TOOL" "$Z_BUILD_CLANG" "$1" "$2" "$Z_BUILD_RUNTIME" \
    "$Z_BUILD_RUNTIME/z_host.c" "$Z_BUILD_RESPONSE" "@$Z_BUILD_RESPONSE"
EOF
chmod +x "$work/build"
"$stage0" tools/compare_files.z "$work/compare.c"
"$work/build" "$work/compare.c" "$work/compare"
"$work/stage1" tools/rebuild_stages.z "$work/rebuild-stages.c"
"$work/build" "$work/rebuild-stages.c" "$work/rebuild-stages"
"$work/rebuild-stages" "$work/stage1" "$work/build" "$work/compare" \
    "$work/compiler.z" "$work/export2.c" "$work/export2" "$work/rebuilt.z" \
    "$work/stage2.c" "$work/stage2" "$work/stage3.c"
mv "$work/export2" ./zexport
mv "$work/stage2" ./zbootstrap
echo "Rebuilt zbootstrap and zexport from Z sources. Stages 2 and 3 agree."
