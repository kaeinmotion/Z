#!/bin/bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
mkdir -p tests/bin

echo "=== Differential Sanitizer & Determinism Verification ==="
for src in tests/valid_program_args.z tests/valid_host_compile_c.z tests/valid_binary_search.z tests/valid_dot_product.z tests/valid_structs.z \
          tests/valid_struct_return.z tests/valid_recursive_termination.z \
          tests/valid_mutual_recursion.z tests/valid_file_io.z tests/valid_file_output.z \
          tests/valid_bootstrap_io.z tests/valid_bootstrap_lexer.z \
          tests/valid_bootstrap_lexer_comments.z tests/valid_bootstrap_token_stream.z \
          tests/valid_bootstrap_parser.z tests/valid_bootstrap_emitter.z \
          tests/valid_bootstrap_return.z \
          tests/valid_bootstrap_typecheck.z \
          tests/valid_bootstrap_statements.z tests/valid_bootstrap_control_flow.z \
          tests/valid_bootstrap_condition.z tests/valid_bootstrap_modules.z \
          tests/valid_bootstrap_expression.z tests/valid_bootstrap_module_loader.z tests/valid_bootstrap_import_path.z tests/valid_bootstrap_counter_loop.z \
          tests/valid_bootstrap_postfix.z tests/valid_bootstrap_interval.z tests/valid_bootstrap_guarded_index.z \
          tests/valid_bootstrap_evaluate.z tests/valid_constant_decreases.z \
          tests/valid_bootstrap_evaluate_symbols.z tests/valid_bootstrap_branches.z \
          tests/valid_bootstrap_signature.z tests/valid_bootstrap_statement_scan.z tests/valid_bootstrap_abi.z \
          tests/valid_bootstrap_program_index.z \
          tests/valid_bootstrap_scalar_symbols.z tests/valid_bootstrap_scalar_body.z \
          tests/valid_bootstrap_general_scalar.z tests/valid_bootstrap_scalar_verify.z \
          tests/valid_bootstrap_ownership.z tests/valid_bootstrap_slice_expr.z \
          tests/valid_bootstrap_decrement_loop.z tests/valid_bootstrap_structured_loop.z \
          tests/valid_bootstrap_contracts.z tests/valid_bootstrap_countdown.z \
          tests/valid_bootstrap_slice_program_verify.z tests/valid_bootstrap_slice_source.z \
          tests/valid_bootstrap_typed_calls.z tests/valid_bootstrap_typed_audit.z tests/valid_bootstrap_io_loop.z \
          tests/valid_bootstrap_typed_range.z \
          tests/valid_bootstrap_dbm.z \
          tests/valid_bootstrap_logic.z tests/valid_bootstrap_logic_classify.z \
          tests/valid_bootstrap_typed_structured.z tests/valid_bootstrap_typed_structured_bad.z \
          tests/valid_bootstrap_nested.z tests/valid_bootstrap_nested_bad.z tests/valid_bootstrap_scalar_range.z \
          tests/valid_bootstrap_nested_calls.z tests/valid_bootstrap_structured_calls.z tests/valid_bootstrap_structured_bool.z \
          tests/valid_bootstrap_structured_contract.z tests/valid_bootstrap_typed_while.z tests/valid_bootstrap_typed_search.z tests/valid_bootstrap_typed_lookahead.z tests/valid_bootstrap_mut_call.z tests/valid_bootstrap_lookahead_search.z tests/valid_bootstrap_typed_state.z tests/valid_bootstrap_typed_state_bad.z \
          tests/valid_bootstrap_typed_scan.z tests/invalid_bootstrap_typed_scan_mutations.z \
          tests/valid_bootstrap_codegen.z \
          tests/valid_bootstrap_driver.z \
          tests/valid_relational_precond.z; do
    base=$(basename "$src" .z)
    c_out="tests/bin/${base}.c"
    smt_out="tests/bin/${base}.smt2"
    bin_opt="tests/bin/${base}_opt"
    bin_san="tests/bin/${base}_san"

    # 1. Compile with zc (optimized + emit C + emit SMT-LIB2)
    ./zc "$src" --emit-c "$c_out" --emit-smt2 "$smt_out" -o "$bin_opt" --json > "tests/bin/${base}_cert.json"

    # 2. Recompile emitted C with AddressSanitizer + UndefinedBehaviorSanitizer
    clang -std=c11 -O1 -g -fsanitize=address,undefined -fno-omit-frame-pointer \
        -Wno-parentheses-equality -Iruntime "$c_out" runtime/z_host.c -o "$bin_san"

    # 3. Run both and assert identical output & zero sanitizer errors
    if [ "$base" = valid_host_compile_c ]; then
        args=("$root/tests/bin/native-host-source.c" "$root/tests/bin/native-host-program" "$root/zc")
        out_opt=$(cd /tmp && "$root/$bin_opt" "${args[@]}")
        out_san=$(cd /tmp && "$root/$bin_san" "${args[@]}")
    else
        out_opt=$("$bin_opt")
        out_san=$("$bin_san")
    fi
    if [ "$out_opt" != "$out_san" ]; then
        echo "FAIL: output mismatch on $base (opt='$out_opt' vs san='$out_san')"
        exit 1
    fi

    # 4. Verify SMT-LIB2 export was created and non-empty
    if [ ! -s "$smt_out" ]; then
        echo "FAIL: SMT-LIB2 export missing or empty for $base"
        exit 1
    fi

    # 5. Determinism check: running twice produces identical bytes
    if [ "$base" = valid_host_compile_c ]; then
        out_opt2=$(cd /tmp && "$root/$bin_opt" "${args[@]}")
    else
        out_opt2=$("$bin_opt")
    fi
    if [ "$out_opt" != "$out_opt2" ]; then
        echo "FAIL: non-deterministic output on $base"
        exit 1
    fi

    echo "PASS: $base (output=$out_opt, ASan/UBSan clean, SMT2 exported, deterministic)"
done

echo "All differential sanitizer & determinism checks passed!"
