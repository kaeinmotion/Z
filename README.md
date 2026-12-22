# z programming language

## what is z

z is a statically typed, native-compiled language with built-in contract verification.

## install

```sh
curl -fsSL https://raw.githubusercontent.com/kaeinmotion/Z/main/tools/install.sh | sh
```

[setup and requirements](docs/setup.md)

## architecture

```mermaid
flowchart LR
    source([z source]) --> compiler[z compiler and verifier]
    compiler --> assembly[Native assembly] --> linker[Platform assembler and linker] --> binary([Executable])
    compiler -->|Rejected| errors[Diagnostics]
```

## write z

save as `main.z`.

```z
def main() -> i64:
    answer: i64 = 6 * 7
    print(answer)
    return 0
```

```sh
z main.z -o main --json
./main
```

[language guide](docs/agent-quickstart.md) | [compiler docs](docs/native-backend.md) | [project goals](docs/mission.md)
