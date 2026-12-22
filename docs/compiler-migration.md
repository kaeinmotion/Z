# Compiler migration inventory

This inventory records which compiler behavior still comes from the C seed and
what the current Z bootstrap covers. A passing self-host check proves parity
only for its fixture set; it does not establish full language or CLI parity.

## Compiler components

| Component | C implementation | Z implementation | Current evidence | Replacement gate |
| --- | --- | --- | --- | --- |
| Driver and imports | `src/main.c` | `bootstrap/driver.z`, `bootstrap/composed_driver.z`, `bootstrap/module_loader.z` | `make selfhost-check` checks generated C, stage agreement, selected positive fixtures, and all `tests/fail_*.z` rejection cases. `make rebuild-check` runs `valid_bootstrap_module_loader.z` with the rebuilt compiler. The Z driver supports `--verify-only` with optional `--json`, `--emit-c`, and positional native builds. The CLI tests cover aliases of inputs, imports and outputs. | Match import resolution, output collision behavior, all CLI modes, diagnostics, and exit codes before removing the seed driver. |
| Lexer | `src/lexer.c` | `bootstrap/token_stream.z`, `bootstrap/lexer.z` | `make test` compares token kinds and source locations against the C oracle across all 250 tracked `.z` files, plus diagnostic codes and locations for 14 malformed-input probes. The legacy byte-mark check also covers the self-host source. | Match floating-point range checks, source/token limits, and broader malformed-input mutations before removing the C lexer. |
| Parser | `src/parser.c` | `bootstrap/parser.z`, `bootstrap/typed_scan.z`, `bootstrap/typed_lookahead.z`, `bootstrap/expr_ast.z` | `make test` checks a Z expression AST for precedence, associativity, grouping, unary operators, comparison operator codes, and malformed sequences. `bootstrap/postfix.z::compile_postfix` now converts that AST to the postfix form used by the scalar verifier. Function, statement, struct, call, index, and diagnostic parsing still use token scanners or narrower paths; this is not full parser parity. | Differentially compare complete AST shape and parse diagnostics for every syntax fixture, then implement and integrate statement/block and struct parsing. |
| Type checker | `src/typecheck.c` | `bootstrap/typecheck.z` and `bootstrap/typed_*.z` | Bootstrap typecheck fixtures and composed parity cover a restricted set of types, calls, structs, and control flow. The composed path now supports opaque `u64` parameters, locals, calls, returns, and comparisons. Pure functions may call `to_f64`; pure output and file I/O remain rejected. Unsigned comparisons do not add signed DBM facts; arithmetic remains unsupported. | Match all remaining types, builtins, purity rules, recursive calls, and diagnostic codes/messages across positive and negative fixtures. Extend unsigned proof support without treating `u64` values as signed DBM integers. |
| Prover | `src/prover.c` | `bootstrap/dbm.z`, `bootstrap/interval.z`, `bootstrap/scalar_verify.z`, `bootstrap/slice_program_verify.z`, `bootstrap/composed.z`, and related modules | Z bootstrap checks prove supported expressions, contracts, loops, termination, and ownership cases. The C seed remains the only full verifier; `make verify-san` checks runtime safety and deterministic output, not prover parity. | Compare proof obligations and accept/reject results for the full proof corpus, including arithmetic, loops, recursion, ownership, aliases, and contracts. No Z-only bootstrap until every emitted program is proved by the Z verifier. |
| Code generator | `src/codegen.c` | `bootstrap/emitter.z`, `bootstrap/codegen.z`, `bootstrap/typed_calls.z`, `bootstrap/composed.z` | `make composed-check` and `make selfhost-check` compare generated program behavior on their listed fixtures and reject `tests/fail_*.z`. | Require byte-stable or semantically equivalent output and matching runtime behavior for the full accepted language, including structs, slices, and all builtins. |
| SMT exporter | `src/smt2.c` | Partial: `bootstrap/smt2_expr.z` | `make test` checks Z expression-to-term emission for arithmetic, integer and decimal literals, Boolean operators, precedence, associativity, grouping, unary operators, nested array indexes, field/index chains, slice length, nested calls, and malformed delimiters. String arguments remain unsupported, and the emitter does not walk declarations, contracts, or statement obligations. `make verify-smt` still validates only the C seed exporter. | Extend typed expression parity, then add program declarations and statement/contract traversal in Z. Compare normalized SMT-LIB for all emitted proof conditions before removing the C implementation. |
| Diagnostics and JSON output | `src/main.c` | Partial in `bootstrap/composed_driver.z` | Seed JSON/human diagnostics are tested by existing CLI and hardening tests. The composed driver reports `E_COMPOSED_FUNCTION` with line and column, but does not emit proof certificates. | Match stable codes, source locations, counterexamples, hints, proof certificates, and JSON escaping. |

## Native build boundary

`runtime/z_host.c` is the current platform service for spawning Clang without a
shell. Generated Z code and compiler stages can call `host_compile_c`; the
service is not a replacement for the compiler front end or prover. The seed
runtime in `runtime/z_rt.h` still supplies memory, I/O, argument, and generated
program support. The compiler and exporter resolve imports in
`bootstrap/module_loader.z` and `runtime/path.z`. The Z runtime obtains the
parent path with `file_path`, validates and joins the child bytes in
`path_resolve`, then calls `file_open_bytes`.
Absolute paths replace the whole parent path. The native boundary still
handles file opening, handle lifetime, rewind and file identity.
The obsolete seed builtins `file_open_import` and `file_open_child` have
been removed. Import resolution now lives in `runtime/path.z`. Programs
that used these internal builtins can import that module and call
`runtime_open_child` with a path buffer.

Eight-byte slice allocation, file handle bounds and path byte validation use
checks implemented in `runtime/checks.z`. The checked in `runtime/checks.inc` is generated
by the Z compiler and included by the native runtime. The native interface
still owns aligned allocation, zeroing and failure reporting. The size check
limits allocations to the signed 64-bit addressable range.
Run `make export-runtime` after changing the Z source and
`make runtime-check` to check generated parity and boundary cases.

File-handle slot selection also uses `runtime_free_file_slot` from
`runtime/checks.z`. The native boundary stores and closes the corresponding
OS file handles. The runtime check exercises exhaustion and slot reuse.
The runtime include is extracted by `tools/export_runtime.z`. The shell wrapper
compiles and runs the Z exporter and checks the resulting file.

`make rebuild-check` exercises the modular Z compiler and exporter without
the C frontend in the build directory. The previous Z executable, Clang and
the native runtime remain required. `sh tools/install.sh --from-z` installs
the resulting Z compiler and exporter without installing `zc`. The seed still provides the full CLI,
proof reports and the reference implementation for parity checks.

## Next migration order

1. Finish feature and diagnostic parity fixtures for the parser and type
   checker, then close each mismatch in the Z modules.
2. Port the complete proof pipeline and proof-certificate/diagnostic output to
   Z. Keep the seed available as a differential oracle until parity holds.
3. Finish code-generation and SMT parity, then move the driver onto the Z
   verifier and generator.
4. Replace seed runtime dependencies with Z code and narrow native interfaces;
   validate a clean bootstrap from Z sources.

The current evidence does not satisfy the replacement gates above. This file
is a migration map, not a claim that any C component has been replaced.

## Current arithmetic parity checkpoint

The Z expression checker now propagates bounded ranges through division and
modulo by the literal `2`. The existing division fixture also exercises a
computed midpoint at `999,999,999`, and both bootstrap parity scripts compare
its output against the seed. `tests/fail_divzero_computed.z` checks that a
computed divisor whose interval includes zero is rejected. The migration still
has a relational gap: the seed proves `tests/valid_binary_search.z`, while the
composed compiler rejects it because it cannot preserve the relationship
between the midpoint and the loop bounds after assignment. More generally,
variable-dependent `if` branches inside loops are not yet supported reliably by
the composed path, even when the seed proves each branch and loop invariant.
The composed verifier also rejects a Z float-range checker that carries
mantissa and exponent state through one scan; numeric range parity remains open
until that relational-state gap is addressed.

The Z verifier now supports a loop metric of the form `constant - variable`
when it can prove the variable remains between zero and the constant. It
snapshots the variable and requires a strict increase on every continuing
path. Tests cover stalled, negative and wrong-direction metrics.
