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
clang -Iruntime /tmp/example.c -o /tmp/example
make core-selfhost-check
make selfhost-check
```

The z-written bootstrap currently compiles a restricted scalar subset, including
relative imports, simple functions, local assignments and a bounded counter loop.
The full compiler and prover remain in C. The self-host check requires the
bootstrap to compile its own source and produce identical C in the next stage.
It currently fails while the language implementation is being ported.
The bootstrap includes restricted scalar, contract, loop, slice, and I/O
compilation paths. Generated C requires `-Iruntime`.

`make core-selfhost-check` separately verifies a small, trusted-input
compiler written in z through stages 2–4. It lacks the full language and
proof checker. See [core compiler limitations](bootstrap/CORE_COMPILER.md).
The [self-hosting plan](docs/self-hosting.md) tracks the remaining acceptance
criteria and bootstrap checks.
