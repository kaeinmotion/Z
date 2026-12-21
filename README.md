z programming language
======================

z is a Python-like language with compile-time proofs for supported safety
properties. Its compiler checks contracts and emits C for native compilation.
The compiler is written in z and can compile its own source.

Installation
------------

Install Clang, Make and Python 3, then build the compiler from the source tree.

```sh
git clone https://github.com/kaeinmotion/Z.git
cd Z
make
```

This builds `./zc`, the seed compiler. To build the self-hosted compiler, run
`make bootstrap-compiler`. This also requires Clang for the generated C code.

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
./zc example.z -o example --json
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
