z programming language
======================

z is a statically verified programming language with Python-like syntax.
The compiler checks supported safety and contract obligations and emits C11
for native compilation. The z-written compiler can compile its own source.

Quick Start
-----------

* Build the compiler with `make`.
* Verify a program with `./zc tests/valid_binary_search.z --verify-only --json`.
* Compile a program with `./zc tests/valid_binary_search.z -o bsearch --json`.
* Run the test suite with `make test`.
* Build the self-hosted compiler with `make bootstrap-compiler`.

Builds require Clang and Make. The test and bootstrap tools also use Python 3.
The benchmark suite uses Rust when running the Rust implementations.

Essential Documentation
-----------------------

* [Self-hosting](docs/self-hosting.md) covers the bootstrap procedure and compiler scope.
* [Hardening](docs/hardening.md) describes verification checks and implementation limits.
* [Agent guidance](AGENTS.md) documents z syntax, contracts and ownership rules.
* [Core compiler](bootstrap/CORE_COMPILER.md) describes the historical scalar compiler.

Who Are You?
============

* z Programmer
* Compiler Developer
* Verification Engineer
* Performance Engineer
* AI Coding Assistant

For Specific Users
==================

z Programmer
------------

Source files use the `.z` extension. The compiler accepts `--json` for
machine-readable diagnostics and proof results.

```sh
./zc program.z --verify-only --json
./zc program.z -o program --json
./zc program.z --emit-c program.c --json
```

Use `requires` and `ensures` for function contracts, `invariant` for loop
properties, and `decreases` for termination metrics. Examples are in
[tests](tests/).

Compiler Developer
-----------------

The seed compiler is in [src](src/). The z compiler is developed in
[bootstrap](bootstrap/), with its standalone source in
[bootstrap/selfhost.z](bootstrap/selfhost.z). The native runtime is in
[runtime](runtime/).

After changing the modular compiler, regenerate the standalone source and
check the bootstrap.

```sh
python3 tools/export_selfhost.py
make composed-check
make selfhost-check
```

Verification Engineer
---------------------

Run the proof tests and sanitizer checks.

```sh
make test
make hardening-check
make verify-san
make verify-smt
```

Performance Engineer
--------------------

The [benchmarks](benchmarks/) directory contains z, C and Rust comparisons.
The [application comparisons](benchmarks/apps/README.md) include independent
output checks and recorded timings.

```sh
make bench
make bootstrap-compiler
python3 benchmarks/apps/verify_cases.py
python3 benchmarks/apps/compare.py --runs 7
```

AI Coding Assistant
-------------------

Read [AGENTS.md](AGENTS.md) before editing z code. Use `--json` to inspect
proof results and diagnostics. When changing the compiler, run the
self-host check as well as the relevant tests.
