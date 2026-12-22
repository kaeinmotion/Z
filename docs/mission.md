# z Project Mission

Build z into a practical, hardened programming language that AI agents can use
reliably and people can install with one command.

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

## Work sequence

1. Establish a passing, reproducible baseline for build, self-host checks,
   hardening tests, installer behavior and benchmark workloads.
2. Make installation one command on the supported platforms and test it in
   clean environments.
3. Inventory each remaining C and Python build component and its observable
   behavior. Add parity fixtures before replacing it.
4. Port the self-host source exporter to z, then migrate the seed compiler
   driver, lexer, parser, type checker, prover and code generator in stages.
   Each stage must build and preserve accepted programs, rejected programs,
   diagnostics and emitted output.
5. Replace the C runtime with z implementations plus small documented native
   platform interfaces. Prove a clean bootstrap without a C compiler
   implementation.
6. Expand hardening and language coverage, then benchmark performance and agent
   task results against fixed C and Rust baselines.

## Completion checks

The self-hosting goal is complete when a clean bootstrap can be built from z
sources without a C compiler implementation, successive compiler stages agree,
and the test suite passes. The installation goal is complete when the documented
single command works on each supported platform in a clean environment.

The performance goals are complete only when published, repeatable benchmarks
show the results. No performance or correctness advantage is assumed in advance.

Each work stage must pass its relevant tests before the next stage begins. The
goal remains active until every completion check above is met.

## Current status

The native compiler, verifier, code generators, source exporter and build
coordinator are written in Z. The checked-in assembly seeds bootstrap the
compiler on macOS ARM64 and Linux x86-64. Successive stages are compared
byte for byte. The supported build no longer uses a C compiler implementation
or C runtime. Platform assemblers, linkers and system libraries remain required.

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
timing results. Native Z remains slower than Rust on the published runtime
workloads, and the latest agent trial is too small to establish a general
productivity ranking. Performance leadership remains an open target.
