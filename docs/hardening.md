# Compiler hardening

The seed compiler and the z-written compiler both verify supported programs
before emitting C. The self-host check compares successive compiler stages and
runs rejection probes against the generated compiler.

## Verification

```bash
make test
make hardening-check
make verify-san
make selfhost-check
```

The hardening check runs boundary regressions and 804 deterministic mutations
against an ASan/UBSan-instrumented seed compiler. The sanitizer suite also
checks generated programs. These checks provide regression evidence and do
not establish correctness for every possible input.

## Boundaries

The seed limits total imported source to 16 MiB, each file to one million
tokens, logical lines to 512 tokens, delimiter nesting to 64 levels and
indentation nesting to 31 levels. The self-hosted frontend has its own
smaller limits. Files exceeding a limit are rejected.

Slice bindings must originate from an allocator, and slices cannot be returned
or stored in structs. Loop indices cannot be reassigned. Range bounds that
the seed tracks as variables cannot change during the loop. Loop-carried
slice ownership must remain stable. A while loop with a reachable backedge
requires a decreasing metric.

The native toolchain, C runtime, operating system and hardware remain trusted
dependencies. File I/O is available to programs, so untrusted programs and
compilers should run with appropriate operating-system isolation. The prover
is conservative and has not been independently formally verified.
