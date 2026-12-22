# Compiler migration

The native z compiler has replaced the C frontend and C runtime in the
supported build, installation and development workflows. The old C sources
and their tests are available in Git history.

The compiler remains subject to the limits described in
[native bootstrap](native-backend.md). A fixed point establishes agreement
between compiler stages for the compiler source. It does not establish
correctness for every possible z program.
