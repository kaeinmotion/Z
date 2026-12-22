# Compiler migration

The native z compiler has replaced the C frontend and C runtime in the
supported build, installation and development workflows. The old C sources
and their tests are available in Git history.

The current implementation lives in `bootstrap/`, `runtime/` and `tools/`.
The checked-in seeds in `bootstrap/seeds/` are generated assembly for the
supported targets. The build uses platform assemblers, linkers and system
libraries. On macOS, the system assembler may invoke the Xcode Clang driver
for assembly.

Use `make native-check` for the native suite and
`make native-reference-hardening-check` for the additional Python oracles.
See [self-hosting](self-hosting.md) and [native bootstrap](native-backend.md)
for stage comparison and seed refresh instructions.

The compiler remains subject to the limits described in
[native bootstrap](native-backend.md). A fixed point establishes agreement
between compiler stages for the compiler source. It does not establish
correctness for every possible z program.
