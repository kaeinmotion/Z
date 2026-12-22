# Self-hosting z

The native compiler, verifier, exporter and build coordinator are written in z.
The checked-in assembly seeds start the compiler on macOS ARM64 and Linux
x86-64. The system assembler, linker and operating-system interfaces are
required to produce executables. No C compiler frontend is used by the build.

    make
    make native-selfhost-check
    make native-check

The self-host check exports the modular compiler, builds successive native
stages and compares their assembly. It also runs a program compiled by the
result. See [native bootstrap](native-backend.md) for seed refresh instructions
and platform requirements.

The seeds are generated assembly artifacts. A clean build links the host seed,
exports the modular z sources and checks the generated compiler against the
seed. The platform assembler, linker and system libraries remain required.
On macOS, the system assembler can use Xcode's Clang driver for assembly.

When changing compiler sources, keep the previous working compiler in
`.z-native` and follow the seed refresh procedure in
[native bootstrap](native-backend.md). A fixed point checks the compiler
source and does not prove correctness for all programs.

Compile and verify a program with

    sh tools/z_native.sh input.z --verify-only --json
    sh tools/z_native.sh input.z -o program --json
