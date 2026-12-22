# Native backend experiment

The native backend emits assembly directly for a restricted scalar subset on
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
assembly. Clang assembles and links the output against the platform C library
for integer printing. No C source or Z C runtime is compiled into the output
program. Building the backend tool itself still uses the existing Z compiler
and its C code generation path.

The frontend supports integer functions with up to eight arguments, integer
locals, arithmetic, comparisons, printing, conditional branches, and verified
loops. Calls must occupy an entire expression. Unsupported constructs are rejected.
The differential tests compare output and exit status with the existing
compiler. The verifier remains mandatory because native arithmetic does not
insert overflow or division checks.

The stack IR validator checks instruction operands, stack depth at control-flow
joins, function entry and call arity, and branches across function boundaries.
Source-level calls are resolved before emission. The differential suite covers
function ordering, arguments, and return values. The randomized differential
check can be run with `python3 tests/verify_native_fuzz.py`.

This backend does not yet compile the Z compiler or replace the default
bootstrap path. Full independence requires lowering the compiler's functions,
slices, structs, strings, floating-point operations and platform interfaces,
then comparing successive native compiler stages.
