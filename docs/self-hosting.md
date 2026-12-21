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
standalone source after changing its dependencies.

```bash
python3 tools/export_selfhost.py
python3 tools/export_selfhost.py --check
make composed-check
make selfhost-check
make test
make verify-san
```

The exporter combines reachable functions from the modular source. Python is
a development-time tool and is unnecessary to compile the checked-in
standalone source. The native C compiler and C runtime remain dependencies
for producing native executables.

The older scalar compiler is independently covered by
`make core-selfhost-check`.
