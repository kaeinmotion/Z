# Compiler hardening

The native compiler checks supported programs before emitting assembly.
Regression checks cover valid programs, rejection fixtures, runtime policies,
output preservation and successive compiler stages.

    make native-check
    make native-reference-hardening-check

The native check includes the acceptance suite, rejection fixtures, runtime
policies, installer checks, self-host comparison, platform I/O, deterministic
arithmetic and signed-loop cases, capacity checks and relational proof cases.
It uses z programs and shell wrappers without Python. The separate reference
check requires Python 3 and runs additional independent oracles, including
floating-point, remainder, mutation and rejection tests.

The installation workflow also runs source fallback with a restricted PATH.
On macOS the system assembler may invoke the Xcode Clang driver as an
integrated assembler. See [setup](setup.md) for platform requirements.

The prover is conservative and has not been independently formally verified.
Native platform interfaces, the system assembler and linker, the operating
system and hardware remain trusted dependencies. Run untrusted programs in an
appropriate operating-system sandbox.
