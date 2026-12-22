#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
case "$(uname -s):$(uname -m)" in
    Darwin:arm64) arch=arm64 ;;
    Linux:x86_64) arch=x64 ;;
    *) echo "Native backend unavailable on this platform"; exit 0 ;;
esac
mkdir -p "$root/.z-native"
work=$(mktemp -d "$root/.z-native/build.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
"$root/zexport" "$root/tools/native_$arch.z" "$work/driver.z"
"$root/zbootstrap" "$work/driver.z" "$work/driver.c" "$work/driver"
mv "$work/driver" "$root/.z-native/driver-$arch"
echo "Built native $arch driver"
