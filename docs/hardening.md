# Compiler hardening

The native compiler checks supported programs before emitting assembly.
Regression checks cover valid programs, rejection fixtures, runtime policies,
output preservation and successive compiler stages.

    make test hardening-check native-selfhost-check
    make native-check

The extended native check also runs deterministic arithmetic fuzz cases,
capacity checks, platform I/O checks and relational proof cases. It requires
Python 3. The default test suite uses z programs and shell wrappers.

The prover is conservative and has not been independently formally verified.
Native platform interfaces, the system assembler and linker, the operating
system and hardware remain trusted dependencies. Run untrusted programs in an
appropriate operating-system sandbox.
