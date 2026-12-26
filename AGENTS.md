# AGENTS.md

This repository hosts z, a statically typed language with Python-like syntax.
The native compiler and verifier are written in z and emit ARM64 or x86-64
assembly. Platform assemblers, linkers and system libraries remain required.

## Project Mission

Keep the compiler, runtime policy, standard library, build tools and tests in
z. Keep native platform interfaces explicit. Verify clean bootstrap and
installation on macOS ARM64 and Linux x86-64. Measure runtime and agent
performance against fixed C and Rust baselines. See
[docs/mission.md](docs/mission.md) for current goals and limitations.

For standalone programs, see [the verified quickstart](docs/agent-quickstart.md).

## Core Workflow for AI Agents

Use the native CLI and inspect its JSON result. From a checkout run

```sh
make
sh tools/z_native.sh path/to/program.z --verify-only --json
sh tools/z_native.sh path/to/program.z -o out_bin --json
./out_bin
```

The installed command is `z`. Diagnostics include a code and hint and may
include a source location or counterexample. Some proof failures report the
function location and have no concrete witness. Check the exit status and
execute generated programs as well as checking proof results.

Prefer `for i in range(0, n)` for bounded iteration. Put `invariant` clauses
first in the loop body to track updated variables against the index. Use `while`
with invariants and a decreasing measure when the iteration needs them. For bounded
frequency counts, build a histogram in one pass. See `stdlib/histogram.z` for
checked bin updates. Track both a best value and its index when that avoids
proving an indexed access
through a changing index. This pattern was verified in the trial 6 follow-up.

```z
best: i64 = 0
frequency: i64 = 0
for i in range(0, len(counts)):
    n: i64 = counts[i]
    if n > frequency:
        best = i
        frequency = n
```

## Verification Rules

- Use spaces for indentation and annotate function parameters and return types.
- Use `requires` and `ensures` for function contracts, and `assert` for
  facts that must already be provable.
- Supply invariants and `decreases` for `while` loops. Recursive functions
  require a decreasing integer measure.
- Free owned slices exactly once on every return path. Do not free borrowed
  slices, access freed slices or alias a mutable slice argument.
- `@pure` functions cannot perform I/O, allocate or mutate slices.
- Integer division and remainder follow C-style truncation toward zero.
- The native frontend supports a subset of z. Check
  [docs/native-backend.md](docs/native-backend.md) for current limits.
- Use `for` indices directly where possible. Prove slice indices and guard
  arithmetic on unconstrained slice values before adding or multiplying.

## Build & Verify Commands

```sh
make native-check                     # Full native suite without Python
make native-reference-hardening-check # Additional Python reference checks
make bench-native                     # Requires Python, Clang and Rust
```

## Bootstrap lessons

- Assemble and execute generated native code. Proving the z implementation
  alone does not validate its emitted code.
- Keep module inputs protected from output truncation, including imported files
  and alternate paths to the same file.
- Run `make native-selfhost-check` to verify stage-2/stage-3 agreement.
- Keep restricted core fixed-point checks separate from full self-host checks.
  Matching generated assembly does not establish verification of arbitrary z input.
- Update rejection fixtures when adding language support, and exercise both
  successful and rejected generated programs.
- Treat decorators as part of the following definition when slicing source.
  Pure range loops must recognize the reserved `range` syntax without allowing
  user-defined functions to shadow it.
- Check generated interval operations against concrete values of both signs.
  The bootstrap uses C-style integer division and remainder.
- Guarded indexing facts must expire at branch exits. Reject noncanonical or
  oversized literals before emitting native assembly.
- Run stage comparisons and negative proof tests when changing the bootstrap.
  A compiler fixed point alone does not establish full language verification.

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
- Installers must use a published package or previous Z compiler. Protect
  unrelated installation directories and launchers during upgrades.
- Keep the default build and test targets on the Z compiler. Runtime exporter
  tests must protect input files from output aliases.
- Check native output paths against every loaded module. Run CLI tests with
  clean rebuilt compilers.
- Rebuild modular sources with `make native-tools`. Keep the previous native
  compiler capable of reading all changed z source.
- Include Z runtime modules in exporter dependencies and clean rebuilds.
  Test path resolution at the 4095-byte limit and reject embedded NUL bytes.
- Match slice stores only when no branch enters the fused instructions. Preserve null and bounds checks and the store result.
- Test floating-point expressions with nested groups and unary signs against an
  independent oracle. Treat unlowerable expressions as errors before emitting
  integer operations on floating-point bit patterns.
- Check range invariants at entry and after the implicit increment, including
  on continue paths. Derive contract indentation from the loop statement.
- Check accepted postconditions against an independent finite domain oracle.
  Compile and run examples shown to agents, and compare repeated trials only
  when compiler, guidance, library and task fingerprints agree.
- Measure native instruction changes against paired workloads. A removed move
  alone does not establish a runtime speedup.
- Test proof comparison constants on both sides of the DBM limit. Its
  infinity sentinel must never be treated as a finite bound.
