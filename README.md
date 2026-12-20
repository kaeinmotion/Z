# z (`zc`)

**z** is an AI-agent-native, deterministic, formally verified programming language written in C11 with Python-like syntax and C/LLVM `-O3` native performance.

## Why z?
- **Built for AI Agents, Not Humans**:
  - Deterministic semantics (no undefined behavior, no implicit allocations, no GC, no tabs).
  - Machine-readable JSON proof certificates & counterexamples (`--json`).
- **100% Compile-Time Correctness Proof**:
  - Built-in **Difference-Bound Matrix (DBM) + 128-bit Interval Formal Prover** (`src/prover.c`).
  - Statically proves **array/slice bounds**, **integer overflow**, **division by zero**, **`requires`/`ensures` contracts**, **loop `invariant`s**, **`decreases` termination metrics**, and **`assert`ions** before emitting any code.
  - Rejects any unprovable program at compile time with exact counterexample ranges.
- **Zero-Overhead Native Performance**:
  - Because all safety & contract obligations are proven at compile time, **z** emits `restrict`-qualified C11 with `__builtin_assume(...)` hints from proven invariants and compiles with `clang -O3 -march=native -flto`—eliminating all runtime bounds checks, overflow checks, and aliasing ambiguity.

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
