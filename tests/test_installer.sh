#!/bin/sh
set -eu

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/z-installer-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp/bin"

cat > "$tmp/bin/git" <<'EOF'
#!/bin/sh
destination=$5
mkdir -p "$destination/runtime"
if [ "${Z_TEST_OMIT_RUNTIME:-}" = 1 ]; then
    rmdir "$destination/runtime"
fi
printf 'runtime fixture\n' > "$destination/runtime/z_rt.h"
cat > "$destination/zc" <<'INNER'
#!/bin/sh
printf 'cwd=%s\n' "$PWD"
printf 'arg=%s\n' "$1"
INNER
chmod 755 "$destination/zc"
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

PATH="$tmp/bin:$PATH" Z_INSTALL_PREFIX="$tmp/install" Z_BIN_DIR="$tmp/user-bin" \
    sh "$repo/tools/install.sh" >/dev/null

result=$(cd / && "$tmp/user-bin/z" sample.z -o sample --json)
expected=$(printf 'cwd=/\narg=sample.z')
if [ "$result" != "$expected" ]; then
    printf 'unexpected launcher output\nexpected:\n%s\nactual:\n%s\n' "$expected" "$result" >&2
    exit 1
fi
test -f "$tmp/install/runtime/z_rt.h"

mkdir -p "$tmp/preserved-install/runtime"
printf 'previous compiler\n' > "$tmp/preserved-install/zc"
printf 'previous runtime\n' > "$tmp/preserved-install/runtime/z_rt.h"
if PATH="$tmp/bin:$PATH" Z_TEST_OMIT_RUNTIME=1 \
    Z_INSTALL_PREFIX="$tmp/preserved-install" Z_BIN_DIR="$tmp/preserved-bin" \
    sh "$repo/tools/install.sh" >/dev/null 2>&1; then
    printf 'installer unexpectedly accepted an incomplete staged runtime\n' >&2
    exit 1
fi
test "$(cat "$tmp/preserved-install/zc")" = 'previous compiler'
test "$(cat "$tmp/preserved-install/runtime/z_rt.h")" = 'previous runtime'

if PATH="$tmp/bin:$PATH" Z_TEST_REAL_MV="$real_mv" Z_TEST_FAIL_ACTIVATION=1 \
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

HOME="$tmp/home" SHELL=/bin/zsh Z_INSTALL_PREFIX="$tmp/default-install" \
    PATH="$tmp/bin:$PATH" sh "$repo/tools/install.sh" >/dev/null
grep -Fq 'export PATH="$HOME/.local/bin:$PATH"' "$tmp/home/.zshrc"

mkdir -p "$tmp/real-home"
HOME="$tmp/real-home" Z_REPOSITORY="file://$repo" Z_INSTALL_PREFIX="$tmp/real-install" \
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
printf 'installer integration test passed\n'
