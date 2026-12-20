#!/bin/bash
set -euo pipefail
export PATH="$HOME/.cargo/bin:$PATH"
mkdir -p benchmarks/bin

echo "============================================================"
echo "BENCHMARK 1: L1-Cache Compute Kernel (1024 x 1M iters = 1B ops)"
echo "============================================================"
./zc benchmarks/cpu_bench.z -o benchmarks/bin/cpu_z
clang -O3 -march=native benchmarks/cpu_bench.c -o benchmarks/bin/cpu_c
rustc -C opt-level=3 -C target-cpu=native benchmarks/cpu_bench.rs -o benchmarks/bin/cpu_rs

echo "--- z (zc: 100% proven, restrict + __builtin_assume) ---"
/usr/bin/time -p ./benchmarks/bin/cpu_z
echo "--- C (clang -O3 -march=native) ---"
/usr/bin/time -p ./benchmarks/bin/cpu_c
echo "--- Rust (rustc -C opt-level=3 -C target-cpu=native) ---"
/usr/bin/time -p ./benchmarks/bin/cpu_rs

echo ""
echo "============================================================"
echo "BENCHMARK 2: 1M-Element Dot Product x 500 iters"
echo "============================================================"
./zc benchmarks/dot_bench.z -o benchmarks/bin/dot_z
clang -O3 -march=native benchmarks/dot_bench.c -o benchmarks/bin/dot_c
rustc -C opt-level=3 -C target-cpu=native benchmarks/dot_bench.rs -o benchmarks/bin/dot_rs

echo "--- z (zc) ---"
/usr/bin/time -p ./benchmarks/bin/dot_z
echo "--- C (clang -O3 -march=native) ---"
/usr/bin/time -p ./benchmarks/bin/dot_c
echo "--- Rust (rustc -C opt-level=3 -C target-cpu=native) ---"
/usr/bin/time -p ./benchmarks/bin/dot_rs
