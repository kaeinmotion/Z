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
python3 -m benchmarks.verify_agent_study --seed
python3 benchmarks/agent_results.py benchmarks/agent-study/attempt-1/attempts.jsonl
```
