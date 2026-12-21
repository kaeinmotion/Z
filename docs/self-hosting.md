# Self-hosting

The z compiler can compile its own z source to C. The original C compiler
`zc` provides the initial seed, and the emitted C uses `runtime/z_rt.h`.

## Build and verify

```bash
make
make bootstrap-compiler
./zbootstrap tests/bootstrap_executable.z /tmp/example.c /tmp/example
/tmp/example
make selfhost-check
```

The self-host check compiles the compiler with the C seed, then uses each
resulting compiler to compile the same source. It compares the generated C
across stages 2, 3 and 4, compares program output against the seed compiler,
and checks that invalid test programs are rejected.

The self-hosted compiler accepts a source path and an output C path. If a third
path is supplied, it also builds that output as a native executable through the
host compiler service. This mode needs `clang` on `PATH` and the `runtime/`
directory beside the `zbootstrap` executable.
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
it byte-for-byte before comparing successive compiler stages. The C seed
compiler and C runtime remain dependencies for producing native executables.
Native compiler process creation now lives in `runtime/z_host.c`, behind the
`z_host_compile_c` interface. Z programs can call
`host_compile_c(source, output, compiler_path)`; the typechecker rejects it in
pure functions and contracts. The service locates the runtime beside the
compiler path, including a compiler name found through `PATH`. All paths are
passed as arguments instead of through a shell. This gives Z compiler stages a
native platform service to call while the compiler pipeline moves into Z.
Standalone generated C that calls `host_compile_c` must also link
`runtime/z_host.c`; the seed compiler does this automatically.

The older scalar compiler is independently covered by
`make core-selfhost-check`.

The current C-to-Z component map and replacement gates are recorded in
[`compiler-migration.md`](compiler-migration.md). The map separates fixture
parity from full language and verifier parity so that the bootstrap stage is not
mistaken for a replacement of the seed compiler.

## Lexer migration checkpoint

`bootstrap/token_stream.z` contains the Z token-stream lexer and a byte-mark
adapter for the existing bootstrap parser. `make test` compares its token kinds
and locations with `src/lexer.c`, then compares byte marks across
`bootstrap/selfhost.z` with the current byte lexer.

The decimal validator walks digits recursively, the string scanner uses a
single close flag with a decreasing byte-span metric, and the composed frontend
accepts the token-stream lexer, mark adapter, and interval-bounded dynamic
allocation lengths. Both Z bootstrap drivers now use `bootstrap/token_stream.z`
with record storage sized from the input. The fixture matches the C lexer kinds
and locations. `zc` proves the fixture with 871 obligations, and
`make selfhost-check` passes through stage 4. The C seed compiler and C runtime
remain in the native build path, so this migration checkpoint does not complete
self-hosting.
