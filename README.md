# z (`zc`)

**z** is an AI-agent-native, deterministic, formally verified programming language written in C11 with Python-like syntax and C/LLVM `-O3` native performance.

## Why z?
- **Built for AI Agents, Not Humans**:
  - Deterministic semantics (no undefined behavior, no implicit allocations, no GC, no tabs).
  - Machine-readable JSON proof certificates & counterexamples (`--json`).
- **Compile-Time Safety and Contract Proofs**:
  - Built-in **Difference-Bound Matrix (DBM) + 128-bit Interval Formal Prover** (`src/prover.c`).
  - Proves supported **array/slice bounds**, **integer overflow**, **division by zero**, **`requires`/`ensures` contracts**, **loop `invariant`s**, **loop and recursive-function `decreases` metrics**, and **`assert`ions** before emitting code.
  - Rejects unprovable programs with structured diagnostics and counterexample ranges when the prover can derive them.
- **Zero-Overhead Native Performance**:
  - Once its supported safety and contract obligations are proven, **z** emits `restrict`-qualified C11 with `__builtin_assume(...)` hints from proven invariants and compiles with `clang -O3 -march=native -flto`.

## Quick Start

```bash
# Build the compiler
make

# Run positive + negative proof test suite
make test

# Run benchmarks (z vs C -O3, plus Rust source)
make bench

# Compile & verify with JSON proof certificate
./zc tests/valid_binary_search.z -o bsearch --json
./bsearch
```

## Bootstrap development

```bash
make bootstrap-compiler
./zbootstrap tests/bootstrap_executable.z /tmp/example.c
clang -std=c11 -D_DEFAULT_SOURCE -Iruntime /tmp/example.c -o /tmp/example
make core-selfhost-check
make selfhost-check
```

The compiler is implemented in z and can compile its own source to C.
The C implementation of `zc` provides the initial seed. The generated
programs use the C runtime in `runtime/z_rt.h`.

`make selfhost-check` builds successive compiler stages, compares their
generated C, and checks positive and negative programs. The checked-in
`bootstrap/selfhost.z` is generated from the modular sources with
`python3 tools/export_selfhost.py`. See [self-hosting](docs/self-hosting.md)
for the bootstrap procedure and current scope.

`make core-selfhost-check` separately tests the historical scalar compiler.
See [core compiler limitations](bootstrap/CORE_COMPILER.md).
