#!/bin/sh
# Installed command interface for the native Z compiler.
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
if [ -n "${Z_NATIVE_HOME:-}" ]; then
    home=$Z_NATIVE_HOME
else
    home=$(CDPATH= cd -- "$here/../.z-native" && pwd)
fi
if [ -f "$home/link_native.sh" ]; then
    linker=$home/link_native.sh
else
    linker=$here/link_native.sh
fi
case "$(uname -s):$(uname -m)" in
    Darwin:arm64) arch=arm64 ;;
    Linux:x86_64) arch=x64 ;;
    *) echo "z: unsupported platform" >&2; exit 1 ;;
esac
if [ "$#" -lt 2 ]; then
    echo "usage: z input.z -o output [--json] | z input.z --verify-only [--json]" >&2
    exit 2
fi
input=$1
shift
verify=0
json=0
output=
case "$1" in
    --verify-only) verify=1; shift ;;
    -o)
        [ "$#" -ge 2 ] || { echo "z: missing output" >&2; exit 2; }
        output=$2
        shift 2
        ;;
    *) echo "z: expected -o or --verify-only" >&2; exit 2 ;;
esac
if [ "$#" -eq 1 ] && [ "$1" = --json ]; then
    json=1
elif [ "$#" -ne 0 ]; then
    echo "z: unexpected arguments" >&2
    exit 2
fi
if [ "$verify" -eq 0 ] && [ -d "$output" ]; then
    echo "z: output must be a file" >&2
    exit 2
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/z-compile.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
build_error() {
    if [ "$json" -eq 1 ]; then
        printf '{"status":"error","diagnostics":[{"code":"%s","message":"%s","hint":"%s"}]}\n' "$1" "$2" "$3"
    else
        printf 'z: %s\n' "$2" >&2
    fi
}
if [ "$verify" -eq 1 ]; then
    protected=$work/program.s
else
    protected=$output
fi
if ! "$home/driver-$arch" "$input" "$work/program.s" "$protected" > "$work/diagnostic" 2>&1; then
    if [ "$json" -eq 1 ]; then
        if ! "$home/zdiagnostic" "$work/diagnostic" > "$work/report"; then
            echo "z: could not format compiler diagnostics" >&2
            exit 1
        fi
        tr -d '\n' < "$work/report"
        printf '\n'
    else
        cat "$work/diagnostic" >&2
    fi
    exit 1
fi
if [ "$verify" -eq 0 ]; then
    if ! sh "$linker" "$work/program.s" "$work/program" >&2; then
        build_error E_LINK "Assembly or linking failed" "Check the platform assembler and linker."
        exit 1
    fi
    if ! mv "$work/program" "$output"; then
        build_error E_OUTPUT "Could not write the output file" "Check the output directory and permissions."
        exit 1
    fi
fi
if [ "$json" -eq 1 ]; then
    printf '%s\n' '{"status":"proven","diagnostics":[]}'
fi
