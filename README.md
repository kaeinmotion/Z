z programming language
======================

z is a Python-like language with compile-time proofs for supported safety
properties. Its compiler checks contracts and emits C for native compilation.
The compiler is written in z and can compile its own source.
The [project mission](docs/mission.md) is to make z self-hosted, easy to
install, hardened and competitive with Rust in performance and agent results.

Installation
------------

The nightly release provides Linux x86_64 and macOS arm64 packages. On those
platforms the installer needs no Git, Make or Clang. If no package is available
for the machine, it builds from source and requires those tools. Python 3 is not
required for installing or using z.

```sh
curl -fsSL https://raw.githubusercontent.com/kaeinmotion/Z/main/tools/install.sh | sh
```

The installer installs the `z` command under `~/.local/bin`. If needed, it adds
that directory to the startup file for the current shell; open a new shell to
use `z` by name. Source fallback currently builds from the C seed compiler
while self-hosting work continues.

Example
-------

```python
def absolute(x: i64) -> i64:
    ensures result >= 0
    if x < 0:
        return -x
    return x

def main() -> i64:
    print(absolute(-42))
    return 0
```

Save this as `example.z`, then compile and run it.

```sh
z example.z -o example --json
./example
```

Compiler bootstrap
------------------

```text
  bootstrap/selfhost.z ──compiled by──> zc (C seed compiler)
          │                                  │
          │                                  └── emits C ──> Clang
          │                                                   │
          └──────────────> zbootstrap <───────────────────────┘
                               │
                               └── compiles z compiler source
```
