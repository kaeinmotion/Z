CC = clang
CFLAGS = -std=c11 -D_DEFAULT_SOURCE -O2 -Wall -Wextra -Werror -Wno-unused-parameter -Isrc
TARGET = zc

SRCS = src/main.c src/lexer.c src/parser.c src/typecheck.c src/prover.c src/codegen.c src/smt2.c runtime/z_host.c
OBJS = $(SRCS:.c=.o)
Z_MODULES = $(wildcard bootstrap/*.z runtime/*.z)

all: rebuild

ifdef Z_STAGE0
# One checked rebuild supplies both tools, even for parallel make goals.
zbootstrap zexport: rebuild
else
zbootstrap: $(TARGET) runtime/z_rt.h runtime/checks.inc $(Z_MODULES)
	./$(TARGET) bootstrap/selfhost.z -o $@ --json

zexport: $(TARGET) runtime/z_rt.h runtime/checks.inc $(Z_MODULES) tools/export_selfhost.z
	./$(TARGET) tools/export_selfhost.z -o $@ --json
endif

bootstrap-compiler: zbootstrap

# Explicit rebuilds must never fall back to compiling the C frontend.
rebuild:
	LC_ALL=C sh tools/rebuild.sh

rebuild-check:
	LC_ALL=C sh tests/verify_rebuild.sh

zcomposed: $(TARGET) runtime/z_rt.h runtime/checks.inc $(Z_MODULES)
	./$(TARGET) bootstrap/composed_main.z -o $@ --json

export-selfhost: zexport $(Z_MODULES)
	./zexport bootstrap/composed_main.z bootstrap/selfhost.z

export-runtime: zbootstrap
	sh tools/export_runtime.sh

runtime-check: zbootstrap
	sh tools/export_runtime.sh --check
	mkdir -p tests/bin
	./zbootstrap runtime/checks.z tests/bin/runtime-allocation.c tests/bin/runtime-allocation
	./tests/bin/runtime-allocation

z-test: zbootstrap
	mkdir -p tests/bin
	./zbootstrap tools/test_compiler.z tests/bin/z-test.c tests/bin/z-test
	./tests/bin/z-test ./zbootstrap tests/bin/z-behavior.c tests/bin/z-behavior > tests/bin/z-test.log 2>&1 || { cat tests/bin/z-test.log; exit 1; }
	@echo "Z compiler acceptance checks passed"

composed-check: zcomposed
	LC_ALL=C bash tests/verify_composed.sh

selfhost-check: $(TARGET) zexport
	LC_ALL=C bash tests/verify_selfhost.sh

core-selfhost-check: $(TARGET)
	LC_ALL=C sh tests/verify_core_selfhost.sh

$(TARGET): $(OBJS)
	$(CC) $(CFLAGS) -o $@ $^

%.o: %.c src/common.h src/lexer.h src/ast.h src/types.h src/prover.h src/codegen.h src/smt2.h
	$(CC) $(CFLAGS) -c -o $@ $<

test: $(TARGET) zexport
	$(MAKE) runtime-check
	$(MAKE) z-test
	python3 tests/verify_bootstrap_arithmetic.py
	./tests/run_tests.sh
	python3 tests/verify_hardening.py
	sh tests/test_installer.sh
	sh tests/test_installer_incomplete_stage.sh
	sh tests/test_exporter.sh
	sh tests/test_smt2_expr.sh
	sh tests/test_expr_ast.sh

verify-san: $(TARGET)
	./tests/verify_sanitizers.sh

hardening-check: $(TARGET)
	python3 tests/verify_hardening.py
	bash tests/verify_compiler_san.sh

verify-smt: $(TARGET)
	./tests/verify_smt.sh

bench: $(TARGET) zbootstrap
	./benchmarks/run_bench.sh
	python3 benchmarks/apps/verify_cases.py --include-seed
	python3 benchmarks/apps/compare.py --runs 7 --include-seed

bench-z: zbootstrap
	python3 benchmarks/apps/verify_cases.py
	python3 benchmarks/apps/compare.py --runs 7

clean:
	rm -f $(OBJS) $(TARGET) zbootstrap zcomposed zexport
	rm -rf benchmarks/bin tests/bin

.PHONY: export-runtime runtime-check z-test all bootstrap-compiler rebuild rebuild-check composed-check selfhost-check core-selfhost-check test verify-san hardening-check verify-smt bench bench-z clean export-selfhost
