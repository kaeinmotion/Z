CC = clang
CFLAGS = -std=c11 -D_DEFAULT_SOURCE -O2 -Wall -Wextra -Werror -Wno-unused-parameter -Isrc
TARGET = zc

SRCS = src/main.c src/lexer.c src/parser.c src/typecheck.c src/prover.c src/codegen.c src/smt2.c runtime/z_host.c
OBJS = $(SRCS:.c=.o)
Z_MODULES = $(wildcard bootstrap/*.z runtime/*.z)
Z_BUILD_INPUTS = Makefile $(filter-out bootstrap/native_%.z,$(Z_MODULES)) \
	$(filter-out tools/native_%.z,$(wildcard tools/*.z)) tools/rebuild.sh \
	runtime/z_rt.h runtime/z_host.c runtime/z_host.h runtime/checks.inc

all: native-tools

# One checked rebuild supplies both tools, even for parallel make goals.
zbootstrap zexport: .z-build-stamp
	@test -x $@

# Rebuild when inputs change, a tool is missing, or a stage is explicitly selected.
ifneq ($(words $(wildcard zbootstrap zexport)),2)
.z-build-stamp: force-z-build
endif
ifdef Z_STAGE0
.z-build-stamp: force-z-build
endif
.z-build-stamp: $(Z_BUILD_INPUTS)
	$(MAKE) rebuild

force-z-build:

# Explicit disaster recovery when no previous Z executable is available.
seed-bootstrap: $(TARGET)
	./$(TARGET) bootstrap/selfhost.z -o zbootstrap --json
	./$(TARGET) tools/export_selfhost.z -o zexport --json
	rm -f .z-build-stamp

bootstrap-compiler: native-tools

# Explicit rebuilds must never fall back to compiling the C frontend.
rebuild:
	LC_ALL=C sh tools/rebuild.sh
	touch .z-build-stamp

rebuild-check:
	LC_ALL=C sh tests/verify_rebuild.sh

zcomposed: zbootstrap zexport $(Z_MODULES)
	mkdir -p tests/bin
	./zexport bootstrap/composed_main.z tests/bin/composed.z
	./zbootstrap tests/bin/composed.z tests/bin/composed.c $@

export-selfhost: zexport $(Z_MODULES)
	./zexport bootstrap/composed_main.z bootstrap/selfhost.z

export-runtime: zbootstrap
	sh tools/export_runtime.sh

runtime-check: zbootstrap
	sh tools/export_runtime.sh --check
	sh tests/verify_runtime_exporter.sh
	mkdir -p tests/bin
	./zbootstrap runtime/checks.z tests/bin/runtime-allocation.c tests/bin/runtime-allocation
	./tests/bin/runtime-allocation
	./zbootstrap tests/valid_runtime_file_slots.z tests/bin/runtime-file-slots.c tests/bin/runtime-file-slots
	./tests/bin/runtime-file-slots

z-test: zbootstrap
	mkdir -p tests/bin
	./zbootstrap tools/test_compiler.z tests/bin/z-test.c tests/bin/z-test
	./tests/bin/z-test ./zbootstrap tests/bin/z-behavior.c tests/bin/z-behavior > tests/bin/z-test.log 2>&1 || { cat tests/bin/z-test.log; exit 1; }
	@echo "Z compiler acceptance checks passed"

composed-check: $(TARGET) zcomposed
	LC_ALL=C bash tests/verify_composed.sh

selfhost-check: $(TARGET) zexport
	LC_ALL=C bash tests/verify_selfhost.sh

core-selfhost-check: $(TARGET)
	LC_ALL=C sh tests/verify_core_selfhost.sh

$(TARGET): $(OBJS)
	$(CC) $(CFLAGS) -o $@ $^

%.o: %.c src/common.h src/lexer.h src/ast.h src/types.h src/prover.h src/codegen.h src/smt2.h
	$(CC) $(CFLAGS) -c -o $@ $<

legacy-test: runtime-check z-test zexport
	python3 tests/verify_bootstrap_arithmetic.py
	sh tests/test_installer.sh
	sh tests/test_installer_incomplete_stage.sh
	sh tests/test_exporter.sh
	sh tests/test_bootstrap_cli.sh ./zbootstrap

z-test-native: native-tools
	sh tools/z_native.sh tools/native_test_suite.z -o .z-native/test-suite --json > /dev/null
	.z-native/test-suite

test: native-tools z-test-native
	sh tests/verify_native_suite_manifest.sh
	sh tests/verify_native_policy.sh
	sh tests/verify_native_build.sh
	sh tests/verify_native_install.sh
	sh tests/verify_native_stdlib.sh

# Additional differential tests against the optional C seed.
seed-test: $(TARGET) test
	./tests/run_tests.sh
	python3 tests/verify_hardening.py
	sh tests/test_smt2_expr.sh
	sh tests/test_expr_ast.sh

verify-san: $(TARGET)
	./tests/verify_sanitizers.sh

legacy-hardening-check: zbootstrap
	python3 tests/verify_bootstrap_arithmetic.py
	sh tests/verify_z_sanitizers.sh

hardening-check: z-test-native
	sh tests/verify_native_post_witness.sh
	@echo "Native hardening fixtures passed"

# Optional Python-driven checks against generated proof cases.
native-reference-hardening-check: native-tools
	python3 tests/verify_native_rejections.py
	python3 tests/verify_native_relations.py

.PHONY: native-reference-hardening-check

native-tools: .z-native/bootstrap.stamp

.z-native/bootstrap.stamp: $(filter-out bootstrap/selfhost.z,$(wildcard bootstrap/*.z runtime/*.z)) tools/native_arm64.z tools/native_x64.z tools/native_build.z tools/export_selfhost.z tools/bootstrap_native.sh tools/link_native.sh bootstrap/seeds/arm64.s.gz bootstrap/seeds/x64.s.gz
	sh tools/bootstrap_native.sh
	touch $@

native-check: native-tools zbootstrap zexport
	sh tests/verify_native_backend.sh
	python3 tests/verify_native_fuzz.py --count 8
	python3 tests/verify_native_capacity.py --require-native
	python3 tests/verify_native_rejections.py --reference

native-selfhost-check: native-tools
	sh tests/verify_native_selfhost.sh

seed-hardening-check: $(TARGET)
	python3 tests/verify_hardening.py
	bash tests/verify_compiler_san.sh

verify-smt: $(TARGET)
	./tests/verify_smt.sh

legacy-bench: $(TARGET) zbootstrap
	./benchmarks/run_bench.sh
	python3 benchmarks/apps/verify_cases.py --include-seed
	python3 benchmarks/apps/compare.py --runs 7 --include-seed

bench: bench-native

bench-native: native-tools
	python3 benchmarks/apps/compare_native.py --runs 7

bench-z: zbootstrap
	python3 benchmarks/apps/verify_cases.py
	python3 benchmarks/apps/compare.py --runs 7

clean:
	rm -f $(OBJS) $(TARGET) zcomposed
	rm -rf benchmarks/bin tests/bin .z-native

clean-bootstrap: clean
	rm -f zbootstrap zexport .z-build-stamp

.PHONY: z-test-native bench legacy-bench bench-native legacy-test legacy-hardening-check force-z-build seed-bootstrap seed-test seed-hardening-check export-runtime runtime-check z-test all bootstrap-compiler rebuild rebuild-check composed-check selfhost-check core-selfhost-check test verify-san hardening-check native-tools native-check native-selfhost-check verify-smt bench bench-z clean clean-bootstrap export-selfhost
