# z

## install z

```sh
curl -fsSL https://raw.githubusercontent.com/kaeinmotion/Z/main/tools/install.sh | sh
```

Open a new terminal to use `z`. Building executables requires Clang.

## what is z?

z is a statically typed, compiled language with built-in contract verification.

## write z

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

## architecture

```mermaid
flowchart LR
    source([z source]) --> parse[Parser] --> types[Type checker] --> proof{Prover}
    proof -->|Proven| c[C11] -->|Clang| binary([Native binary])
    proof -->|Rejected| errors[Diagnostics]
```

## benchmarks

| ms | z (zc) | Z | C | Rust |
| --- | ---: | ---: | ---: | ---: |
| Prime count | 228.22 | 242.02 | 224.01 | 183.14 |
| Histogram | 13.98 | 16.10 | 15.91 | 15.27 |
| Grid path | 39.04 | 37.42 | 47.00 | 39.38 |
