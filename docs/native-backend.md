# Native bootstrap

The default compiler emits native assembly on macOS ARM64 and Linux x86-64.
The compiler frontend, verifier, intermediate representation and backends are
written in z. The bootstrap starts with compressed assembly generated from
those sources. It builds the exporter, exports the compiler source, recompiles
it, and compares the resulting assembly byte for byte.

```sh
make
make native-check
sh tools/z_native.sh program.z -o program --json
```

The checkout CLI defaults to `.z-native` after `make`. Set `Z_NATIVE_HOME`
to use a different native tool directory. The installer creates the `z`
command, which accepts the same arguments.
The native compiler uses platform allocation and I/O interfaces. macOS
requires Xcode Command Line Tools and the SDK. Linux requires GNU binutils and
glibc. The macOS system assembler uses the platform toolchain. No C frontend
compiles the compiler or user programs in the native path.
On macOS the system assembler can invoke Xcode's integrated assembler through
the Clang driver. Source installation is tested with a restricted PATH that
excludes C compilers, Git, Make and Python.

The allocator's size validation and byte-path validation are implemented in
[`runtime/native_policy.z`](../runtime/native_policy.z). The compiler embeds
and compiles those Z functions into each native executable. Platform interfaces
still supply memory and file access. The default tests check the embedded source
against the policy file and exercise its boundary values.

The initial shell bootstrap expands the assembly seed and links the exporter
and z build coordinator. `tools/native_build.z` then runs the compiler,
checks its generated assembly against the seed and invokes the platform
linker interface. Subsequent compiler development uses this native path.
The bootstrap also builds the JSON diagnostic formatter from
`tools/native_diagnostic.z`. The installed CLI uses that formatter to report
compiler errors. The shell wrapper handles temporary files and invokes the
platform linker.
The native test runner uses the Z file comparator in
`tools/native_compare.z` for byte-for-byte output checks.
With `--json`, assembly, linking and output failures return an
`"error"` status with an `E_LINK` or `E_OUTPUT` diagnostic.
Successful compilation and verification return `"proven"`. Compiler
rejections return `"rejected"`. Invalid CLI arguments produce a usage error
on stderr and exit with status 2.

The standard library includes integer utilities and verified slice operations
in `stdlib/integers.z`, `stdlib/slices.z`, `stdlib/sequence.z` and
`stdlib/histogram.z`. Histogram helpers validate bin indices and count limits.
The sequence library includes `lower_bound_i64` for sorted slices, and the
slice library provides checked sums and window sums.

## Updating the compiler

The checked-in seeds are generated artifacts. After changing compiler sources,
use the previous working native compiler to regenerate the host seed.

```sh
sh tools/refresh_native_seed.sh
make native-selfhost-check
```

Refresh both target seeds when a change affects shared compiler output. Each
target can be refreshed on its supported host. On macOS ARM64,
`sh tools/refresh_x64_seed_from_arm64.sh` can also generate the Linux seed
with the z x64 emitter. Linux CI must verify its fixed point. Review the
generated changes and run the target's tests before committing.

## Checks and limits

`make native-selfhost-check` compares successive compiler stages and runs
programs compiled by the resulting compiler. `make test` checks standalone
programs, rejection cases and installation. The acceptance suite is written
in z. A shell wrapper handles process execution and compares output with
checked-in `.z.out` fixtures. An absent output fixture means empty output.
The default tests, hardening checks and `make native-check` do not require
Python. The extended checks generate arithmetic, capacity and relational
programs in Z and compare their results through the Z file comparator.
`make native-reference-hardening-check` additionally runs independent Python
oracles when Python is available.
The former C compiler and runtime are no longer part of the build.

The frontend limits source size to 1,000,000 bytes, instructions to 262,144,
functions to 516 including two runtime policies, and locals to 128. Some
constructs remain unsupported. Floating-point arithmetic supports nested
parentheses, unary signs and arithmetic precedence. Calls returning floats
can appear in arithmetic expressions. Their arguments support nested calls
and scalar arithmetic, including integer-to-float conversion.
Diagnostics can include a verifier phase and source location. Concrete
counterexamples are available for a restricted constant postcondition case.

Range loops accept leading `invariant` clauses. The verifier checks them on
entry and after the implicit increment, including on `continue` paths.

The native optimizer can exit a bounded range loop after it writes zero to a
scalar when the loop has no other effects and its index is unobserved afterward.
It excludes calls, memory operations, and control flow that could bypass the
zero assignment. The transformed IR is validated before assembly emission.

The native compiler assigns frequently referenced local variables to
register-backed slots before validating the IR. Function parameters retain
their original positions for the calling convention. The assignment is
deterministic and uses the same slot mapping on both targets.
