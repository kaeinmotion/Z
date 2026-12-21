# z programming language

z is a statically typed language with Python-like syntax. Its compiler checks
contracts, integer arithmetic, slice bounds and ownership before emitting C11.
Clang turns the generated C into a native executable. The compiler can also
report proof results and diagnostics as JSON for editors, CI and AI agents.

## Install or update

```sh
curl -fsSL https://raw.githubusercontent.com/kaeinmotion/Z/main/tools/install.sh | sh
```

The installer downloads the latest
[nightly build](https://github.com/kaeinmotion/z/releases/tag/nightly)
for Linux x86_64 or macOS arm64. If a matching package is unavailable, it
builds from source using Git, Make and Clang.

The installer puts `z` in `~/.local/bin` and updates your shell profile if
needed. Open a new shell to pick up any change to `PATH`. With a prebuilt
package, you can verify programs without Clang. Building a native executable
requires `clang` on `PATH`.

## Verify and run a program

Save this as `example.z`.

```python
@pure
def absolute(x: i64) -> i64:
    requires x >= -9223372036854775807
    ensures result >= 0
    if x < 0:
        return -x
    return x

def main() -> i64:
    print(absolute(-42))
    return 0
```

`requires` excludes the smallest signed 64-bit integer because its absolute
value would overflow. The compiler checks that callers meet this condition
and that both return paths satisfy `ensures`.

```sh
z example.z --verify-only --json
z example.z -o example --json
./example
```

The compiler reports `"status": "proven"` and the program prints `42`.
Without the `requires` line, verification fails with `E_PROOF_OVERFLOW`.
The JSON diagnostic shows the range of possible values for `x` at `return -x`.

For a larger example, [binary search](tests/valid_binary_search.z) uses a
loop invariant to prove each array access is in bounds and a `decreases`
clause to prove termination.

## Inspect the compiler output

| Command | Output |
| --- | --- |
| `z example.z --ast-json --json` | JSON summary of types and function signatures |
| `z example.z --emit-c example.c --json` | Generated C11 source |
| `z example.z --emit-smt2 example.smt2 --verify-only --json` | Supported verification conditions in SMT-LIB 2 format |

## Build and test from source

Run these commands from the repository root with Make and Clang installed.
The test suites also use Python 3 and Git.

```sh
make                      # Build the seed compiler, ./zc
make bootstrap-compiler   # Build the compiler written in z, ./zbootstrap
make test                 # Test verification, code generation and installation
make selfhost-check       # Compare generated C across stages 2, 3 and 4
```

## Compiler status

The installed `z` command runs `zc`, the C seed compiler. It provides the full
verifier, JSON diagnostics and SMT-LIB export. The compiler written in z,
`zbootstrap`, can compile its own source. Its initial build still uses `zc`,
and native programs depend on the C runtime.

```text
bootstrap/composed_main.z + imports
    │  zexport
    ▼
bootstrap/selfhost.z
    │  zc + Clang
    ▼
zbootstrap (stage 1) ──► stage 2 ──► stage 3 ──► stage 4 C source
```

Two other compiler components are under development in z. The
[scalar verifier](bootstrap/scalar_verify.z) now uses a syntax tree to
preserve operator precedence and grouping. The experimental
[SMT exporter](bootstrap/smt2_expr.z) handles nested calls, array indexes
and field access within expressions. The `--emit-smt2` command still uses
the C seed to process whole programs.

See the [self-hosting guide](docs/self-hosting.md) for build steps and the
[compiler migration inventory](docs/compiler-migration.md) for remaining
differences between the two compilers.

[Project goals](docs/mission.md) · [Compiler hardening](docs/hardening.md) · [Benchmarks against C and Rust](benchmarks/apps/README.md)
