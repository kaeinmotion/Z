#!/bin/sh
set -eu
case "$1" in
    /*) compiler=$1 ;;
    *) compiler=$PWD/$1 ;;
esac
work=$(mktemp -d "${TMPDIR:-/tmp}/z-cli.XXXXXX")
trap 'rm -rf "$work"' EXIT
cp -R tests/modules "$work/"
cp tests/fail_divzero_computed.z "$work/invalid.z"
cd "$work"

reject() {
    status=0
    "$compiler" "$@" > rejected.log || status=$?
    if [ "$status" -ne 1 ]; then
        echo "Expected rejection (exit 1) for $*, got $status" >&2
        exit 1
    fi
}

src=modules/root.z
"$compiler" "$src" --verify-only
"$compiler" "$src" --verify-only --json > result
"$compiler" "$src" --json --verify-only > reversed
cmp result reversed
grep -Fxq '{"status": "proven", "diagnostics": []}' result
reject invalid.z --verify-only --json
grep -q '"status": "rejected"' rejected.log
grep -q 'E_COMPOSED_FUNCTION' rejected.log
reject modules/cycle.z --json --verify-only
grep -q 'E_COMPOSED_SOURCE' rejected.log
printf 'def main(a: i64) -> i64:\n    return a\n' > signature.z
reject signature.z --verify-only --json
grep -q 'E_COMPOSED_DECLARATION' rejected.log
printf 'def main() -> i64:\n    print(file_read_byte(0))\n    return 0\n' > read.z
"$compiler" read.z --verify-only
printf 'def main() -> i64:\n    print(file_read_byte(0) + file_read_byte(0))\n    return 0\n' > unordered.z
reject unordered.z --verify-only --json
grep -q 'E_COMPOSED_FUNCTION' rejected.log
printf '@pure\ndef main() -> i64:\n    print(file_read_byte(0))\n    return 0\n' > pure.z
reject pure.z --verify-only --json
grep -q 'E_COMPOSED_FUNCTION' rejected.log
reject "$src" --json
reject "$src" --verify-only --verify-only
reject "$src" --emit-c
reject "$src" --unknown
reject "$src" --emit-c --bogus
reject "$src" program.c --bogus
test ! -e program.c
test -z "$(ls -A | grep '^-' || true)"

"$compiler" "$src" original.c
"$compiler" "$src" --emit-c "generated file.c"
cmp original.c "generated file.c"
reject invalid.z --emit-c original.c
cmp original.c "generated file.c"
cp "$src" original.z
cp modules/nested/shared.z shared.z
ln -s "$src" root-alias
ln modules/nested/shared.z shared-alias
for alias in root-alias shared-alias; do
    reject "$src" --emit-c "$alias"
    reject "$src" program.c "$alias"
    test ! -e program.c
done
cmp original.z "$src"
cmp shared.z modules/nested/shared.z
ln original.c same
reject "$src" original.c same
cmp original.c "generated file.c"
reject "$src" program.c ./program.c
