# Self-hosting

The z compiler can compile its own z source to C. The original C compiler
`zc` provides the initial seed, and the emitted C uses `runtime/z_rt.h`.

## Build and verify

```bash
make
make bootstrap-compiler
./zbootstrap tests/bootstrap_executable.z /tmp/example.c
clang -std=c11 -D_DEFAULT_SOURCE -Iruntime /tmp/example.c -o /tmp/example
/tmp/example
make selfhost-check
```

The self-host check compiles the compiler with the C seed, then uses each
resulting compiler to compile the same source. It compares the generated C
across stages 2, 3 and 4, compares program output against the seed compiler,
and checks that invalid test programs are rejected.

The self-hosted compiler accepts a source path and an output C path.
The seed's JSON interface remains available through `zc`. The self-hosted
frontend has implementation limits and does not expose every seed CLI option.

## Maintain the compiler

The modular compiler starts at `bootstrap/composed_main.z`. Regenerate the
standalone source after changing its dependencies with the Z exporter:

```bash
make export-selfhost
make composed-check
make selfhost-check
make test
make verify-san
```

The Z exporter flattens imports and retains functions reachable from `main`.
`make selfhost-check` regenerates the file in a temporary directory and checks
it byte-for-byte before comparing successive compiler stages. The native C
compiler and C runtime remain dependencies for producing native executables.

The older scalar compiler is independently covered by
`make core-selfhost-check`.

## Lexer migration checkpoint

`bootstrap/token_stream.z` contains the Z token-stream lexer and a byte-mark
adapter for the existing bootstrap parser. `make test` compares its token kinds
and locations with `src/lexer.c`, then compares byte marks across
`bootstrap/selfhost.z` with the current byte lexer.

The decimal validator now walks digits recursively, and the string scanner uses
a single close flag with a decreasing byte-span metric. `zc` proves the token
stream fixture (822 obligations), and its execution and C lexer parity checks
pass. The composed frontend still rejects the full token-stream module at the
string scanner, so the compiler drivers continue to use `bootstrap/lexer.z` and
the adapter is not wired into those drivers. This parity checkpoint does not
remove the C seed compiler or complete self-hosting.
