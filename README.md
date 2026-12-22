# z

z is a statically typed, compiled language with Python-like syntax and contract verification. Its native compiler is written in z.

```z
def main() -> i64:
    answer: i64 = 6 * 7
    assert answer == 42
    print(answer)
    return 0
```

```mermaid
flowchart LR
    source([z source]) --> compiler[z compiler and verifier]
    compiler --> assembly[Native assembly] --> linker[Platform assembler and linker] --> binary([Executable])
    compiler -->|Rejected| errors[Diagnostics]
```

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/kaeinmotion/Z/main/tools/install.sh | sh
```

Supported targets are macOS ARM64 and Linux x86-64. Install Xcode Command Line Tools on macOS, or GNU binutils and glibc on Linux. The installer uses a release package when available and otherwise bootstraps from the source archive. Open a new shell if the installer updates your PATH.

```sh
z main.z -o main --json
./main
```

For a source checkout, run `make` to bootstrap the native compiler. Run `make test hardening-check native-selfhost-check` to check it.
