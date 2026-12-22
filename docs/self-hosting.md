# Self-hosting z

The native compiler, verifier, exporter and build coordinator are written in z.
The checked-in assembly seeds start the compiler on macOS ARM64 and Linux
x86-64. The system assembler, linker and operating-system interfaces are
required to produce executables. No C compiler frontend is used by the build.

    make
    make native-selfhost-check
    make test hardening-check

The self-host check exports the modular compiler, builds successive native
stages and compares their assembly. It also runs a program compiled by the
result. See [native bootstrap](native-backend.md) for seed refresh instructions
and platform requirements.

Compile and verify a program with

    sh tools/z_native.sh input.z --verify-only --json
    sh tools/z_native.sh input.z -o program --json
