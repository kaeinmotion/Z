# Agent authoring study

Attempt 1 used three independent agents with the same default model and task
description. Each wrote prime counting through 200,000, a 256-bin histogram of
2,000,000 values, and the 512 by 512 repeated grid path workload. Agents could
consult language documentation but could not read existing implementations or
each other's files. The workload definitions and output oracles live in
`benchmarks/apps/compare.py`.

| Language | Session time | Compiler accepted | Correct on target |
| --- | ---: | ---: | ---: |
| z self-host | 120 s | 0/3 | 0/3 |
| C | 21 s | 3/3 | 3/3 |
| Rust | 20 s | 3/3 | 3/3 |

Times are agent-reported session durations including checks. Per-task times,
token usage and cost were unavailable. The Z agent also compiled all three
programs with the legacy seed and their outputs matched the oracles. The table
uses the default Z compiler for acceptance and execution. For C and Rust,
acceptance means their normal compiler checks passed. These checks do not
provide Z-style formal proofs.

After adding assertion checking, reordered loop contracts and constant-divisor
interval bounds to the Z compiler, the same unedited Z programs all pass the
default compiler and match the output oracles. The rerun is recorded in
`attempt-1/verification-updated.json`. Session times above remain the original
measurements and do not measure authoring with the updated compiler.

One session per language is insufficient to establish general productivity.
The source files are unedited agent outputs. The per-task records are in
`attempt-1/attempts.jsonl`, session timing in `attempt-1/sessions.json`, and
independent verification results in `attempt-1/verification.json`.

```sh
python3 -m benchmarks.verify_agent_study
python3 benchmarks/agent_results.py benchmarks/agent-study/attempt-1/attempts.jsonl
```

## Attempt 2

Three independent agents each implemented the same increasing-run task in one
language. The original submissions and prompt are in `attempt-2/`. All three
compiled and returned the independently checked answer.

| Language | Completed | Compiler accepted | Correct |
| --- | ---: | ---: | ---: |
| z native | 1/1 | 1/1 | 1/1 |
| C | 1/1 | 1/1 | 1/1 |
| Rust | 1/1 | 1/1 | 1/1 |

Authoring times and costs were not captured, so this trial cannot rank agent
speed or cost. Compiler build times in `verification.json` measure compilation
only. C and Rust acceptance refers to their standard compilers. z acceptance
includes native proof checking. One task and one attempt per language cannot
establish a general winner.

```sh
python3 benchmarks/verify_native_agent_study.py
python3 benchmarks/agent_results.py benchmarks/agent-study/attempt-2/attempts.jsonl
```

## Attempt 3

A second set of independent agents received the same task. C and Rust passed.
The z submission passed the legacy seed and produced the expected output there,
but the native verifier rejected it with `E_COMPOSED_FUNCTION`. The original
submissions and results are in `attempt-3/`.

| Language | Completed | Native compiler accepted | Correct on target |
| --- | ---: | ---: | ---: |
| z native | 1/1 | 0/1 | 0/1 |
| C | 1/1 | 1/1 | 1/1 |
| Rust | 1/1 | 1/1 | 1/1 |

Authoring times and costs were not captured reliably. The native rejection
was present at the start of the trial. Run
`python3 benchmarks/verify_native_agent_study.py --trial 3` to check the
current compiler's result.

The relational bound improvement now accepts the original attempt 3 z source
and produces the expected output. The original failure record is preserved.
See `attempt-3/verification-current.json` for the recheck.

## Attempt 4

Three independent agents authored the same task concurrently. All programs
compiled and matched the oracle. The recorded elapsed times include prompt
review, authoring, compilation and execution, with slightly different timing
boundaries. Concurrent execution and a single trial limit comparisons.

| Language | Correct | Elapsed seconds |
| --- | ---: | ---: |
| z native | 1/1 | 20.54 |
| C | 1/1 | 18.01 |
| Rust | 1/1 | 23.32 |

Authoring costs were unavailable. Recheck correctness with
`python3 benchmarks/verify_native_agent_study.py --trial 4`.

## Attempt 5

Three independent agents repeated the increasing-run task from
`attempt-3/task.md`. All submissions compiled and matched the oracle.
The agents ran concurrently while native compiler development was in progress.
Elapsed times include task reading, authoring, compilation and verification.

| Language | Correct | Elapsed seconds | Estimated API cost |
| --- | ---: | ---: | ---: |
| z native | 1/1 | 45.10 | $0.00696 |
| C | 1/1 | 26.34 | $0.00550 |
| Rust | 1/1 | 31.16 | $0.00804 |

These single attempts do not establish a general
productivity ranking. The timing records are in `attempt-5/`.

The local session logs also provide token usage. The aggregated
[usage report](attempt-5/usage.json) includes all responses through handoff,
including cached context. Reasoning tokens are a subset of output tokens.
Costs use [published standard API rates](https://developers.openai.com/api/docs/models/gpt-6-luna)
as of December 22, 2026 and the [recorded rates](gpt-6-luna-standard-rates.json).
They exclude tool fees and billing adjustments. Actual charges may differ.

Use `python3 -m benchmarks.agent_usage SESSION.jsonl` to summarize an
explicitly selected session. Optional `--rates rates.json` estimates cost
from USD per million tokens using `uncached_input`, `cached_input`,
`cache_write` and `output`. Cache reads and writes are treated as disjoint
subsets of input. Use rates appropriate to the actual model and billing plan.

```sh
python3 benchmarks/verify_native_agent_study.py --trial 5
```

## Attempt 6

The agents independently computed the most frequent generated value and its
frequency using the [same task](attempt-6/task.md). All three compiled and
matched the oracle output of 11 and 34. Elapsed times were recorded by the
agents to whole seconds.

| Language | Correct | Elapsed seconds | Estimated API cost |
| --- | ---: | ---: | ---: |
| z native | 1/1 | 46 | $0.00856 |
| C | 1/1 | 11 | $0.00176 |
| Rust | 1/1 | 14 | $0.00188 |

The [usage report](attempt-6/usage.json) estimates cost using the same
[published rates](gpt-6-luna-standard-rates.json) as attempt 5. Cached context
is included. Actual billing may differ. One attempt per language provides
limited evidence about productivity. The [post-study Z example](attempt-6/followup.z)
uses bounded range loops and tracks the best frequency directly. It is
excluded from the agent timing and cost results.

```sh
python3 benchmarks/verify_native_agent_study.py --trial 6
```

## Attempt 7

A fresh set of agents repeated the attempt 6 task after the native workflow
guidance in `AGENTS.md` was updated. All three matched the oracle. The agents
recorded elapsed time in whole seconds.

| Language | Correct | Elapsed seconds | Estimated API cost |
| --- | ---: | ---: | ---: |
| z native | 1/1 | 57 | $0.00648 |
| C | 1/1 | 8 | $0.00158 |
| Rust | 1/1 | 15 | $0.00265 |

The Z submission scans the generated sequence once per candidate value.
C and Rust build a histogram in one pass. The [usage report](attempt-7/usage.json)
uses the same estimated rates as attempt 6. This single repeat showed no
authoring speed improvement for Z.

```sh
python3 benchmarks/verify_native_agent_study.py --trial 7
```

## Attempt 8

The agents repeated the same task with access to the current Z library guidance.
All three programs compiled and matched the independent oracle.

| Language | Correct | Recorded seconds |
| --- | ---: | ---: |
| z native | 1/1 | 6 |
| C | 1/1 | 6 |
| Rust | 1/1 | 7.37 |

These are agent-recorded implementation and verification times. The timing
boundaries differ, and the Z timer excludes initial task and guidance reading.
The agents ran concurrently. Token costs were not captured for this trial.
These measurements cannot establish a general productivity advantage.

```sh
python3 benchmarks/verify_native_agent_study.py --trial 8
```

## Controlled CLI comparisons

The [baseline](cli-baseline.json) and four guided runs
([1](cli-guided-1.json), [2](cli-guided-2.json),
[3](cli-guided-3.json), [4](cli-guided-4.json)) used Codex CLI 0.179.0
with the same model and task. Each language ran in a separate temporary
workspace. Guided Z sessions received the [quickstart](../../docs/agent-quickstart.md)
and standard library. The baseline Z session produced unsupported syntax.

| Language | Guided correct | Median seconds | Median estimated USD |
| --- | ---: | ---: | ---: |
| z native | 4/4 | 26.45 | 0.00222 |
| C | 4/4 | 21.65 | 0.00198 |
| Rust | 4/4 | 27.46 | 0.00225 |

Timing spans CLI process launch through exit, including reading and the
agent's checks. Each saved submission was independently rebuilt and run.
The four runs were concurrent across languages, so scheduling and service
latency affect timing. Costs use recorded rates and CLI token counts. Cache
write charges are unavailable in these events and are excluded. These
results do not establish a general language ranking.

```sh
make native-tools
python3 -m benchmarks.run_agent_comparison --model gpt-6-luna \
  --rates benchmarks/agent-study/gpt-6-luna-standard-rates.json --output run.json
python3 -m benchmarks.verify_cli_study benchmarks/agent-study/cli-guided-{1,2,3,4}.json
```

The authoring command requires an authenticated Codex CLI, Clang and Rust.
Each invocation launches three model sessions and may incur API charges.

## Task catalog

The CLI comparison supports three fixed tasks. The histogram task preserves
the earlier reports. Increasing-run measures sequential state tracking and
window-sum measures bounded aggregation and tie handling. Each task has an
independent Python output oracle in the runner.

Run each task with the same model and rates. Reports preserve the submitted
source and measured usage. A nonzero exit can indicate an incorrect
submission, so retain its report when comparing completion rates.

```sh
mkdir -p /tmp/z-agent-study
for task in histogram increasing-run window-sum; do
    for trial in 1 2; do
        python3 -m benchmarks.run_agent_comparison --task "$task" \
            --model gpt-6-luna \
            --rates benchmarks/agent-study/gpt-6-luna-standard-rates.json \
            --output "/tmp/z-agent-study/$task-$trial.json" > /dev/null || :
    done
    python3 -m benchmarks.verify_cli_study /tmp/z-agent-study/"$task"-*.json
done
```

The runner launches three sessions per trial. Model usage may incur charges.
Compare reports within each task before aggregating across tasks.

## Additional tasks before loop-proof guidance

Two trials each used the original quickstart and the same Codex model as the
histogram study. All C and Rust submissions passed independent checks. All Z
submissions were rejected. The reports preserve the sources and diagnostics.

| Task | Language | Correct | Median seconds | Median estimated USD |
| --- | --- | ---: | ---: | ---: |
| Increasing run | Z | 0/2 | 28.00 | 0.00314 |
| Increasing run | C | 2/2 | 20.35 | 0.00196 |
| Increasing run | Rust | 2/2 | 80.69 | 0.00213 |
| Window sum | Z | 0/2 | 32.34 | 0.00322 |
| Window sum | C | 2/2 | 19.86 | 0.00185 |
| Window sum | Rust | 2/2 | 31.08 | 0.00286 |

The increasing-run Rust median includes a 135-second outlier. These small
samples measure elapsed time for failed attempts as well as successful ones.
The first reports predate guidance and compiler fingerprints. The loop-proof
example was added after these trials.

```sh
python3 -m benchmarks.verify_cli_study benchmarks/agent-study/cli-increasing-run-{1,2}.json
python3 -m benchmarks.verify_cli_study benchmarks/agent-study/cli-window-sum-{1,2}.json
python3 -m benchmarks.summarize_agent_matrix benchmarks/agent-study/cli-increasing-run-{1,2}.json benchmarks/agent-study/cli-window-sum-{1,2}.json
```

## Loop-guidance follow-up

Two more trials per task used the quickstart with the verified while-loop
example. The guidance did not resolve the verification failures.

| Task | Language | Correct | Median seconds | Median estimated USD |
| --- | --- | ---: | ---: | ---: |
| Increasing run | Z | 0/2 | 38.83 | 0.00378 |
| Increasing run | C | 2/2 | 21.14 | 0.00193 |
| Increasing run | Rust | 2/2 | 30.62 | 0.00263 |
| Window sum | Z | 0/2 | 37.39 | 0.00374 |
| Window sum | C | 2/2 | 22.57 | 0.00201 |
| Window sum | Rust | 2/2 | 30.13 | 0.00262 |

These reports include compiler and guidance fingerprints. Failures often
 involved bounds on variables updated inside range loops or integer division
written with `/`. The small sample does not establish a general ranking.

```sh
python3 -m benchmarks.verify_cli_study benchmarks/agent-study/cli-loop-guide-increasing-run-{1,2}.json
python3 -m benchmarks.verify_cli_study benchmarks/agent-study/cli-loop-guide-window-sum-{1,2}.json
```

## Range-counter guidance follow-up

One trial per task used the additional range-counter and division guidance.
The two tasks ran concurrently, which can affect elapsed times. Z passed
increasing-run and failed verification on window-sum. C and Rust passed both.

| Task | Language | Correct | Seconds | Estimated USD |
| --- | --- | ---: | ---: | ---: |
| Increasing run | Z | 1/1 | 25.75 | 0.00254 |
| Increasing run | C | 1/1 | 18.76 | 0.00176 |
| Increasing run | Rust | 1/1 | 26.58 | 0.00234 |
| Window sum | Z | 0/1 | 28.57 | 0.00323 |
| Window sum | C | 1/1 | 19.49 | 0.00177 |
| Window sum | Rust | 1/1 | 33.19 | 0.00282 |

The window-sum submission did not establish bounds on values read from a
slice. These trials precede the more specific diagnostic hint for counters.

```sh
python3 -m benchmarks.verify_cli_study benchmarks/agent-study/cli-range-guide-increasing-run-1.json
python3 -m benchmarks.verify_cli_study benchmarks/agent-study/cli-range-guide-window-sum-1.json
```

## Verified range invariants

The compiler now checks range invariants at entry and after each iteration.
One concurrent trial per task used this support and the updated quickstart.
Z passed increasing-run and failed window-sum. C and Rust passed both.

| Task | Language | Correct | Seconds | Estimated USD |
| --- | --- | ---: | ---: | ---: |
| Increasing run | Z | 1/1 | 27.84 | 0.00320 |
| Increasing run | C | 1/1 | 25.72 | 0.00229 |
| Increasing run | Rust | 1/1 | 30.80 | 0.00265 |
| Window sum | Z | 0/1 | 22.20 | 0.00269 |
| Window sum | C | 1/1 | 18.93 | 0.00176 |
| Window sum | Rust | 1/1 | 28.41 | 0.00248 |

The window submission lacked bounds on slice contents. The checked window
helper was added after these trials.

```sh
python3 -m benchmarks.verify_cli_study benchmarks/agent-study/cli-range-invariants-increasing-run-1.json
python3 -m benchmarks.verify_cli_study benchmarks/agent-study/cli-range-invariants-window-sum-1.json
```

## Checked-window helper follow-up

One concurrent trial per task used the checked-window library helper and range
invariants. All six submissions passed independent checks. The small sample
does not establish a general productivity advantage.

| Task | Language | Correct | Seconds | Estimated USD |
| --- | --- | ---: | ---: | ---: |
| Increasing run | Z | 1/1 | 38.46 | 0.00345 |
| Increasing run | C | 1/1 | 24.55 | 0.00210 |
| Increasing run | Rust | 1/1 | 42.74 | 0.00357 |
| Window sum | Z | 1/1 | 21.47 | 0.00257 |
| Window sum | C | 1/1 | 20.30 | 0.00196 |
| Window sum | Rust | 1/1 | 31.24 | 0.00264 |

```sh
python3 -m benchmarks.verify_cli_study benchmarks/agent-study/cli-checked-window-increasing-run-1.json
python3 -m benchmarks.verify_cli_study benchmarks/agent-study/cli-checked-window-sum-1.json
```

## Repeated trials and window example

Two trials per task with the earlier guide recorded the following correct
submissions. All sessions completed. Verification includes native proof checks
for z and ordinary compiler checks for C and Rust.

| Task | z | C | Rust |
| --- | ---: | ---: | ---: |
| Increasing run | 1/2 | 2/2 | 2/2 |
| Window sum | 0/2 | 2/2 | 2/2 |

After adding a runnable checked window example to the guide, z passed both
window sum trials. Median session times were 34.74 s for z, 32.02 s for C and
39.79 s for Rust. Estimated median costs were $0.00289, $0.00212 and $0.00297
respectively. Each session used the same model and task prompt. These small
samples leave the broader productivity ranking open.

```sh
python3 -m benchmarks.summarize_agent_matrix benchmarks/agent-study/cli-fingerprinted-*.json
python3 -m benchmarks.verify_cli_study benchmarks/agent-study/cli-window-example-*.json
```

The runner fingerprints the compiler, task, guide and library environment.
The matrix rejects different fingerprints within a task. The follow-up uses
the updated runner and guide, so summarize it separately from earlier trials.
