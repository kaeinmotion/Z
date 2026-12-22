#!/bin/sh
# Assemble and link native output using platform tools.
set -eu
if [ "$#" -ne 2 ]; then
    echo "usage: sh tools/link_native.sh input.s output" >&2
    exit 2
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/z-link.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
case "$(uname -s):$(uname -m)" in
    Darwin:arm64)
        sdk=$(xcrun --sdk macosx --show-sdk-path)
        sdk_version=$(xcrun --sdk macosx --show-sdk-version)
        os_version=$(sw_vers -productVersion)
        /usr/bin/as -arch arm64 -o "$work/program.o" "$1"
        /usr/bin/ld -arch arm64 -platform_version macos "$os_version" "$sdk_version" \
            -syslibroot "$sdk" -o "$work/program" "$work/program.o" -lSystem
        ;;
    Linux:x86_64)
        /usr/bin/as --64 -o "$work/program.o" "$1"
        /usr/bin/ld -pie -e _start --dynamic-linker /lib64/ld-linux-x86-64.so.2 \
            -o "$work/program" "$work/program.o" -lc
        ;;
    *) echo "native linker: unsupported platform" >&2; exit 1 ;;
esac
mv "$work/program" "$2"
