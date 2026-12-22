# Native backend experiment

The native backend emits assembly directly for a restricted language subset on
macOS ARM64 and Linux x86-64. It is currently a development tool. The default
compiler still emits C and uses Clang.

Build the Z compiler and run the differential checks.

```sh
make native-tools
make native-check
sh tools/native_compile.sh tests/native_backend/arithmetic.z /tmp/example
/tmp/example
```

The wrapper snapshots the input, runs the Z verifier, lowers the supported
source to stack instructions, validates control flow and stack depth, and emits
assembly. The platform assembler and linker produce the executable and link the system
C library for printing, allocation and file I/O. The generated program contains
no compiled C source or Z C runtime. Building the backend tool itself still
uses the existing Z compiler and its C code generation path. macOS requires
Xcode Command Line Tools and its SDK. Linux requires GNU binutils and glibc
on x86-64. The macOS system assembler currently delegates to Xcode's Clang
integrated assembler. The native output path does not invoke the C frontend.

The frontend supports functions with up to eight arguments, integer and
floating-point arithmetic, comparisons, strings, printing, conditional branches,
verified loops, integer slices and byte-oriented file and process operations.
Floating-point expressions and decimal literals have limited support. Calls
must occupy an entire expression. Unsupported constructs are rejected.
The differential tests compare output and exit status with the existing
compiler. The verifier remains mandatory because native arithmetic does not
insert overflow or division checks.

The stack IR validator checks instruction operands, stack depth at control-flow
joins, function entry and call arity, and branches across function boundaries.
Source-level calls are resolved before emission. The differential suite covers
function ordering, arguments, and return values. The randomized differential
check can be run with `python3 tests/verify_native_fuzz.py`.

This backend does not yet compile the Z compiler or replace the default
bootstrap path. It currently limits source size to 65,535 bytes, instructions
to 4,096 and locals to 128. Full independence requires expanding language
coverage and capacity, integrating verification and native emission into the
bootstrap, and comparing successive native compiler stages.
