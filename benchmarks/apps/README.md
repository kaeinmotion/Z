# Application comparison

Three deterministic applications have implementations in z, C and Rust.

- Prime count checks integers through 200,000 using trial division.
- Histogram bins two million generated pixels and prints every bin and the total.
- Grid path computes the minimum right/down path cost on a 512 by 512 grid,
  repeated for 32 cost patterns.

The z versions compile with both the seed and the self-hosted compiler.
The programs use fixed workloads and checked arithmetic guards where needed.

## Reproduce

```bash
make bootstrap-compiler
python3 benchmarks/apps/verify_cases.py
python3 benchmarks/apps/compare.py --runs 7 --output /tmp/z-app-results.json
```

The comparison checks every output against an independent Python reference.
The additional case suite checks two sizes per application, including
single-pixel and one-cell inputs. All four compiler paths must agree.

The benchmark builds with Clang or Rust optimization level 3, native CPU
targeting and thin LTO. z build time includes proof, C emission and native
compilation. The already-built compilers are excluded from build time.
Each executable gets one warmup and seven timed runs in shuffled order.
Times include process startup and output capture. The histogram prints all
bins in every implementation.

## Recorded run

Recorded 2026-12-21 on Apple M1, macOS 15.1, Apple Clang 16.0.0 and Rust
1.100.1. The command was `python3 benchmarks/apps/compare.py --runs 7
--output benchmarks/apps/results-macos-arm64.json`; raw samples and build times
are in [results-macos-arm64.json](results-macos-arm64.json).

| Application | z seed | z self-host | C | Rust |
| --- | ---: | ---: | ---: | ---: |
| Prime count | 77.43 ms | 77.20 ms | 77.35 ms | 77.39 ms |
| Histogram | 5.15 ms | 5.10 ms | 5.27 ms | 5.31 ms |
| Grid path | 13.05 ms | 13.26 ms | 13.21 ms | 13.27 ms |

These are medians from one machine. Small differences can reflect scheduling,
compiler choices and process overhead.

## Agent authoring observation

In this session, the first implementation pass and self-host compatibility fixes
took approximately 3 minutes 39 seconds of elapsed time. The nine source
files, benchmark harness and six additional case checks were completed in
approximately 6 minutes 7 seconds from the start of implementation.

All three full workloads and six additional cases matched the independent
references across all four compiler paths. This is one agent session with
shared design and iterative fixes. It does not measure separate authoring
times per language or establish general agent productivity.
