# AGENTS.md — Writing Verified **z** Code

This repository hosts **z** (`zc`), an AI-agent-native, deterministic, formally verified programming language with Python-like syntax that compiles to `restrict`-qualified C11 + `clang -O3 -march=native -flto`.

## Project Mission

The project is moving toward a compiler, runtime, standard library, build tools,
and tests implemented in z. New compiler and tooling work should be written in z
when the current language and platform interfaces support it. Keep remaining C
seed and runtime dependencies explicit, and add parity checks when replacing
them. The user installation path should take one command. Measure performance
and AI-agent task results against fixed Rust and C baselines. Rust performance
leadership is a target to demonstrate with repeatable benchmarks, not an assumed
claim. See [docs/mission.md](docs/mission.md) for the staged plan and completion
checks.

## Core Workflow for AI Agents

Always compile and verify with `--json` so you get machine-readable proof certificates, exact counterexample ranges, and actionable `hint` fields:

```bash
./zc path/to/program.z --verify-only --json
./zc path/to/program.z -o out_bin --json
```

Useful inspection flags:
- `--ast-json`: Emit the canonical typed AST as JSON (structs, functions, params, purity, contract counts).
- `--emit-c <out.c>`: Inspect the generated `restrict` + `Z_ASSUME` C11 code.
- `--emit-smt2 <out.smt2>`: Export verification conditions in SMT-LIB2 format for external solvers (`z3`, `cvc5`).

## Hard Rules (Enforced at Compile Time)

1. **Indentation**: Spaces only. Tabs are rejected (`E_LEX_TAB`).
2. **Explicit Types on Signatures**: Every parameter and return type must be annotated (`i64`, `u64`, `f64`, `bool`, `void`, `slice[T]`, `mut slice[T]`, or a `struct`).
3. **Contracts & Proofs**:
   - Use `requires <cond>` for preconditions on parameters and slice lengths.
   - Use `ensures <cond>` (with `result` referring to the return value) for postconditions.
   - Use `invariant <cond>` inside `while` / `for` loops to help the DBM + 128-bit interval prover establish bounds and preservation.
   - Use `decreases <expr>` on `while` loops to prove termination.
   - Recursive functions must declare a function-level `decreases <integer expr>` clause after their contracts. The prover checks that the metric is nonnegative and strictly decreases at every recursive call, including calls in `requires`, `while` conditions, and `while` invariants.
   - Use `file_open(path)`, `file_read_byte(handle)`, and `file_close(handle)` for byte-oriented input. `file_read_byte` returns bytes 0 through 255, or -1 for EOF or an invalid handle. File I/O is unavailable in `@pure` functions.
   - Use `assert <cond>` for statically proven intermediate facts.
4. **Memory Safety & Aliasing (Linear Ownership)**:
   - Slices allocated via `alloc_i64(n)` / `alloc_f64(n)` are `OWN_ALIVE` and **must** be freed exactly once with `free_slice(s)` on every path before returning (`E_PROOF_LEAK`, `E_PROOF_DOUBLE_FREE`).
   - Do not index, take `len()`, or pass a slice after freeing it (`E_PROOF_UAF`).
   - Do not free a borrowed slice parameter (`E_PROOF_FREE_BORROWED`).
   - Never pass the same slice to a `mut slice[T]` parameter alongside another slice argument (`E_PROOF_ALIAS` — guarantees soundness of `Z_RESTRICT`).
5. **Purity (`@pure`)**:
   - `@pure` functions cannot call `print()`, allocate, mutate slices, or call non-`@pure` functions (`E_PURE`).
6. **Control Flow**:
   - Every reachable path in a non-`void` function must end in `return` (`E_PROOF_MISSING_RETURN`).

## Self-Correction Loop

When `zc --json` returns `"status": "rejected"`, inspect each diagnostic:
- `code`: e.g. `E_PROOF_BOUNDS`, `E_PROOF_OVERFLOW`, `E_PROOF_DIVZERO`, `E_PROOF_TERM`, `E_PROOF_UAF`, `E_PROOF_LEAK`, `E_PROOF_ALIAS`, `E_PROOF_PRECOND`, `E_PROOF_POSTCOND`
- `counterexample`: exact proven interval witness showing why the proof failed
- `hint`: concrete edit to fix the contract, invariant, or ownership bug

Fix the reported obligation and re-run until `"status": "proven"`.

## Build & Verify Commands

```bash
make                         # Bootstrap native z tools
make test hardening-check    # Run native acceptance and rejection checks
make native-selfhost-check   # Compare successive compiler stages
make native-check            # Run extended checks, requires Python
make bench                   # Compare z, C and Rust
```

## Bootstrap lessons

- Assemble and execute generated native code. Proving the z implementation
  alone does not validate its emitted code.
- Keep module inputs protected from output truncation, including imported files
  and alternate paths to the same file.
- Run `make selfhost-check` to verify stage-2/stage-3 agreement. The current
  standalone compiler now passes this check through stage 4.
- Keep restricted core fixed-point checks separate from full self-host checks.
  Matching generated C does not establish verification of arbitrary z input.
- Update rejection fixtures when adding language support, and exercise both
  successful and rejected generated programs.
- Treat decorators as part of the following definition when slicing source.
  Pure range loops must recognize the reserved `range` syntax without allowing
  user-defined functions to shadow it.
- Check generated interval operations against concrete values of both signs.
  The bootstrap uses C-style integer division and remainder.
- Guarded indexing facts must expire at branch exits. Reject noncanonical or
  oversized literals before emitting them as C.
- Run stage comparisons and negative proof tests when the full bootstrap
  becomes able to compile itself. A restricted compiler fixed point alone
  does not establish full language verification.

- Regenerate both native seeds after changing compiler sources. Run
  `sh tools/refresh_native_seed.sh` and, on macOS ARM64,
  `sh tools/refresh_x64_seed_from_arm64.sh`. Verify both targets in CI.
- Count incoming branch edges before removing short-circuit blocks.
- Test lexical diagnostics against byte offsets in the flattened source.
  Include tabs, invalid indentation, numeric overflow and mismatched delimiters.
- Package the Z diagnostic formatter with every native compiler and exercise
  both prebuilt and source installs. Test phase-only diagnostic streams.
- Preserve callee-saved registers in both generated function frames and the
  native process entry frame. Exercise recursive calls and runtime helpers.
- Run `make native-selfhost-check` after exporter or import changes.
- Size lexer parity buffers for the full generated self-host source; its size
  can grow beyond the original 200 KB fixture allocation.
- Exercise both prebuilt and source-fallback installs. The prebuilt path must
  work with Git, Make and Clang absent from `PATH`.
- Keep grouping sentinels outside the postfix operator-code range, and assert
  each comparison's exact AST operator code; a wrong code can preserve tree
  shape while changing proof meaning.
- Check assertions against the current proof state before assuming them.
  Test signed remainder bounds and reordered loop contracts, including duplicate
  decreases clauses and false invariants.
- Link the native host interface in sanitizer builds. Installers must use a
  published package or previous Z compiler and never silently build the C seed.
- Keep the default build and test targets on the Z compiler. Runtime exporter
  tests must protect input files from output aliases.
- Check both generated C and native output paths against every loaded module.
  Run the same CLI tests with the modular, stage 3 and clean rebuilt compilers.
- Rebuild modular sources with `make native-tools`. Keep the previous native
  compiler capable of reading all changed z source.
- Include Z runtime modules in exporter dependencies and clean rebuilds.
  Test path resolution at the 4095-byte limit and reject embedded NUL bytes.
