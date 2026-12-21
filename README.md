# z

z is a statically typed, compiled language with built-in contract verification.

## Write z

```
def main() -> i64:
    answer: i64 = 6 * 7
    assert answer == 42
    print(answer)
    return 0
```

```sh
z main.z -o main --json && ./main
```

## Architecture

```mermaid
flowchart LR
    source([z source]) --> parse[Parser] --> types[Type checker] --> proof{Prover}
    proof -->|Proven| c[C11] -->|Clang| binary([Native binary])
    proof -->|Rejected| errors[Diagnostics]
```

## Benchmarks

[Median runtime in ms](benchmarks/apps/README.md) · 7 runs · Apple M1

| Workload | z (zc) | z (zbootstrap) | C | Rust |
| --- | ---: | ---: | ---: | ---: |
| Prime count | 78.30 | 77.95 | 78.27 | 78.40 |
| Histogram | 4.93 | 5.18 | 4.86 | 4.97 |
| Grid path | 13.33 | 13.29 | 13.36 | 13.42 |
