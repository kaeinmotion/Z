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
if [ "$verify" -eq 1 ]; then
    protected=$work/program.s
else
    protected=$output
fi
if ! "$home/driver-$arch" "$input" "$work/program.s" "$protected" > "$work/diagnostic" 2>&1; then
    if [ "$json" -eq 1 ]; then
        code=E_NATIVE_COMPILE
        line=0
        column=0
        phase=0
        native_line=0
        witness=
        {
            IFS= read -r first || :
            case "$first" in
                E_PROOF_POSTCOND)
                    code=$first
                    IFS= read -r line || :
                    IFS= read -r column || :
                    IFS= read -r witness || :
                    case "$line" in ''|*[!0-9]*) line=0 ;; esac
                    case "$column" in ''|*[!0-9]*) column=0 ;; esac
                    case "$witness" in
                        -*) magnitude=${witness#-} ;;
                        *) magnitude=$witness ;;
                    esac
                    case "$magnitude" in ''|*[!0-9]*|0[0-9]*) witness= ;; esac
                    ;;
                E_COMPOSED_FUNCTION|E_COMPOSED_DECLARATION|E_COMPOSED_SOURCE|E_LEX_TAB|E_LEX_INDENT|E_LEX_LIMIT|E_LEX_STRING|E_LEX_NUMBER|E_LEX_DELIMITER|E_LEX_TOKEN)
                    code=$first
                    IFS= read -r line || :
                    IFS= read -r column || :
                    case "$line" in ''|*[!0-9]*) line=0 ;; esac
                    case "$column" in ''|*[!0-9]*) column=0 ;; esac
                    ;;
            esac
            while IFS= read -r entry; do
                case "$entry" in
                    'native compiler: phase')
                        IFS= read -r phase || :
                        case "$phase" in ''|*[!0-9]*) phase=0 ;; esac
                        ;;
                    'native compiler: source line (0 if unavailable)')
                        IFS= read -r native_line || :
                        case "$native_line" in ''|*[!0-9]*) native_line=0 ;; esac
                        ;;
                esac
            done
        } < "$work/diagnostic"
        case "$phase" in
            2) code=E_NATIVE_SCAN; line=$native_line; column=0 ;;
            3) code=E_NATIVE_LOWER; line=$native_line; column=0 ;;
            4) code=E_NATIVE_CALL; line=$native_line; column=0 ;;
            5) code=E_NATIVE_IR; line=$native_line; column=0 ;;
        esac
        case "$code" in
            E_PROOF_POSTCOND)
                if [ -n "$witness" ]; then
                    printf '{"status":"rejected","diagnostics":[{"code":"E_PROOF_POSTCOND","phase":%s,"line":%s,"col":%s,"message":"Constant return violates postcondition","hint":"Correct the return value or postcondition.","counterexample":{"result":%s}}]}\n' "$phase" "$line" "$column" "$witness"
                    exit 1
                fi
                code=E_COMPOSED_FUNCTION
                hint='Check the function types, contracts, loop invariants and supported expressions.'
                ;;
            E_COMPOSED_FUNCTION) hint='Check the function types, contracts, loop invariants and supported expressions.' ;;
            E_COMPOSED_DECLARATION) hint='Check declaration syntax and explicit type annotations.' ;;
            E_COMPOSED_SOURCE) hint='Check source syntax and imports.' ;;
            E_LEX_TAB) hint='Replace indentation tabs with spaces.' ;;
            E_LEX_INDENT) hint='Align indentation with an enclosing block and check nesting depth.' ;;
            E_LEX_LIMIT) hint='Reduce expression size or nesting depth.' ;;
            E_LEX_STRING) hint='Check the string literal and its escape sequences.' ;;
            E_LEX_NUMBER) hint='Use a valid numeric literal within the supported range.' ;;
            E_LEX_DELIMITER) hint='Match each opening delimiter with its closing delimiter.' ;;
            E_LEX_TOKEN) hint='Replace the unexpected character with a valid token.' ;;
            E_NATIVE_SCAN) hint='Check statement structure and native source limits.' ;;
            E_NATIVE_LOWER) hint='Check the indicated statement for unsupported native syntax.' ;;
            E_NATIVE_CALL) hint='Check function calls and native function limits.' ;;
            E_NATIVE_IR) hint='Native code validation failed. Reduce the program to isolate the unsupported construct.' ;;
            *) hint='Check that the input and output paths are accessible and the source is supported.' ;;
        esac
        printf '{"status":"rejected","diagnostics":[{"code":"%s","phase":%s,"line":%s,"col":%s,"message":"Verification failed or source is unsupported","hint":"%s","counterexample":null}]}\n' "$code" "$phase" "$line" "$column" "$hint"
    else
        cat "$work/diagnostic" >&2
    fi
    exit 1
fi
if [ "$verify" -eq 0 ]; then
    sh "$linker" "$work/program.s" "$work/program" >&2
    mv "$work/program" "$output"
fi
if [ "$json" -eq 1 ]; then
    printf '%s\n' '{"status":"proven","diagnostics":[]}'
fi
