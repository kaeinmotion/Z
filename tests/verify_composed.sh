#!/bin/bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
work=$(mktemp -d "${TMPDIR:-/tmp}/z-composed.XXXXXX")
trap 'rm -rf "$work"' EXIT

sh tests/test_bootstrap_cli.sh ./zcomposed
./zcomposed tests/bootstrap_executable.z "$work/bootstrap.c" "$work/bootstrap"
bootstrap_status=0
"$work/bootstrap" || bootstrap_status=$?
test "$bootstrap_status" -eq 42

for input in tests/bootstrap_executable.z tests/valid_bootstrap_abi.z tests/valid_bootstrap_branches.z \
    tests/valid_pure_to_f64.z \
    tests/valid_bootstrap_codegen.z tests/valid_bootstrap_control_flow.z \
    tests/valid_bootstrap_counter_loop.z tests/valid_bootstrap_counter_proofs.z \
    tests/valid_bootstrap_dbm_incremental.z tests/valid_bootstrap_decrement_loop.z \
    tests/valid_bootstrap_guarded_call.z tests/valid_bootstrap_io.z \
    tests/valid_bootstrap_file_path.z tests/valid_bootstrap_import_path.z tests/valid_runtime_path.z \
    tests/valid_bootstrap_statements.z tests/valid_structs.z tests/valid_struct_return.z \
    tests/valid_recursive_termination.z tests/valid_mutual_recursion.z tests/valid_composed_loops.z \
    tests/valid_composed_division.z tests/valid_composed_dynamic_alloc.z tests/valid_program_args.z \
    tests/valid_host_compile_c.z tests/valid_composed_u64_passthrough.z; do
    ./zc "$input" -o "$work/reference" --json > "$work/reference.json"
    grep -q '"status": "proven"' "$work/reference.json"
    ./zcomposed "$input" "$work/generated.c"
    clang -std=c11 -D_DEFAULT_SOURCE -Wno-parentheses-equality -O2 -Iruntime "$work/generated.c" runtime/z_host.c -o "$work/generated"
    reference_status=0
    generated_status=0
    if [ "$input" = tests/valid_host_compile_c.z ]; then
        args=("$work/native-host-source.c" "$work/native-host-program" "$root/zc")
        (cd /tmp && "$work/reference" "${args[@]}" > "$work/reference.out") || reference_status=$?
        (cd /tmp && "$work/generated" "${args[@]}" > "$work/generated.out") || generated_status=$?
    else
        "$work/reference" > "$work/reference.out" || reference_status=$?
        "$work/generated" > "$work/generated.out" || generated_status=$?
    fi
    test "$reference_status" -eq "$generated_status"
    cmp "$work/reference.out" "$work/generated.out"
    if [ "$input" = tests/valid_composed_u64_passthrough.z ]; then
        ./zc "$input" --emit-c "$work/u64-seed.c" --json > "$work/u64-seed.json"
        grep -q '"status": "proven"' "$work/u64-seed.json"
        for compiler in seed composed; do
            if [ "$compiler" = seed ]; then
                source="$work/u64-seed.c"
            else
                source="$work/generated.c"
            fi
            clang -std=c11 -D_DEFAULT_SOURCE -Wno-parentheses-equality -O2 -Iruntime \
                -Dmain=z_generated_entry -c "$source" -o "$work/u64-$compiler.o"
            clang -std=c11 -D_DEFAULT_SOURCE -Iruntime tests/u64_harness.c \
                "$work/u64-$compiler.o" runtime/z_host.c -o "$work/u64-$compiler-check"
            "$work/u64-$compiler-check"
        done
    fi
    if [ "$input" = tests/valid_composed_division.z ]; then
        printf '10\n499999999\n' > "$work/division.expected"
        cmp "$work/division.expected" "$work/reference.out"
        cmp "$work/division.expected" "$work/generated.out"
    fi
done

for input in tests/fail_*.z; do
    if ./zcomposed "$input" "$work/rejected.c" > "$work/rejected.log"; then
        echo "Compositional compiler accepted invalid input: $input" >&2
        exit 1
    fi
    if [ "$input" = tests/fail_divzero_computed.z ]; then
        printf 'E_COMPOSED_FUNCTION\n2\n1\n' > "$work/rejection.expected"
        cmp "$work/rejection.expected" "$work/rejected.log"
    fi
done
echo "Compositional compiler smoke checks passed."
