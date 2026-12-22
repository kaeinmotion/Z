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

The default build and installer bootstrap the native compiler from generated
assembly and z sources. The native compiler can compile itself, and
`make native-selfhost-check` checks successive stages. The system assembler,
linker and operating-system interfaces remain platform dependencies. See
[native bootstrap](native-backend.md) for supported targets and limits.

The legacy C compiler and C runtime have been removed from the supported
build and repository. C remains a benchmark baseline. The default native build uses a z coordinator and the
default test suite runs without Python. Native language coverage and diagnostics
still need work before they match the legacy implementation. Cross-platform
runtime results are published in [the benchmark reports](../benchmarks/apps/README.md).
Run `make bench-native` to reproduce the comparisons.

The native compiler now includes scalar and slice instruction fusion and
relational bounds for differences of affine values. Regression tests cover
both a newly accepted loop and an invalid invariant. The published native
benchmarks still show a performance gap to Rust. Independent agent trials
include correctness and proof outcomes. The fourth trial records elapsed
authoring time, with unavailable costs explicitly recorded. Constant
postcondition violations can report concrete witnesses for a restricted
zero-argument case. Other proof failures still need richer diagnostics.
