#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
root=$PWD
work=$(mktemp -d "${TMPDIR:-/tmp}/z-native-install.XXXXXX")
trap 'rm -rf "$work"' EXIT
case "$(uname -s):$(uname -m)" in
    Darwin:arm64) platform=darwin ;;
    Linux:x86_64) platform=linux ;;
    *) echo "Unsupported native target" >&2; exit 1 ;;
esac
arch=$(uname -m)
mkdir -p "$work/package" "$work/assets"
sh tools/portable_release.sh "$work/package"
tar -czf "$work/assets/z-$platform-$arch.tar.gz" -C "$work/package" .
prefix="$work/install's \$home"
mkdir "$work/unrelated" "$work/unrelated-bin" "$work/safe-bin"
printf 'keep\n' > "$work/unrelated/data"
printf 'keep\n' > "$work/unrelated-bin/z"
if Z_INSTALL_PREFIX="$work/unrelated" Z_BIN_DIR="$work/safe-bin" sh tools/install.sh > /dev/null 2>&1; then
    echo "Installer replaced an unrelated directory" >&2
    exit 1
fi
if Z_INSTALL_PREFIX="$work/safe-prefix" Z_BIN_DIR="$work/unrelated-bin" sh tools/install.sh > /dev/null 2>&1; then
    echo "Installer replaced an unrelated launcher" >&2
    exit 1
fi
ln -s "$work/unrelated" "$work/prefix-link"
if Z_INSTALL_PREFIX="$work/prefix-link" Z_BIN_DIR="$work/safe-bin" sh tools/install.sh > /dev/null 2>&1; then
    echo "Installer replaced a symlinked prefix" >&2
    exit 1
fi
ln -s "$work/unrelated/data" "$work/safe-bin/z"
if Z_INSTALL_PREFIX="$work/safe-prefix" Z_BIN_DIR="$work/safe-bin" sh tools/install.sh > /dev/null 2>&1; then
    echo "Installer followed a launcher symlink" >&2
    exit 1
fi
test "$(cat "$work/unrelated/data")" = keep
test "$(cat "$work/unrelated-bin/z")" = keep
Z_RELEASE_BASE_URL="file://$work/assets" Z_INSTALL_PREFIX="$prefix" \
    Z_BIN_DIR="$work/bin" sh tools/install.sh >/dev/null
Z_RELEASE_BASE_URL="file://$work/assets" Z_INSTALL_PREFIX="$prefix" \
    Z_BIN_DIR="$work/bin" sh tools/install.sh >/dev/null
cat > "$work/example.z" <<'EOF'
def main() -> i64:
    print(42)
    return 0
EOF
"$work/bin/z" "$work/example.z" -o "$work/example" --json > "$work/proof.json"
grep -q '"status":"proven"' "$work/proof.json"
test "$("$work/example")" = 42
printf 'def main() -> i64:\n    return 1 // 0\n' > "$work/invalid.z"
if "$work/bin/z" "$work/invalid.z" -o "$work/invalid" --json > "$work/rejection.json"; then
    echo "Installed compiler accepted invalid input" >&2
    exit 1
fi
grep -q '"status":"rejected"' "$work/rejection.json"
test ! -e "$work/invalid"
cat > "$work/library.z" <<EOF
import "$prefix/stdlib/integers.z"

def main() -> i64:
    print(clamp_i64(9, 0, 4))
    return 0
EOF
"$work/bin/z" "$work/library.z" -o "$work/library"
test "$("$work/library")" = 4
if [ "${Z_TEST_NATIVE_SOURCE_INSTALL:-0}" = 1 ]; then
    mkdir "$work/source"
    cp -R "$root/bootstrap" "$root/runtime" "$root/tools" "$root/stdlib" "$work/source/"
    tar -czf "$work/source.tar.gz" -C "$work" source
    # The macOS system assembler may invoke its integrated assembler through
    # the Xcode driver. No C frontend is invoked by the Z build.
    mkdir "$work/platform-bin"
    for tool in sh dirname uname mktemp rm mv mkdir cp tar gzip grep sed chmod tr cat; do
        location=$(command -v "$tool")
        ln -s "$location" "$work/platform-bin/$tool"
    done
    if [ "$platform" = darwin ]; then
        for tool in xcrun sw_vers realpath; do
            location=$(command -v "$tool")
            ln -s "$location" "$work/platform-bin/$tool"
        done
    fi
    PATH="$work/platform-bin" Z_RELEASE_BASE_URL="file://$work/missing" \
        Z_SOURCE_ARCHIVE="$work/source.tar.gz" Z_INSTALL_PREFIX="$work/from-source" \
        Z_BIN_DIR="$work/source-bin" sh tools/install.sh >/dev/null
    PATH="$work/platform-bin" "$work/source-bin/z" "$work/example.z" -o "$work/source-example"
    test "$("$work/source-example")" = 42
fi
echo "Native installation passed"
