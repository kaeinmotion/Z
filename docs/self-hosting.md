# Self-hosting

The acceptance gate is `make selfhost-check`. It builds the z-written compiler
with the C compiler, compiles its source through successive stages, compares
generated C, runs a generated program, and checks rejection of invalid
programs. `make core-selfhost-check` covers a smaller compiler independently.

## Implementation plan

- [x] Establish the restricted core compiler fixed point and test its emitted code.
- [ ] Extend the bootstrap frontend to cover every construct used in
  `bootstrap/zc.z` and its imports. Exercise each addition with valid and
  invalid source fixtures.
- [ ] Complete proof checking for the supported language, including branch and
  loop facts, arithmetic, calls, ownership, and termination.
- [ ] Compile the full bootstrap source through stages 2, 3, and 4, compare
  outputs, and check positive and negative programs with the resulting compiler.
- [ ] Run `make test`, `make verify-san`, and `make selfhost-check` before
  declaring the full bootstrap complete.

The C compiler remains necessary to build the initial bootstrap until the full
gate passes. Generated programs currently use the C runtime in `runtime/z_rt.h`.

The bootstrap also has a restricted struct-program frontend. It supports
scalar fields, constructors, field access and assignment, simple typed
functions, and floating-point arithmetic. It rejects unsupported control flow,
integer arithmetic, and contracts in struct programs. The separate
`tests/verify_struct_program.sh` checks generated code against the C compiler
and exercises rejection cases.
