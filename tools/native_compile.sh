#!/bin/sh
# Experimental native backend for the supported scalar subset.
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
if [ "$#" -ne 2 ]; then
    echo "usage: sh tools/native_compile.sh input.z output" >&2
    exit 2
fi
if [ -d "$2" ]; then
    echo "native compiler: output must be a file" >&2
    exit 1
fi
if [ -e "$2" ] && [ "$1" -ef "$2" ]; then
    echo "native compiler: output aliases input" >&2
    exit 1
fi
case "$(uname -s):$(uname -m)" in
    Darwin:arm64) arch=arm64 ;;
    Linux:x86_64) arch=x64 ;;
    *) echo "native compiler: unsupported platform" >&2; exit 1 ;;
esac
driver="$root/.z-native/driver-$arch"
if [ ! -x "$root/zbootstrap" ] || [ ! -x "$driver" ]; then
    echo "native compiler: run make native-tools first" >&2
    exit 1
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/z-native.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
cp "$1" "$work/input.z"
if ! "$driver" "$work/input.z" "$work/program.s" "$root/zbootstrap"; then
    echo "native compiler: verification failed or source uses an unsupported feature" >&2
    exit 1
fi
sh "$root/tools/link_native.sh" "$work/program.s" "$work/program"
mv "$work/program" "$2"
