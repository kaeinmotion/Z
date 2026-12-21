# z

## What is z?

z is a statically typed programming language with Python-like syntax that
compiles to native code. You can write contracts alongside your functions
and have the compiler prove them before the program runs. It also checks
for integer overflow, division by zero, out-of-bounds slice access and
ownership errors.

## How to write z

Use spaces for indentation and declare each parameter and return type.
This example inverts an 8-bit color channel. Save it as `invert.z`.

```python
@pure
def invert(channel: i64) -> i64:
    requires 0 <= channel and channel <= 255
    ensures 0 <= result and result <= 255
    return 255 - channel

def main() -> i64:
    print(invert(64))
    return 0
```

`@pure` marks a function with no side effects. The compiler checks that
callers meet the `requires` condition and that the function satisfies
`ensures` for every allowed input.

```sh
z invert.z -o invert --json
./invert
```

The program prints `191`. Change the call to `invert(256)` and the compiler
rejects it with `E_PROOF_PRECOND` because the input exceeds 255.

## z architecture

```text
z source → Lexer and parser → Type checker → Prover
                                               ├─ JSON proof results and diagnostics
                                               └─ C11 → Clang → Native executable
```

The prover tracks numeric ranges and relationships between variables.
It uses loop invariants to check bounds, decreasing values to prove
termination and ownership rules to track allocated slices.

The `z` command runs `zc`, the C seed compiler. A second compiler,
`zbootstrap`, is written in z and can compile its own source. The
[bootstrap process](docs/self-hosting.md) still uses `zc` for the first
build and a C runtime for native programs.

## Performance comparison

The table shows median execution times across seven runs on an Apple M1
with macOS 15.1, Apple Clang 16.0.0 and Rust 1.100.1. Lower is faster.

| Workload | z (zc) | z (zbootstrap) | C | Rust |
| --- | ---: | ---: | ---: | ---: |
| Count primes through 200,000 | 78.30 ms | 77.95 ms | 78.27 ms | 78.40 ms |
| Histogram of 2 million pixels | 4.93 ms | 5.18 ms | 4.86 ms | 4.97 ms |
| Minimum path on a 512 × 512 grid, 32 repetitions | 13.33 ms | 13.29 ms | 13.36 ms | 13.42 ms |

Every run matched an independent reference. Timing includes process startup
and output capture. Compilation is measured separately. Small differences
on one machine can reflect run-to-run variation.

[Benchmark methodology and reproduction steps](benchmarks/apps/README.md) · [Raw timings](benchmarks/apps/results-macos-arm64.json)
