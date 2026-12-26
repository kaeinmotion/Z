# Application comparison

Three deterministic applications have implementations in z, C and Rust.

- Prime count checks integers through 200,000 using trial division.
- Histogram bins two million generated pixels and prints every bin and the total.
- Grid path computes the minimum right/down path cost on a 512 by 512 grid,
  repeated for 32 cost patterns.

The z versions compile with both the seed and the self-hosted compiler.
The programs use fixed workloads and checked arithmetic guards where needed.

## Reproduce

    make native-tools
    python3 benchmarks/apps/verify_cases.py
    python3 benchmarks/apps/compare_native.py --runs 7 --output /tmp/z-app-results.json

The comparison checks every output against an independent Python reference.
Each executable gets one warmup and seven timed runs in shuffled order.
Times include process startup and output capture. The C and Rust baselines
use native CPU optimization and thin LTO.

## Recorded run

On 2026-12-22, the benchmark ran at [`726dbef`](https://github.com/kaeinmotion/Z/commit/726dbef34a07af42dbac2ba91bf57afcce59e512)
on an Apple M1 with macOS 15.1, Apple Clang 16.0.0 and Rust 1.100.1.
The [run data](results-macos-arm64.json) includes all 84 timed samples,
build times, compiler flags and tool versions.

| Application | z seed | z self-host | C | Rust |
| --- | ---: | ---: | ---: | ---: |
| Prime count | 228.22 ms | 242.02 ms | 224.01 ms | 183.14 ms |
| Histogram | 13.98 ms | 16.10 ms | 15.91 ms | 15.27 ms |
| Grid path | 39.04 ms | 37.42 ms | 47.00 ms | 39.38 ms |

Timings varied substantially on this machine. For example, the seven z seed
prime-count runs ranged from 127.74 to 355.51 ms. Treat the medians as a
snapshot of this run. The sample spread makes language rankings unreliable.

## Z compiler comparison

The [self-hosted run](results-selfhost-macos-arm64.json) records seven samples
per implementation on macOS arm64 at commit `bd75c4a`. All outputs matched the
reference. Median times in milliseconds were as follows.

| Application | z self-host | C | Rust |
| --- | ---: | ---: | ---: |
| Prime count | 78.57 | 78.09 | 78.43 |
| Histogram | 5.09 | 4.98 | 5.44 |
| Grid path | 13.10 | 13.15 | 13.28 |

These measurements do not establish a consistent performance lead.

## Agent authoring observation

In this session, the first implementation pass and self-host compatibility fixes
took approximately 3 minutes 39 seconds of elapsed time. The nine source
files, benchmark harness and six additional case checks were completed in
approximately 6 minutes 7 seconds from the start of implementation.

All three full workloads and six additional cases matched the independent
references across all four compiler paths. This is one agent session with
shared design and iterative fixes. It does not measure separate authoring
times per language or establish general agent productivity.

## Recording independent agent attempts

Run each fixed task separately in each language with the same agent model,
budget, instructions and acceptance checks. Record one JSON object per
attempt in a JSON Lines file. Include failed attempts in the results. The
following record illustrates the format and contains no measured result.

```json
{"language":"z","task":"histogram","run":1,"completed":true,"verified":true,"correct":true,"seconds":120,"cost_usd":null}
```

Use `verified` for compiler verification and `correct` for independent
output checks. Use null for unavailable time or cost. Keep task prompts,
agent versions, token usage and acceptance logs alongside the records.
Summarize with `python3 benchmarks/agent_results.py attempts.jsonl`.
The summary reports coverage of time and cost measurements so missing
values cannot be mistaken for zero.

## Native compiler

Run `make bench-native` or
`python3 benchmarks/apps/compare_native.py --runs 7 --output /tmp/z-native-results.json`
after `make`. This comparison uses the native assembly backend, checks every
output against the Python reference and records build time, samples, compiler
versions and flags. Earlier tables above describe the legacy C-emitting backend.

The [native run](results-native-macos-arm64.json) on macOS ARM64 recorded
these medians in milliseconds across seven runs. All outputs matched the
independent references.

| Application | z native | C | Rust |
| --- | ---: | ---: | ---: |
| Prime count | 871.32 | 78.72 | 78.76 |
| Histogram | 51.17 | 5.67 | 5.42 |
| Grid path | 359.16 | 13.29 | 13.62 |

The native backend currently generates stack-based code and is substantially
slower on these workloads. The report records the dirty working tree revision
and tool versions used for the run.

After fusing scalar operations and slice reads, the
[optimized ARM64 run](results-native-optimized-macos-arm64.json) recorded these
seven-run medians in milliseconds.

| Application | z native | C | Rust |
| --- | ---: | ---: | ---: |
| Prime count | 218.98 | 79.19 | 79.39 |
| Histogram | 24.38 | 7.55 | 6.91 |
| Grid path | 151.79 | 16.18 | 16.44 |

The optimizer improved all three native workloads. Rust and C remain faster
in this run. Raw samples and tool versions are in the report.

The [stack operand fusion run](results-native-stack-macos-arm64.json) measured
these medians in milliseconds across seven runs.

| Application | z native | C | Rust |
| --- | ---: | ---: | ---: |
| Prime count | 145.74 | 77.98 | 78.41 |
| Histogram | 20.32 | 5.38 | 5.57 |
| Grid path | 130.38 | 15.51 | 15.26 |

All outputs passed the reference checks. Native z remains slower than Rust
on these workloads.

## Cross-platform CI runs

The [benchmark workflow](../../.github/workflows/benchmark.yml) runs seven
correctness-checked samples on each supported platform. The
[Linux x64](results-ci-linux-x64.json) and
[macOS ARM64](results-ci-macos-arm64.json) reports preserve the samples,
compiler versions and measured revision from
[CI run 51147192607](https://github.com/kaeinmotion/Z/actions/runs/51147192607).
Shared runners can introduce timing variation. Both reports show native z
behind C and Rust on all three workloads.

```sh
python3 benchmarks/apps/compare_native.py --runs 7 --output results.json
```

## Scalar loop exit optimization

The [15-run macOS ARM64 report](results-scalar-loop-macos-arm64.json) measures
the native optimizer after adding early exits for effect-free scalar loops.
All outputs matched the independent references. Median milliseconds follow.

| Application | Z | C | Rust |
| --- | ---: | ---: | ---: |
| Prime count | 13.39 | 78.04 | 78.55 |
| Histogram | 7.99 | 5.01 | 5.20 |
| Grid path | 33.90 | 13.27 | 13.63 |

The working tree contained an unrelated README edit during measurement.
Z leads on prime count in this run. Histogram and grid path remain slower.

## Register allocation

The [15-run ARM64 report](results-register-allocation-macos-arm64.json)
measures the compiler with frequency-based local slot assignment. All outputs
matched the independent reference.

| Application | z native (ms) | C (ms) | Rust (ms) |
| --- | ---: | ---: | ---: |
| Prime count | 13.17 | 77.53 | 77.96 |
| Histogram | 8.99 | 5.82 | 6.08 |
| Grid path | 51.17 | 20.23 | 20.58 |

A separate interleaved local comparison measured grid path at 34.73 ms before
and 33.74 ms after the change. Timing varies between runs. The published
comparison does not establish a general performance lead.

## Paired measurements

The [15-run ARM64 report](results-paired-macos-arm64.json) records the median
of each paired Rust/z time ratio and the number of pairs won by z. Ratios
above one favor z. Every run checks the output against the reference.

| Application | z median (ms) | Rust median (ms) | Paired speedup | z wins |
| --- | ---: | ---: | ---: | ---: |
| Prime count | 13.21 | 77.13 | 5.82 | 15/15 |
| Histogram | 8.01 | 5.62 | 0.69 | 0/15 |
| Grid path | 32.30 | 13.25 | 0.41 | 0/15 |

The report includes the working tree state and compiler versions. The results
cover these workloads on this machine. Histogram and grid path remain slower.

The [immediate mask run](results-immediate-mask-macos-arm64.json) records the
updated ARM64 emitter over 15 pairs. Paired speedups versus Rust were 8.51 for
prime count, 0.67 for histogram and 0.37 for grid path. All outputs matched.
A separate Java process consumed substantial CPU during this run, so absolute
times are unsuitable for measuring the change against the earlier run.
