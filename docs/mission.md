# z Project Mission

Build z around practical, sound verification contracts and reliable AI-agent
development. Aim to outperform optimized Rust on repeatable workloads while
keeping installation and self-hosting reliable.

## Priorities

1. **Verification contracts.** Make `requires`, `ensures`, `invariant`,
   `decreases` and `assert` useful for everyday programs. Test accepted and
   rejected programs against independent oracles. Improve counterexamples and
   hints while documenting conservative proof limits.
2. **AI-agent performance.** Reduce failed proof attempts and repair time.
   Evaluate equivalent fixed tasks with the same model, prompts, budgets and
   verification criteria. Record completion, proof acceptance, correctness,
   elapsed time and cost across multiple trials.
3. **Native runtime performance.** Target repeatable wins over optimized Rust
   on fixed, correctness-checked workloads. Record C and Rust baselines,
   compiler versions, flags and individual samples. Publish losses as well
   as wins.

## Goals

- Implement the compiler, runtime, standard library, build tools and tests in z.
- Remove the C seed compiler and C runtime from the development and bootstrap
  path. Keep native platform interfaces only where required, behind documented
  boundaries.
- Provide a supported one-command installation that installs or builds z and
  leaves the compiler ready to use. Document platform requirements and verify
  the command in clean environments.
- Harden parsing, type checking, proof checking, code generation and runtime
  behavior. Reject invalid programs with stable diagnostics and useful
  counterexamples.
- Measure generated program performance against equivalent Rust and C programs
  using correctness-checked workloads. Treat matching or exceeding Rust as a
  benchmark target, and publish reproducible results with compiler versions
  and commands.
- Measure agent performance on fixed programming tasks using completion rate,
  verification success, correctness, time and cost. Improve the language and
  tools against those results.

## Current work

1. Prioritize proof soundness and actionable diagnostics with positive,
   negative and differential tests.
2. Use agent trial failures to improve contracts, library helpers and guidance.
3. Measure optimizer changes against the fixed C and Rust workloads.
4. Maintain the native bootstrap and check both target seeds after compiler
   changes. See [self-hosting](self-hosting.md).
5. Maintain one-command installation and test source fallback on both targets.

## Completion checks

The self-hosting goal is complete when a clean bootstrap can be built from z
sources without a C compiler implementation, successive compiler stages agree,
and the test suite passes. The installation goal is complete when the documented
single command works on each supported platform in a clean environment.

The verification goal requires passing native and independent reference
checks, including rejection tests. The performance targets require published,
repeatable comparisons showing whether z meets or exceeds the baselines.
No performance or correctness advantage is assumed in advance.

Run the relevant checks for each change. A fixed point establishes agreement
for the compiler source and does not establish correctness for every program.

## Current status

The native compiler, verifier, code generators, source exporter and build
coordinator are written in Z. The checked-in assembly seeds bootstrap the
compiler on macOS ARM64 and Linux x86-64. Successive stages are compared
byte for byte. The supported build no longer uses a C compiler implementation
or C runtime. Platform assemblers, linkers and system libraries remain required.
On macOS the system assembler may invoke the Xcode Clang driver for assembly.

The one-command installer supports prebuilt packages and source fallback.
Both paths are exercised in the installation workflow. The native test suite,
including generated arithmetic, capacity and relational cases, runs without
Python through `make native-check`. Independent Python reference checks remain
available through `make native-reference-hardening-check`.

The native frontend still has documented language and diagnostic limits.
See [native bootstrap](native-backend.md). The math library currently limits
absolute value to inputs within 100,000,000 of zero for verification.

[Runtime benchmarks](../benchmarks/apps/README.md) and
[agent studies](../benchmarks/agent-study/README.md) publish correctness and
timing results. Native Z performance varies by workload, and the latest agent
trial is too small to establish a general productivity ranking. Performance
leadership remains an open target.
