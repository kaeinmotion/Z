#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/z-rebuild-check.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
stage0=${Z_STAGE0:-"$HOME/.local/share/z/zbootstrap"}
mkdir "$work/bootstrap" "$work/tools" "$work/runtime" "$work/tests"
cp "$stage0" "$work/previous zbootstrap"
cp Makefile "$work/"
cp tools/rebuild.sh tools/export_selfhost.z tools/compare_files.z tools/build_native.z tools/test_compiler.z \
    tools/rebuild_stages.z tools/export_runtime.z "$work/tools/"
cp runtime/path.z runtime/checks.z runtime/checks.inc runtime/z_rt.h runtime/z_host.c runtime/z_host.h "$work/runtime/"
for source in bootstrap/*.z; do
    if [ "$source" != bootstrap/selfhost.z ]; then
        cp "$source" "$work/bootstrap/"
    fi
done
cp -R tests/modules tests/exporter "$work/tests/"
cp tests/*.z \
    tests/verify_bootstrap_arithmetic.py \
    tests/verify_runtime_exporter.sh \
    tests/test_exporter.sh \
    tests/test_bootstrap_cli.sh "$work/tests/"
(
    cd "$work"
    make -n Z_STAGE0="./previous zbootstrap" > default-build
    grep -q 'sh tools/rebuild.sh' default-build
    make all export-selfhost Z_STAGE0="./previous zbootstrap"
    test ! -e zc
    make clean
    test -x zbootstrap
    test -x zexport
    sh tests/verify_runtime_exporter.sh
    python3 tests/verify_bootstrap_arithmetic.py
    ./zbootstrap runtime/checks.z checks.c checks
    ./checks
    ./zbootstrap tools/test_compiler.z z-test.c z-test
    ./z-test ./zbootstrap behavior.c ./behavior > z-test.log 2>&1 || { cat z-test.log; exit 1; }
    ./zbootstrap tools/compare_files.z compare.c compare
    printf 'a\000b' > left
    printf 'a\000b' > right
    ./compare left right
    printf 'c' >> right
    status=0
    ./compare left right || status=$?
    test "$status" -eq 1
    status=0
    ./compare left missing || status=$?
    test "$status" -eq 2
    ./zbootstrap tools/build_native.z "native tool.c" "native tool"
    "./native tool" "$(command -v clang)" "./native tool.c" "./rebuilt tool" \
        "./runtime" "./runtime/z_host.c" "./args file" "@./args file"
    status=0
    "./rebuilt tool" || status=$?
    test "$status" -eq 2
    cp "native tool.c" original-native.c
    status=0
    "./native tool" "$(command -v clang)" "./native tool.c" "./rebuilt tool" \
        "./runtime" "./runtime/z_host.c" "./native tool.c" "@./native tool.c" || status=$?
    test "$status" -eq 2
    cmp "native tool.c" original-native.c
    ./zbootstrap tests/valid_host_run_2.z host-run.c host-run
    ./host-run /usr/bin/true 'argument with spaces' ';'
    status=0
    ./host-run /usr/bin/false first second || status=$?
    test "$status" -eq 1
    status=0
    ./host-run ./missing first second || status=$?
    test "$status" -eq 1
    sh tests/test_exporter.sh
    sh tests/test_bootstrap_cli.sh ./zbootstrap
    ./zbootstrap tests/valid_runtime_path.z resolve.c resolve
    test "$(./resolve)" = true
    mkdir -p tests/bin
    ./zbootstrap tests/valid_bootstrap_module_loader.z loader.c loader
    test "$(./loader)" = "$(printf 'true\nfalse\nfalse\n')"
    ./zbootstrap tests/valid_bootstrap_import_path.z path.c path
    test "$(./path)" = true
    ./zbootstrap tests/modules/root.z program.c program
    status=0
    ./program || status=$?
    test "$status" = 2
    ./zbootstrap tests/modules/root_fallback.z fallback.c fallback
    status=0
    ./fallback || status=$?
    test "$status" = 2
    cp tests/modules/nested/shared.z original.z
    if ./zbootstrap tests/modules/root.z tests/modules/nested/shared.z; then
        echo "Rebuilt compiler overwrote a module" >&2
        exit 1
    fi
    cmp original.z tests/modules/nested/shared.z
    if ./zbootstrap tests/modules/cycle.z rejected.c; then
        echo "Rebuilt compiler accepted an import cycle" >&2
        exit 1
    fi
    for input in tests/fail_*.z; do
        if ./zbootstrap "$input" rejected.c > rejection.log; then
            echo "Rebuilt compiler accepted $input" >&2
            exit 1
        fi
        test ! -e rejected.c
    done
)
cmp bootstrap/selfhost.z "$work/bootstrap/selfhost.z"
echo "Rebuild passed without the C seed or a prebuilt exporter."
