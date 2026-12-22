#!/bin/bash
set -euo pipefail
mkdir -p tests/bin
clang -std=c11 -Wall -Wextra -Werror -Iruntime tests/runtime_file_slots.c -o tests/bin/runtime-file-slots
./tests/bin/runtime-file-slots tests/bin/runtime-file-slots-data

echo "=== Running Positive Verification & Execution Tests ==="
./zc tests/valid_program_args.z -o tests/bin/program_args --json > tests/bin/program_args.json
OUT=$(./tests/bin/program_args hello | tr '\n' ' ')
if [ "$OUT" != "2 hello   " ]; then
    echo "FAIL: valid_program_args output was '$OUT', expected '2 hello   '"
    exit 1
fi
echo "PASS: valid_program_args"
./zc tests/valid_pure_to_f64.z -o tests/bin/pure_to_f64 --json > tests/bin/pure_to_f64.json
test "$(./tests/bin/pure_to_f64)" = "2"
echo "PASS: pure to_f64 calls"
./zc tests/valid_host_compile_c.z -o tests/bin/host_compile_c --json > tests/bin/host_compile_c.json
repo_root=$(cd "$(dirname "$0")/.." && pwd)
host_source="$repo_root/tests/bin/native-host-source.c"
host_output="$repo_root/tests/bin/native-host-program"
host_compiler="$repo_root/zc"
(cd /tmp && "$repo_root/tests/bin/host_compile_c" "$host_source" "$host_output" "$host_compiler")
(cd /tmp && PATH="$repo_root:$PATH" "$repo_root/tests/bin/host_compile_c" "$host_source" "$host_output" zc)
OUT=$("$host_output")
if [ "$OUT" != "native host service passed" ]; then
    echo "FAIL: host_compile_c output was '$OUT'"
    exit 1
fi
echo "PASS: Z host_compile_c calls the native compiler service"

./zc tests/valid_binary_search.z -o tests/bin/bsearch --json > tests/bin/bsearch.json
OUT=$(./tests/bin/bsearch)
if [ "$OUT" != "42" ]; then
    echo "FAIL: binary_search output was '$OUT', expected '42'"
    exit 1
fi
echo "PASS: valid_binary_search (output=$OUT)"

./zc tests/valid_dot_product.z -o tests/bin/dot --json > tests/bin/dot.json
OUT=$(./tests/bin/dot)
if [ "$OUT" != "90" ]; then
    echo "FAIL: dot_product output was '$OUT', expected '90'"
    exit 1
fi
echo "PASS: valid_dot_product (output=$OUT)"

./zc tests/valid_structs.z -o tests/bin/structs --json > tests/bin/structs.json
OUT=$(./tests/bin/structs)
if [ "$OUT" != "23" ]; then
    echo "FAIL: valid_structs output was '$OUT', expected '23'"
    exit 1
fi
echo "PASS: valid_structs (output=$OUT)"

./zc tests/valid_recursive_termination.z -o tests/bin/recursive_term --json > tests/bin/recursive_term.json
OUT=$(./tests/bin/recursive_term)
if [ "$OUT" != "0" ]; then
    echo "FAIL: valid_recursive_termination output was '$OUT', expected '0'"
    exit 1
fi
echo "PASS: valid_recursive_termination (output=$OUT)"

./zc tests/valid_mutual_recursion.z -o tests/bin/mutual_recursion --json > tests/bin/mutual_recursion.json
OUT=$(./tests/bin/mutual_recursion)
if [ "$OUT" != "true" ]; then
    echo "FAIL: valid_mutual_recursion output was '$OUT', expected 'true'"
    exit 1
fi
echo "PASS: valid_mutual_recursion (output=$OUT)"

./zc tests/valid_struct_return.z -o tests/bin/struct_return --json > tests/bin/struct_return.json
OUT=$(./tests/bin/struct_return)
if [ "$OUT" != "20" ]; then
    echo "FAIL: valid_struct_return output was '$OUT', expected '20'"
    exit 1
fi
echo "PASS: valid_struct_return (output=$OUT)"

./zc tests/valid_structs.z --ast-json > tests/bin/structs_ast.json
if ! grep -q '"Vec2"' tests/bin/structs_ast.json; then
    echo "FAIL: --ast-json missing Vec2"
    exit 1
fi
echo "PASS: --ast-json canonical AST dump"

./zc tests/valid_stdlib_and_str.z -o tests/bin/stdlib_str --json > tests/bin/stdlib_str.json
OUT=$(./tests/bin/stdlib_str | tr '\n' ' ')
if [ "$OUT" != "z-stdlib-ok 42 " ]; then
    echo "FAIL: valid_stdlib_and_str output was '$OUT', expected 'z-stdlib-ok 42 '"
    exit 1
fi
echo "PASS: valid_stdlib_and_str (imports + stdlib/math.z + str)"

./zc tests/valid_file_io.z -o tests/bin/file_io --json > tests/bin/file_io.json
OUT=$(./tests/bin/file_io | tr '\n' ' ')
if [ "$OUT" != "90 122 52 50 32 55 10 -1 -1 " ]; then
    echo "FAIL: valid_file_io output was '$OUT', expected '90 122 52 50 32 55 10 -1 -1 '"
    exit 1
fi
echo "PASS: valid_file_io (output=$OUT)"

./zc tests/valid_file_output.z -o tests/bin/file_output --json > tests/bin/file_output.json
OUT=$(./tests/bin/file_output | tr '\n' ' ')
if [ "$OUT" != "true true " ]; then
    echo "FAIL: valid_file_output output was '$OUT', expected 'true true '"
    exit 1
fi
if [ "$(cat tests/bin/file_output.txt)" != "z" ]; then
    echo "FAIL: valid_file_output did not write expected bytes"
    exit 1
fi
echo "PASS: valid_file_output (output=$OUT)"

./zc tests/valid_bootstrap_io.z -o tests/bin/bootstrap_io --json > tests/bin/bootstrap_io.json
OUT=$(./tests/bin/bootstrap_io | tr '\n' ' ')
if [ "$OUT" != "7 90 122 " ]; then
    echo "FAIL: valid_bootstrap_io output was '$OUT', expected '7 90 122 '"
    exit 1
fi
echo "PASS: valid_bootstrap_io (output=$OUT)"

./zc tests/valid_bootstrap_lexer.z -o tests/bin/bootstrap_lexer --json > tests/bin/bootstrap_lexer.json
OUT=$(./tests/bin/bootstrap_lexer | tr '\n' ' ')
if [ "$OUT" != "7 1 -1 -1 -1 0 2 4 1 5 -1 " ]; then
    echo "FAIL: valid_bootstrap_lexer output was '$OUT', expected '7 1 -1 -1 -1 0 2 4 1 5 -1 '"
    exit 1
fi
echo "PASS: valid_bootstrap_lexer (output=$OUT)"

./zc tests/valid_bootstrap_token_stream.z -o tests/bin/bootstrap_token_stream --json > tests/bin/bootstrap_token_stream.json
grep -q '"status": "proven"' tests/bin/bootstrap_token_stream.json
OUT=$(./tests/bin/bootstrap_token_stream | tr '\n' ' ')
if [ "$OUT" != "57 " ]; then
    echo "FAIL: valid_bootstrap_token_stream output was '$OUT', expected '57 '"
    exit 1
fi
echo "PASS: valid_bootstrap_token_stream (token IDs and scanner records match)"

clang -std=c11 -D_DEFAULT_SOURCE -O2 -Wall -Wextra -Werror -Isrc tests/lexer_oracle.c src/lexer.c -o tests/bin/lexer_oracle
tests/bin/lexer_oracle tests/lexer_parity.zsrc > tests/bin/lexer_oracle.tokens
./zc tests/lexer_parity.z -o tests/bin/lexer_parity --json > tests/bin/lexer_parity.json
grep -q '"status": "proven"' tests/bin/lexer_parity.json
tests/bin/lexer_parity > tests/bin/lexer_parity.tokens
if ! cmp -s tests/bin/lexer_oracle.tokens tests/bin/lexer_parity.tokens; then
    echo "FAIL: Z scanner token stream differs from C lexer"
    diff -u tests/bin/lexer_oracle.tokens tests/bin/lexer_parity.tokens || true
    exit 1
fi
echo "PASS: bootstrap token stream matches C lexer kinds and locations"

./zc tests/lexer_diff.z -o tests/bin/lexer_diff --json > tests/bin/lexer_diff.json
grep -q '"status": "proven"' tests/bin/lexer_diff.json
python3 tests/verify_lexer_corpus.py

./zc tests/lexer_selfhost_diff.z -o tests/bin/lexer_selfhost_diff --json > tests/bin/lexer_selfhost_diff.json
grep -q '"status": "proven"' tests/bin/lexer_selfhost_diff.json
./tests/bin/lexer_selfhost_diff
echo "PASS: token marks match the C lexer on the self-host source"

./zc tests/valid_bootstrap_lexer_comments.z -o tests/bin/bootstrap_lexer_comments --json > tests/bin/bootstrap_lexer_comments.json
OUT=$(./tests/bin/bootstrap_lexer_comments | tr '\n' ' ')
if [ "$OUT" != "1 0 0 0 1 0 0 1 " ]; then
    echo "FAIL: valid_bootstrap_lexer_comments output was '$OUT', expected '1 0 0 0 1 0 0 1 '"
    exit 1
fi
echo "PASS: valid_bootstrap_lexer_comments (output=$OUT)"

./zc tests/valid_bootstrap_parser.z -o tests/bin/bootstrap_parser --json > tests/bin/bootstrap_parser.json
OUT=$(./tests/bin/bootstrap_parser | tr '\n' ' ')
if [ "$OUT" != "11 true 15 18 2 45 48 19 23 25 28 30 35 37 40 " ]; then
    echo "FAIL: valid_bootstrap_parser output was '$OUT', expected '11 true 15 18 2 45 48 19 23 25 28 30 35 37 40 '"
    exit 1
fi
echo "PASS: valid_bootstrap_parser (output=$OUT)"

./zc tests/valid_bootstrap_program_index.z -o tests/bin/bootstrap_program_index --json > tests/bin/bootstrap_program_index.json
OUT=$(./tests/bin/bootstrap_program_index | tr '\n' ' ')
if [ "$OUT" != "0 34 2 1 1 2 1 1 true 4 9 " ]; then
    echo "FAIL: valid_bootstrap_program_index output was '$OUT', expected '0 34 2 1 1 2 1 1 true 4 9 '"
    exit 1
fi
echo "PASS: valid_bootstrap_program_index (functions=$OUT)"

./zc tests/valid_bootstrap_return.z -o tests/bin/bootstrap_return --json > tests/bin/bootstrap_return.json
OUT=$(./tests/bin/bootstrap_return | tr '\n' ' ')
if [ "$OUT" != "true 63 70 false true 31 33 true 31 33 true 31 33 true 67 69 true 37 42 " ]; then
    echo "FAIL: valid_bootstrap_return output was '$OUT', expected 'true 63 70 false true 31 33 true 31 33 true 31 33 true 67 69 true 37 42 '"
    exit 1
fi
echo "PASS: valid_bootstrap_return (literal span=$OUT)"

./zc tests/valid_bootstrap_typecheck.z -o tests/bin/bootstrap_typecheck --json > tests/bin/bootstrap_typecheck.json
OUT=$(./tests/bin/bootstrap_typecheck | tr '\n' ' ')
if [ "$OUT" != "true false false false false false false false true false false false " ]; then
    echo "FAIL: valid_bootstrap_typecheck output was '$OUT', expected 'true false false false false false false false true false false false '"
    exit 1
fi
echo "PASS: valid_bootstrap_typecheck (valid and invalid types and names)"

./zc tests/valid_bootstrap_emitter.z -o tests/bin/bootstrap_emitter --json > tests/bin/bootstrap_emitter.json
OUT=$(./tests/bin/bootstrap_emitter)
if [ "$OUT" != "true" ]; then
    echo "FAIL: valid_bootstrap_emitter output was '$OUT', expected 'true'"
    exit 1
fi
if [ "$(cat tests/bin/emitted-span-only.txt)" != "42 " ]; then
    echo "FAIL: valid_bootstrap_emitter did not write the requested source span"
    exit 1
fi
echo "PASS: valid_bootstrap_emitter (output=$OUT)"

./zc tests/valid_bootstrap_codegen.z -o tests/bin/bootstrap_codegen --json > tests/bin/bootstrap_codegen.json
OUT=$(./tests/bin/bootstrap_codegen)
if [ "$OUT" != "true" ]; then
    echo "FAIL: valid_bootstrap_codegen output was '$OUT', expected 'true'"
    exit 1
fi
clang -Iruntime -fsyntax-only tests/bin/bootstrap-generated.c
cat > tests/bin/bootstrap-generated-main.c <<'EOF'
#include "bootstrap-literal.c"
int main(void) { return entry() == 42 ? 0 : 1; }
EOF
clang -Iruntime -o tests/bin/bootstrap-literal-exe tests/bin/bootstrap-generated-main.c
./tests/bin/bootstrap-literal-exe
clang -Iruntime -fsyntax-only tests/bin/bootstrap-identity.c
cat > tests/bin/bootstrap-identity-main.c <<'EOF'
#include "bootstrap-identity.c"
int main(void) { return entry(42) == 42 ? 0 : 1; }
EOF
clang -Iruntime -o tests/bin/bootstrap-identity-exe tests/bin/bootstrap-identity-main.c
./tests/bin/bootstrap-identity-exe
clang -Iruntime -fsyntax-only tests/bin/bootstrap-param-expr.c
cat > tests/bin/bootstrap-param-expr-main.c <<'EOF'
#include "bootstrap-param-expr.c"
int main(void) { return inc(41) == 42 ? 0 : 1; }
EOF
clang -Iruntime -o tests/bin/bootstrap-param-expr-exe tests/bin/bootstrap-param-expr-main.c
./tests/bin/bootstrap-param-expr-exe
cat > tests/bin/bootstrap-pair-main.c <<'EOF'
#include "bootstrap-pair.c"
int main(void) { return add(20, 22) == 42 ? 0 : 1; }
EOF
clang -Iruntime -o tests/bin/bootstrap-pair-exe tests/bin/bootstrap-pair-main.c
./tests/bin/bootstrap-pair-exe
echo "PASS: valid_bootstrap_codegen (emitted C passes clang -Iruntime syntax check)"

./zc tests/valid_bootstrap_driver.z -o tests/bin/bootstrap_driver --json > tests/bin/bootstrap_driver.json
OUT=$(./tests/bin/bootstrap_driver)
if [ "$OUT" != "true" ]; then
    echo "FAIL: valid_bootstrap_driver output was '$OUT', expected 'true'"
    exit 1
fi
clang -Iruntime -x c -fsyntax-only tests/bin/driver-output.txt
cat > tests/bin/driver-main.c <<'EOF'
#include "driver-output.txt"
int main(void) { return z_entry() == 42 && z_other() == 7 && z_identity(41) == 41 && z_choose(5, 42) == 42 && z_inc(41) == 42 && z_inc(-999999) == -999998 && z_inc(999999) == 1000000 ? 0 : 1; }
EOF
clang -Iruntime -x c -o tests/bin/driver-main tests/bin/driver-main.c
./tests/bin/driver-main
echo "PASS: valid_bootstrap_driver (parsed source emits valid C)"

./zc bootstrap/zc.z -o tests/bin/zbootstrap --json > tests/bin/zbootstrap.json
./tests/bin/zbootstrap tests/bootstrap_executable.z tests/bin/bootstrap-executable.c
clang -Iruntime -o tests/bin/bootstrap-executable tests/bin/bootstrap-executable.c
result_code=0
./tests/bin/bootstrap-executable || result_code=$?
if [ "$result_code" != 42 ]; then
    echo "FAIL: generated executable returned $result_code, expected 42"
    exit 1
fi
if ./tests/bin/zbootstrap > /dev/null 2>&1; then
    echo "FAIL: zbootstrap accepted missing arguments"
    exit 1
fi
printf 'preserve output\n' > tests/bin/bootstrap-preserved.c
if ./tests/bin/zbootstrap tests/bin/nonexistent-input.z tests/bin/bootstrap-preserved.c > /dev/null 2>&1; then
    echo "FAIL: zbootstrap accepted missing input"
    exit 1
fi
printf 'import "unsupported.z"\ndef main() -> i64:\n    return 0\n' > tests/bin/bootstrap-invalid.z
if ./tests/bin/zbootstrap tests/bin/bootstrap-invalid.z tests/bin/bootstrap-preserved.c > /dev/null 2>&1; then
    echo "FAIL: zbootstrap accepted unsupported top-level syntax"
    exit 1
fi
if [ "$(cat tests/bin/bootstrap-preserved.c)" != "preserve output" ]; then
    echo "FAIL: zbootstrap overwrote output for invalid input"
    exit 1
fi
./tests/bin/zbootstrap tests/bootstrap_calls.z tests/bin/bootstrap-calls.c
clang -Iruntime -Wall -Werror tests/bin/bootstrap-calls.c -o tests/bin/bootstrap-calls
result_code=0
./tests/bin/bootstrap-calls || result_code=$?
if [ "$result_code" != 42 ]; then
    echo "FAIL: bootstrap function calls returned $result_code, expected 42"
    exit 1
fi
./tests/bin/zbootstrap tests/bootstrap_locals.z tests/bin/bootstrap-locals.c
clang -Iruntime -Wall -Werror tests/bin/bootstrap-locals.c -o tests/bin/bootstrap-locals
result_code=0
./tests/bin/bootstrap-locals || result_code=$?
if [ "$result_code" != 42 ]; then
    echo "FAIL: bootstrap locals returned $result_code, expected 42"
    exit 1
fi
./tests/bin/zbootstrap tests/bootstrap_counter.z tests/bin/bootstrap-counter.c
clang -Iruntime -Wall -Werror tests/bin/bootstrap-counter.c -o tests/bin/bootstrap-counter
result_code=0
./tests/bin/bootstrap-counter || result_code=$?
if [ "$result_code" != 10 ]; then
    echo "FAIL: bootstrap counter returned $result_code, expected 10"
    exit 1
fi
./tests/bin/zbootstrap tests/bootstrap_branch.z tests/bin/bootstrap-branch.c
clang -Iruntime -Wall -Werror tests/bin/bootstrap-branch.c -o tests/bin/bootstrap-branch
result_code=0
./tests/bin/bootstrap-branch || result_code=$?
if [ "$result_code" != 10 ]; then
    echo "FAIL: bootstrap branch returned $result_code, expected 10"
    exit 1
fi
./tests/bin/zbootstrap tests/bootstrap_constant_expression.z tests/bin/bootstrap-constant.c
clang -Iruntime -Wall -Werror tests/bin/bootstrap-constant.c -o tests/bin/bootstrap-constant
result_code=0
./tests/bin/bootstrap-constant || result_code=$?
if [ "$result_code" != 42 ]; then
    echo "FAIL: bootstrap constant expression returned $result_code, expected 42"
    exit 1
fi
./tests/bin/zbootstrap tests/bootstrap_general.z tests/bin/bootstrap-general.c
clang -Iruntime -Wall -Werror tests/bin/bootstrap-general.c -o tests/bin/bootstrap-general
result_code=0
./tests/bin/bootstrap-general || result_code=$?
if [ "$result_code" != 42 ]; then
    echo "FAIL: bootstrap general functions returned $result_code, expected 42"
    exit 1
fi
./tests/bin/zbootstrap tests/bootstrap_structured.z tests/bin/bootstrap-structured.c
clang -Iruntime -Wall -Werror tests/bin/bootstrap-structured.c -o tests/bin/bootstrap-structured
result_code=0
./tests/bin/bootstrap-structured || result_code=$?
test "$result_code" = 2
./tests/bin/zbootstrap tests/bootstrap_cli.z tests/bin/bootstrap-cli.c
clang -Iruntime -Wall -Werror tests/bin/bootstrap-cli.c -o tests/bin/bootstrap-cli
result_code=0
test "$(./tests/bin/bootstrap-cli || result_code=$?)" = 'usage: example "input"'
result_code=0
./tests/bin/bootstrap-cli || result_code=$?
test "$result_code" = 1
test "$(./tests/bin/bootstrap-cli a b)" = ready
./tests/bin/zbootstrap tests/bootstrap_cli_call.z tests/bin/bootstrap-cli-call.c
clang -Iruntime -Wall -Werror tests/bin/bootstrap-cli-call.c -o tests/bin/bootstrap-cli-call
test "$(./tests/bin/bootstrap-cli-call a b || true)" = failed
./tests/bin/zbootstrap tests/bootstrap_args_call.z tests/bin/bootstrap-args-call.c
clang -Iruntime -Wall -Werror tests/bin/bootstrap-args-call.c -o tests/bin/bootstrap-args-call
result_code=0
./tests/bin/bootstrap-args-call a b || result_code=$?
test "$result_code" = 3
./tests/bin/zbootstrap bootstrap/io.z tests/bin/bootstrap-io-loop.c
clang -Iruntime -Wall -Werror -fsyntax-only tests/bin/bootstrap-io-loop.c
./tests/bin/zbootstrap tests/bootstrap_structured_contract_valid.z tests/bin/bootstrap-structured-contract-cli.c
clang -Iruntime -Wall -Werror -fsyntax-only tests/bin/bootstrap-structured-contract-cli.c
./tests/bin/zbootstrap tests/bootstrap_decorator_boundary.z tests/bin/bootstrap-decorator-boundary.c
clang -Iruntime -Wall -Werror -fsyntax-only tests/bin/bootstrap-decorator-boundary.c
./tests/bin/zbootstrap tests/bootstrap_typed_input.z tests/bin/bootstrap-typed-functions.c
clang -Iruntime -Wall -Werror -fsyntax-only tests/bin/bootstrap-typed-functions.c
./tests/bin/zbootstrap tests/bootstrap_typed_structured_input.z tests/bin/bootstrap-typed-structured.c
cat >> tests/bin/bootstrap-typed-structured.c <<'EOF'
int main(void) {
    int64_t data[1] = { 7 };
    return z_first(data, 1) != 7 || z_first(data, 0) != 0 ||
        z_update_first(data, 1, 42) != 42 || data[0] != 42 || z_local(0) != 3;
}
EOF
clang -Iruntime -Wall -Werror tests/bin/bootstrap-typed-structured.c -o tests/bin/bootstrap-typed-structured
./tests/bin/bootstrap-typed-structured
cat > tests/bin/bootstrap-pure.z <<'EOF'
@pure
def one() -> i64:
    return 1
@pure
def two() -> i64:
    return one()
def main() -> i64:
    return two()
EOF
./tests/bin/zbootstrap tests/bin/bootstrap-pure.z tests/bin/bootstrap-pure.c
clang -Iruntime -Wall -Werror tests/bin/bootstrap-pure.c -o tests/bin/bootstrap-pure
result_code=0
./tests/bin/bootstrap-pure || result_code=$?
test "$result_code" = 1
cat > tests/bin/bootstrap-impure.z <<'EOF'
@pure
def main() -> i64:
    print("bad")
    return 0
EOF
if ./tests/bin/zbootstrap tests/bin/bootstrap-impure.z tests/bin/bootstrap-preserved.c > /dev/null 2>&1; then
    echo "FAIL: zbootstrap accepted an impure decorated function"
    exit 1
fi
./tests/bin/zbootstrap tests/bootstrap_contract_input.z tests/bin/bootstrap-contract.c
printf '\nint main(void) { return z_inc(41) != 42; }\n' >> tests/bin/bootstrap-contract.c
clang -Iruntime -Wall -Werror tests/bin/bootstrap-contract.c -o tests/bin/bootstrap-contract
./tests/bin/bootstrap-contract
./tests/bin/zbootstrap tests/bootstrap_countdown_input.z tests/bin/bootstrap-countdown.c
printf '\nint main(void) { return z_countdown(5) != 0; }\n' >> tests/bin/bootstrap-countdown.c
clang -Iruntime -Wall -Werror tests/bin/bootstrap-countdown.c -o tests/bin/bootstrap-countdown
./tests/bin/bootstrap-countdown
./tests/bin/zbootstrap tests/bootstrap_relational.z tests/bin/bootstrap-relational.c
printf '\nint main(void) { return z_lower(41, 42) != 41; }\n' >> tests/bin/bootstrap-relational.c
clang -Iruntime -Wall -Werror tests/bin/bootstrap-relational.c -o tests/bin/bootstrap-relational
./tests/bin/bootstrap-relational
if ./tests/bin/zbootstrap tests/bootstrap_relational_invalid.z tests/bin/bootstrap-preserved.c > /dev/null 2>&1; then
    echo "FAIL: zbootstrap accepted an unproven relational postcondition"
    exit 1
fi
./tests/bin/zbootstrap tests/structured_loop_input.txt tests/bin/bootstrap-structured-loop.c
printf '\nint main(void) { return z_count_up() != 9; }\n' >> tests/bin/bootstrap-structured-loop.c
clang -Iruntime -Wall -Werror tests/bin/bootstrap-structured-loop.c -o tests/bin/bootstrap-structured-loop
./tests/bin/bootstrap-structured-loop
./tests/bin/zbootstrap tests/expressions/slice_source_valid.txt tests/bin/bootstrap-slice.c
clang -Iruntime -Wall -Werror tests/bin/bootstrap-slice.c -o tests/bin/bootstrap-slice
result_code=0
./tests/bin/bootstrap-slice || result_code=$?
test "$result_code" = 2
for invalid in oob leak; do
    if ./tests/bin/zbootstrap "tests/expressions/slice_source_${invalid}.txt" tests/bin/bootstrap-preserved.c > /dev/null 2>&1; then
        echo "FAIL: zbootstrap accepted invalid slice case $invalid"
        exit 1
    fi
done
for expression in '(1 / 0)' '(999999999 * 999999999)' '(1 < 2)'; do
    printf 'def main() -> i64:\n    return %s\n' "$expression" > tests/bin/bootstrap-invalid.z
    if ./tests/bin/zbootstrap tests/bin/bootstrap-invalid.z tests/bin/bootstrap-preserved.c > /dev/null 2>&1; then
        echo "FAIL: zbootstrap accepted $expression"
        exit 1
    fi
done
for declaration in 'x: i64 = missing' 'x: f64 = 1' 'x: i64 = x'; do
    printf 'def main() -> i64:\n    %s\n    return x\n' "$declaration" > tests/bin/bootstrap-invalid.z
    if ./tests/bin/zbootstrap tests/bin/bootstrap-invalid.z tests/bin/bootstrap-preserved.c > /dev/null 2>&1; then
        echo "FAIL: zbootstrap accepted $declaration"
        exit 1
    fi
done
./tests/bin/zbootstrap tests/modules/root.z tests/bin/bootstrap-modules.c
clang -Iruntime -Wall -Werror tests/bin/bootstrap-modules.c -o tests/bin/bootstrap-modules
result_code=0
./tests/bin/bootstrap-modules || result_code=$?
if [ "$result_code" != 2 ]; then
    echo "FAIL: nested bootstrap imports returned $result_code, expected 2"
    exit 1
fi
if ./tests/bin/zbootstrap tests/modules/cycle.z tests/bin/bootstrap-preserved.c > /dev/null 2>&1; then
    echo "FAIL: zbootstrap accepted a cyclic import"
    exit 1
fi
mkdir -p tests/bin/bootstrap-deep
for ((i = 0; i < 55; i++)); do
    printf 'import "module%d.z"\n' "$((i + 1))" > "tests/bin/bootstrap-deep/module${i}.z"
done
printf 'def main() -> i64:\n    return 42\n' > tests/bin/bootstrap-deep/module55.z
./tests/bin/zbootstrap tests/bin/bootstrap-deep/module0.z tests/bin/bootstrap-deep.c
clang -Iruntime tests/bin/bootstrap-deep.c -o tests/bin/bootstrap-deep-exe
result_code=0
./tests/bin/bootstrap-deep-exe || result_code=$?
test "$result_code" = 42
cp tests/bootstrap_executable.z tests/bin/bootstrap-same.z
if ./tests/bin/zbootstrap tests/bin/bootstrap-same.z tests/bin/bootstrap-same.z > /dev/null 2>&1; then
    echo "FAIL: zbootstrap overwrote its input"
    exit 1
fi
cmp tests/bootstrap_executable.z tests/bin/bootstrap-same.z
for expression in 'missing(1)' 'identity(1, 2)' 'main()' 'bounded(1)'; do
    printf 'def identity(x: i64) -> i64:\n    return x\ndef bounded(x: i64) -> i64:\n    requires x >= 0\n    return x\ndef main() -> i64:\n    return %s\n' "$expression" > tests/bin/bootstrap-invalid.z
    if ./tests/bin/zbootstrap tests/bin/bootstrap-invalid.z tests/bin/bootstrap-preserved.c > /dev/null 2>&1; then
        echo "FAIL: zbootstrap accepted $expression"
        exit 1
    fi
done
echo "PASS: zbootstrap CLI and generated executable"

for fixture in statements control_flow condition modules expression postfix evaluate evaluate_symbols module_loader file_path counter_loop branches signature statement_scan abi scalar_symbols scalar_body general_scalar scalar_verify ownership slice_expr decrement_loop structured_loop contracts countdown slice_program_verify slice_source typed_calls typed_audit io_loop typed_range; do
    ./zc "tests/valid_bootstrap_${fixture}.z" -o "tests/bin/bootstrap_${fixture}" --json > "tests/bin/bootstrap_${fixture}.json"
done
test "$(./tests/bin/bootstrap_statements | tr '\n' ' ')" = "0 1 3 6 7 8 "
test "$(./tests/bin/bootstrap_control_flow)" = "34"
test "$(./tests/bin/bootstrap_condition | tr '\n' ' ')" = "6 9 22 "
test "$(./tests/bin/bootstrap_modules | tr '\n' ' ')" = "true 64 "
test "$(./tests/bin/bootstrap_expression | tr '\n' ' ')" = "true true true false false false false false true false false true "
test "$(./tests/bin/bootstrap_postfix | tr '\n' ' ')" = "5 5 6 3 3 -1 -1 -1 -1 3 5 "
test "$(./tests/bin/bootstrap_module_loader | tr '\n' ' ')" = "true false false "
test "$(./tests/bin/bootstrap_file_path)" = "true"
test "$(./tests/bin/bootstrap_evaluate | tr '\n' ' ')" = "14 1 -1 -1 -1 -1 "
test "$(./tests/bin/bootstrap_evaluate_symbols | tr '\n' ' ')" = "true 5 7 1 false "
test "$(./tests/bin/bootstrap_counter_loop)" = "true"
test "$(./tests/bin/bootstrap_branches)" = "true"
test "$(./tests/bin/bootstrap_signature | tr '\n' ' ')" = "true true false false true "
test "$(./tests/bin/bootstrap_statement_scan)" = "true"
test "$(./tests/bin/bootstrap_abi)" = "true"
test "$(./tests/bin/bootstrap_scalar_symbols | tr '\n' ' ')" = "1 true 0 false true false true -1 "
test "$(./tests/bin/bootstrap_scalar_body)" = "true"
test "$(./tests/bin/bootstrap_general_scalar | tr '\n' ' ')" = "true true false false false true "
test "$(./tests/bin/bootstrap_scalar_verify)" = "true"
test "$(./tests/bin/bootstrap_ownership | tr '\n' ' ')" = "true true false false false false true true true false true true false false true "
test "$(./tests/bin/bootstrap_slice_expr | tr '\n' ' ')" = "true true false false "
test "$(./tests/bin/bootstrap_decrement_loop)" = "true"
test "$(./tests/bin/bootstrap_structured_loop)" = "true"
test "$(./tests/bin/bootstrap_contracts | tr '\n' ' ')" = "true true "
test "$(./tests/bin/bootstrap_countdown | tr '\n' ' ')" = "true true false "
test "$(./tests/bin/bootstrap_slice_program_verify | tr '\n' ' ')" = "true false false true "
test "$(./tests/bin/bootstrap_typed_calls | tr '\n' ' ')" = "true true true true true "
test "$(./tests/bin/bootstrap_typed_audit | tr '\n' ' ')" = "false false false false false false false false false false "
test "$(./tests/bin/bootstrap_io_loop | tr '\n' ' ')" = "true true false "
test "$(./tests/bin/bootstrap_typed_range | tr '\n' ' ')" = "true true false false false false false false false false false false false "
for fixture in logic logic_classify; do
    ./zc "tests/valid_bootstrap_${fixture}.z" -o "tests/bin/bootstrap_${fixture}" --json > "tests/bin/bootstrap_${fixture}.json"
done
for fixture in typed_structured typed_structured_bad nested nested_bad scalar_range nested_calls structured_calls structured_bool structured_contract typed_while typed_search typed_lookahead mut_call lookahead_search typed_state typed_state_bad; do
    ./zc "tests/valid_bootstrap_${fixture}.z" -o "tests/bin/bootstrap_${fixture}" --json > "tests/bin/bootstrap_${fixture}.json"
done
test "$(./tests/bin/bootstrap_typed_structured | tr '\n' ' ')" = "true true true "
./tests/bin/bootstrap_nested_calls
test "$(./tests/bin/bootstrap_structured_contract | tr '\n' ' ')" = "true "
test "$(./tests/bin/bootstrap_typed_search | tr '\n' ' ')" = "true true false false false false false false false false false false "
clang -Iruntime -Itests/bin -Wall -Werror tests/bootstrap_search_harness.c -o tests/bin/bootstrap-search-harness
./tests/bin/bootstrap-search-harness
test "$(./tests/bin/bootstrap_typed_while | tr '\n' ' ')" = "true true true false false false false false false false false false false "
test "$(./tests/bin/bootstrap_typed_state | tr '\n' ' ')" = "true "
test "$(./tests/bin/bootstrap_typed_state_bad | tr '\n' ' ')" = "true false false false false false "
clang -Iruntime -Itests/bin -Wall -Werror -fsyntax-only tests/bootstrap_typed_state_harness.c
test "$(./tests/bin/bootstrap_lookahead_search | tr '\n' ' ')" = "true "
test "$(./tests/bin/bootstrap_mut_call | tr '\n' ' ')" = "true "
clang -Iruntime -Itests/bin -Wall -Werror -fsyntax-only tests/bootstrap_mut_call_harness.c
test "$(./tests/bin/bootstrap_typed_lookahead | tr '\n' ' ')" = "true true false false false false false false false false false "
clang -Iruntime -Itests/bin -Wall -Werror tests/bootstrap_while_harness.c -o tests/bin/bootstrap-while-harness
./tests/bin/bootstrap-while-harness
test "$(./tests/bin/bootstrap_structured_bool | tr '\n' ' ')" = "true "
clang -Iruntime -Wall -Werror -fsyntax-only tests/bin/bootstrap-structured-bool.c
test "$(./tests/bin/bootstrap_structured_calls | tr '\n' ' ')" = "true "
test "$(./tests/bin/bootstrap_nested | tr '\n' ' ')" = "true true "
clang -Iruntime -Wall -Werror -fsyntax-only tests/bin/bootstrap-structured-calls.c
test "$(./tests/bin/bootstrap_scalar_range | tr '\n' ' ')" = "true true false false false false false false false false false false "
clang -Iruntime -Wall -Werror -fsyntax-only tests/bin/scalar-range-emitted.c
cat > tests/bin/bootstrap-nested-main.c <<'EOF'
#include "z_rt.h"
#include "bootstrap-nested.c"
int main(void) {
    int64_t data[1] = { 9 };
    return z_nested_scalar(2, 3) != 2 || z_nested_scalar(2, -1) != -1 ||
        z_nested_slice(data, 1, 1) != 9 || z_nested_slice(data, 0, 1) != 0;
}
EOF
clang -Iruntime -Wall -Werror tests/bin/bootstrap-nested-main.c -o tests/bin/bootstrap-nested-main
./tests/bin/bootstrap-nested-main
test "$(./tests/bin/bootstrap_nested_bad | tr '\n' ' ')" = "false false false false "
test "$(./tests/bin/bootstrap_typed_structured_bad | tr '\n' ' ')" = "false false false false false false false false false "
test "$(./tests/bin/bootstrap_logic | tr '\n' ' ')" = "true true true true true false false false false false false false true false "
test "$(./tests/bin/bootstrap_logic_classify | tr '\n' ' ')" = "true true "
cat > tests/bin/bootstrap-classify-main.c <<'EOF'
#include "z_rt.h"
#include "bootstrap-classify.c"
int main(void) {
    for (int64_t b = -256; b <= 511; ++b) {
        int64_t expected = b == 9 || b == 10 || b == 13 || b == 32 ? 0 :
            b >= 48 && b <= 57 ? 2 :
            (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || b == 95 ? 1 : 3;
        if (z_classify_byte(b) != expected) return 1;
    }
    return 0;
}
EOF
clang -Iruntime -Wall -Werror tests/bin/bootstrap-classify-main.c -o tests/bin/bootstrap-classify-main
./tests/bin/bootstrap-classify-main
./zc tests/valid_bootstrap_dbm.z -o tests/bin/bootstrap_dbm --json > tests/bin/bootstrap_dbm.json
./zc tests/valid_bootstrap_termination.z -o tests/bin/bootstrap_termination --json > tests/bin/bootstrap_termination.json
test "$(./tests/bin/bootstrap_termination)" = "true"
test "$(./tests/bin/bootstrap_dbm | tr '\n' ' ')" = "true true true true true false true true true true true false true true true true false true true true false false "
clang -Iruntime -std=c11 -Wall -Werror -fsyntax-only tests/bin/bootstrap-abi.c
./zc tests/valid_bootstrap_interval.z -o tests/bin/bootstrap_interval --json > tests/bin/bootstrap_interval.json
test "$(./tests/bin/bootstrap_interval | tr '\n' ' ')" = "true -15 20 false false true 5 11 "
./zc tests/valid_bootstrap_interval.z --emit-c tests/bin/bootstrap_interval.c --json > tests/bin/bootstrap_interval.json
clang -Iruntime -Itests/bin -Wall -Werror -Wno-parentheses-equality tests/bootstrap_interval_harness.c -o tests/bin/bootstrap-interval-harness
./tests/bin/bootstrap-interval-harness
./zc tests/valid_bootstrap_guarded_index.z -o tests/bin/bootstrap_guarded_index --json > tests/bin/bootstrap_guarded_index.json
test "$(./tests/bin/bootstrap_guarded_index | tr '\n' ' ')" = "true "
clang -std=c11 -D_DEFAULT_SOURCE -Iruntime -Itests/bin -Wall -Werror -Wno-parentheses-equality tests/bootstrap_guarded_index_harness.c -o tests/bin/bootstrap-guarded-index-harness
./tests/bin/bootstrap-guarded-index-harness
ZBOOTSTRAP=./tests/bin/zbootstrap sh tests/verify_bootstrap_guarded_call.sh
./zc tests/valid_constant_decreases.z -o tests/bin/constant_decreases --json > tests/bin/constant_decreases.json
test "$(./tests/bin/constant_decreases)" = "10"
echo "PASS: bootstrap frontend helpers"

./zc tests/valid_relational_precond.z -o tests/bin/relational_precond --json > tests/bin/relational_precond.json
OUT=$(./tests/bin/relational_precond)
if [ "$OUT" != "1" ]; then
    echo "FAIL: valid_relational_precond output was '$OUT', expected '1'"
    exit 1
fi
echo "PASS: valid_relational_precond (output=$OUT)"

./zc tests/valid_bootstrap_dbm_incremental.z -o tests/bin/dbm-incremental --json > tests/bin/dbm-incremental.json
test "$(./tests/bin/dbm-incremental)" = "true"

echo "=== Running Negative Proof Rejection Tests ==="
for f in tests/fail_oob.z tests/fail_divzero.z tests/fail_overflow.z \
         tests/fail_uaf.z tests/fail_double_free.z tests/fail_leak.z \
         tests/fail_alias.z tests/fail_missing_return.z \
         tests/fail_free_borrowed.z tests/fail_precond.z tests/fail_late_precondition.z tests/fail_postcond.z \
         tests/fail_file_path_nonvar.z \
         tests/fail_pure.z tests/fail_pure_args.z tests/fail_pure_print.z tests/fail_pure_file_io.z \
         tests/fail_tab.z tests/fail_term.z tests/fail_import_cycle.z \
         tests/fail_recursive_no_decreases.z tests/fail_recursive_no_progress.z \
         tests/fail_recursive_requires.z tests/fail_recursive_while_condition.z \
         tests/fail_recursive_while_invariant.z; do
    if ./zc "$f" --verify-only --json > /dev/null 2>&1; then
        echo "FAIL: $f should have been rejected by the prover!"
        exit 1
    else
        echo "PASS: $f correctly rejected by prover"
    fi
done

sh tests/verify_bootstrap_typed_scan.sh > /dev/null
bash tests/verify_typed_return_scan.sh > /dev/null
bash tests/verify_typed_return_wrappers.sh > /dev/null
ZBOOTSTRAP=./tests/bin/zbootstrap sh tests/verify_struct_program.sh > /dev/null

echo "All positive and negative tests passed!"
