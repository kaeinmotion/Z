# The native bootstrap uses Z sources and generated assembly seeds.
all: native-tools

native-tools: .z-native/bootstrap.stamp

.z-native/bootstrap.stamp: $(wildcard bootstrap/*.z runtime/*.z) tools/native_arm64.z tools/native_x64.z tools/native_build.z tools/native_diagnostic.z tools/native_compare.z tools/export_selfhost.z tools/bootstrap_native.sh tools/link_native.sh bootstrap/seeds/arm64.s.gz bootstrap/seeds/x64.s.gz
	sh tools/bootstrap_native.sh
	touch $@

z-test-native: native-tools
	sh tools/z_native.sh tools/native_test_suite.z -o .z-native/test-suite --json > /dev/null
	.z-native/test-suite

test: z-test-native
	sh tests/verify_native_suite_manifest.sh
	sh tests/test_exporter.sh
	sh tests/verify_native_cli.sh
	sh tests/verify_native_policy.sh
	sh tests/verify_native_build.sh
	sh tests/verify_native_install.sh
	sh tests/verify_native_stdlib.sh

hardening-check: z-test-native
	sh tests/verify_native_boundaries.sh
	sh tests/verify_native_post_witness.sh
	sh tests/verify_native_lex_diagnostics.sh
	sh tests/verify_native_diagnostic.sh
	sh tests/verify_native_compare.sh
	@echo "Native hardening fixtures passed"

native-selfhost-check: native-tools
	sh tests/verify_native_selfhost.sh

native-check: test hardening-check native-selfhost-check
	sh tests/verify_native_backend.sh
	sh tests/verify_native_fuzz.sh
	sh tests/verify_native_zero_loops.sh
	sh tests/verify_native_capacity.sh
	sh tests/verify_native_relations.sh

native-reference-hardening-check: native-tools
	python3 tests/test_z_grammar.py
	python3 tests/verify_native_suite_manifest.py
	python3 tests/verify_native_fuzz.py --count 8
	python3 tests/verify_native_float.py
	python3 tests/verify_native_remainders.py
	python3 tests/verify_native_contracts.py
	python3 tests/verify_signed_sum.py
	python3 tests/verify_agent_window_example.py
	python3 tests/verify_native_mutations.py
	python3 tests/verify_native_capacity.py --require-native
	python3 tests/verify_native_rejections.py
	python3 tests/verify_native_zero_loops.py
	python3 tests/verify_native_zero_loops.py --check-fixture
	sh tests/verify_native_relations.sh

# Compatibility names use the native toolchain.
bootstrap-compiler rebuild: native-tools
selfhost-check rebuild-check: native-selfhost-check

bench: bench-native

bench-native: native-tools
	python3 benchmarks/apps/compare_native.py --runs 7

clean:
	rm -rf .z-native

clean-bootstrap: clean

.PHONY: all native-tools z-test-native test hardening-check native-selfhost-check native-check native-reference-hardening-check bootstrap-compiler rebuild selfhost-check rebuild-check bench bench-native clean clean-bootstrap
