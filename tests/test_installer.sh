#!/bin/sh
set -eu

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/z-installer-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
export Z_RELEASE_BASE_URL="file://$tmp/no-release"
export Z_LEGACY_INSTALL=1
mkdir -p "$tmp/bin"

cat > "$tmp/bin/git" <<'EOF'
#!/bin/sh
destination=$5
mkdir -p "$destination/runtime"
if [ "${Z_TEST_OMIT_RUNTIME:-}" = 1 ]; then
    rmdir "$destination/runtime"
fi
printf 'runtime fixture\n' > "$destination/runtime/z_rt.h"
touch "$destination/runtime/z_host.c" "$destination/runtime/z_host.h"
touch "$destination/runtime/checks.inc"
cat > "$destination/zc" <<'INNER'
#!/bin/sh
printf 'cwd=%s\n' "$PWD"
printf 'arg=%s\n' "$1"
INNER
chmod 755 "$destination/zc"
cp "$destination/zc" "$destination/zbootstrap"
cp "$destination/zc" "$destination/zexport"
EOF

for command in make clang; do
    cat > "$tmp/bin/$command" <<'EOF'
#!/bin/sh
exit 0
EOF
done
chmod 755 "$tmp/bin/git" "$tmp/bin/make" "$tmp/bin/clang"
real_mv=$(command -v mv)
export Z_TEST_REAL_MV="$real_mv"
cat > "$tmp/bin/mv" <<'EOF'
#!/bin/sh
case ${Z_TEST_FAIL_ACTIVATION:-0}:$1 in
    1:*/.z-stage.*) exit 1 ;;
esac
exec "$Z_TEST_REAL_MV" "$@"
EOF
chmod 755 "$tmp/bin/mv"

platform=darwin
if [ "$(uname -s)" = Linux ]; then
    platform=linux
fi
arch=$(uname -m)
mkdir -p "$tmp/prebuilt-package/runtime" "$tmp/prebuilt-assets" "$tmp/prebuilt-bin"
printf 'prebuilt runtime\n' > "$tmp/prebuilt-package/runtime/z_rt.h"
touch "$tmp/prebuilt-package/runtime/z_host.c" "$tmp/prebuilt-package/runtime/z_host.h"
touch "$tmp/prebuilt-package/runtime/checks.inc"
cat > "$tmp/prebuilt-package/zc" <<'EOF'
#!/bin/sh
printf 'prebuilt cwd=%s\n' "$PWD"
EOF
chmod 755 "$tmp/prebuilt-package/zc"
cp "$tmp/prebuilt-package/zc" "$tmp/prebuilt-package/zbootstrap"
LC_ALL=C tar -czf "$tmp/prebuilt-assets/z-$platform-$arch.tar.gz" \
    -C "$tmp/prebuilt-package" zc zbootstrap runtime >/dev/null 2>&1
for command in chmod cat curl dirname grep gzip mkdir mktemp mv rm tar uname; do
    if [ "$command" = mv ]; then
        target=$real_mv
    else
        target=$(command -v "$command")
    fi
    ln -s "$target" "$tmp/prebuilt-bin/$command"
done
HOME="$tmp/prebuilt-home" PATH="$tmp/prebuilt-bin" \
    Z_RELEASE_BASE_URL="file://$tmp/prebuilt-assets" \
    Z_INSTALL_PREFIX="$tmp/prebuilt-install" Z_BIN_DIR="$tmp/prebuilt-user-bin" \
    /bin/sh "$repo/tools/install.sh" >/dev/null
test -f "$tmp/prebuilt-install/runtime/z_rt.h"
test -x "$tmp/prebuilt-install/zbootstrap"
test "$(cd / && "$tmp/prebuilt-user-bin/z" example.z)" = 'prebuilt cwd=/'

# An explicit Z rebuild must never fall back to the available package or
# replace the existing installation if the previous compiler is unusable.
for previous in "$tmp/missing" "$tmp/bin/make"; do
    if Z_STAGE0="$previous" Z_REPOSITORY="file://$repo" \
        Z_RELEASE_BASE_URL="file://$tmp/prebuilt-assets" \
        Z_INSTALL_PREFIX="$tmp/prebuilt-install" Z_BIN_DIR="$tmp/prebuilt-user-bin" \
        sh "$repo/tools/install.sh" --from-z > "$tmp/from-z.log" 2>&1; then
        echo "installer accepted an invalid previous compiler" >&2
        exit 1
    fi
    test "$(cd / && "$tmp/prebuilt-user-bin/z" example.z)" = 'prebuilt cwd=/'
done

if PATH="$tmp/bin:$PATH" Z_STAGE0= Z_INSTALL_PREFIX="$tmp/no-install" Z_BIN_DIR="$tmp/no-bin" \
    sh "$repo/tools/install.sh" > "$tmp/no-stage0.log" 2>&1; then
    echo "installer unexpectedly used the C seed" >&2
    exit 1
fi
grep -Fq 'no release or previous Z compiler' "$tmp/no-stage0.log"

PATH="$tmp/bin:$PATH" Z_STAGE0="$tmp/bin/make" Z_INSTALL_PREFIX="$tmp/install" Z_BIN_DIR="$tmp/user-bin" \
    sh "$repo/tools/install.sh" >/dev/null

result=$(cd / && "$tmp/user-bin/z" sample.z)
expected=$(printf 'cwd=/\narg=sample.z')
if [ "$result" != "$expected" ]; then
    printf 'unexpected launcher output\nexpected:\n%s\nactual:\n%s\n' "$expected" "$result" >&2
    exit 1
fi
test -f "$tmp/install/runtime/z_rt.h"
test -x "$tmp/install/zbootstrap"
test ! -e "$tmp/install/zc"

mkdir -p "$tmp/preserved-install/runtime"
printf 'previous compiler\n' > "$tmp/preserved-install/zc"
printf 'previous runtime\n' > "$tmp/preserved-install/runtime/z_rt.h"
if PATH="$tmp/bin:$PATH" Z_STAGE0="$tmp/bin/make" Z_TEST_OMIT_RUNTIME=1 \
    Z_INSTALL_PREFIX="$tmp/preserved-install" Z_BIN_DIR="$tmp/preserved-bin" \
    sh "$repo/tools/install.sh" >/dev/null 2>&1; then
    printf 'installer unexpectedly accepted an incomplete staged runtime\n' >&2
    exit 1
fi
test "$(cat "$tmp/preserved-install/zc")" = 'previous compiler'
test "$(cat "$tmp/preserved-install/runtime/z_rt.h")" = 'previous runtime'

if PATH="$tmp/bin:$PATH" Z_STAGE0="$tmp/bin/make" Z_TEST_REAL_MV="$real_mv" Z_TEST_FAIL_ACTIVATION=1 \
    Z_INSTALL_PREFIX="$tmp/preserved-install" Z_BIN_DIR="$tmp/preserved-bin" \
    sh "$repo/tools/install.sh" >/dev/null 2>&1; then
    printf 'installer unexpectedly activated a rejected staged install\n' >&2
    exit 1
fi
test "$(cat "$tmp/preserved-install/zc")" = 'previous compiler'
test "$(cat "$tmp/preserved-install/runtime/z_rt.h")" = 'previous runtime'
for backup in "$tmp"/.z-backup.*; do
    test ! -e "$backup"
done

HOME="$tmp/home" SHELL=/bin/zsh Z_STAGE0="$tmp/bin/make" Z_INSTALL_PREFIX="$tmp/default-install" \
    PATH="$tmp/bin:$PATH" sh "$repo/tools/install.sh" >/dev/null
grep -Fq 'export PATH="$HOME/.local/bin:$PATH"' "$tmp/home/.zshrc"

mkdir -p "$tmp/real-home"
HOME="$tmp/real-home" Z_STAGE0="$repo/zbootstrap" Z_REPOSITORY="file://$repo" Z_INSTALL_PREFIX="$tmp/real-install" \
    Z_BIN_DIR="$tmp/real-bin" sh "$repo/tools/install.sh" > "$tmp/install.log"
cat > "$tmp/install-probe.z" <<'EOF'
def main() -> i64:
    return 42
EOF
(cd "$tmp" && "$tmp/real-bin/z" install-probe.z -o install-probe --json > "$tmp/install.json")
grep -q '"status": "proven"' "$tmp/install.json"
probe_status=0
(cd "$tmp" && ./install-probe) || probe_status=$?
test "$probe_status" -eq 42
(
    cd "$tmp"
    "$tmp/real-bin/z" install-probe.z --emit-c emitted.c --json > emit.json
    grep -q '"status": "proven"' emit.json
    test -s emitted.c
    printf 'def main() -> i64:\n    return 1 // 0\n' > invalid.z
    if "$tmp/real-bin/z" invalid.z -o invalid --json > invalid.json; then
        echo "installer launcher accepted invalid input" >&2
        exit 1
    fi
    grep -q '"status": "rejected"' invalid.json
    test ! -e invalid
)
(cd "$tmp" && "$tmp/real-install/zbootstrap" install-probe.z bootstrap.c bootstrap)
probe_status=0
"$tmp/bootstrap" || probe_status=$?
test "$probe_status" -eq 42
printf 'installer integration test passed\n'
