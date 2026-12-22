#!/bin/sh
set -eu

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/z-installer-incomplete.XXXXXX")
export Z_LEGACY_INSTALL=1
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp/bin" "$tmp/install/runtime"
printf 'existing compiler\n' > "$tmp/install/zc"
printf 'existing runtime\n' > "$tmp/install/runtime/z_rt.h"

cat > "$tmp/bin/git" <<'EOF'
#!/bin/sh
destination=$5
mkdir -p "$destination/runtime"
printf 'runtime fixture without header\n' > "$destination/runtime/unexpected-file"
cat > "$destination/zc" <<'INNER'
#!/bin/sh
exit 0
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

if PATH="$tmp/bin:$PATH" Z_STAGE0="$tmp/bin/make" Z_RELEASE_BASE_URL="file://$tmp/no-release" \
    Z_INSTALL_PREFIX="$tmp/install" Z_BIN_DIR="$tmp/user-bin" \
    sh "$repo/tools/install.sh" > "$tmp/output" 2>&1; then
    printf 'installer unexpectedly accepted a non-executable compiler\n' >&2
    exit 1
fi
grep -Fq 'staged installation is incomplete' "$tmp/output"
test "$(cat "$tmp/install/zc")" = 'existing compiler'
test "$(cat "$tmp/install/runtime/z_rt.h")" = 'existing runtime'
test ! -e "$tmp/user-bin/z"
printf 'incomplete staged installer test passed\n'
