#!/usr/bin/env python3
"""Regression tests for compiler boundary and arithmetic safety."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
import uuid

ROOT = Path(__file__).resolve().parents[1]
ZC = ROOT / "zc"


class CompilerHardening(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.directory = Path(self.temp.name)

    def source(self, text, name="input.z"):
        path = self.directory / name
        path.write_text(text)
        return path

    def compile(self, source, *args):
        return subprocess.run(
            [str(ZC), str(source), *map(str, args), "--json"],
            cwd=ROOT, capture_output=True, text=True, timeout=60,
        )

    def rejected(self, source, code, *args):
        result = self.compile(source, "--verify-only", *args)
        self.assertNotEqual(result.returncode, 0, result.stdout)
        report = json.loads(result.stdout)
        self.assertIn(code, [item["code"] for item in report["diagnostics"]])

    def test_signed_division_overflow(self):
        for operator in ("//", "%"):
            source = self.source(f"def main() -> i64:\n    x: i64 = -9223372036854775807 - 1\n    return x {operator} -1\n")
            self.rejected(source, "E_PROOF_OVERFLOW")

    def test_invalid_floats(self):
        for literal in ("1e+", "1e9999", "1e-9999"):
            source = self.source(f"def main() -> i64:\n    x: f64 = {literal}\n    return 0\n")
            self.rejected(source, "E_LEX_FLOAT")

    def test_parser_limits(self):
        self.rejected(self.source("def main() -> i64:\n    return " + "1+" * 600 + "1\n"),
                      "E_LEX_LIMIT")
        self.rejected(self.source("def main() -> i64:\n    return " + "(" * 80 + "1" + ")" * 80 + "\n"),
                      "E_LEX_LIMIT")
        self.rejected(self.source("def main() -> i64:\n    return (1]\n"), "E_LEX_DELIMITER")

    def test_nested_blocks(self):
        program = "def main() -> i64:\n"
        program += "".join("    " * (i + 1) + "if True:\n" for i in range(30))
        program += "    " * 31 + "pass\n    return 0\n"
        result = self.compile(self.source(program), "--verify-only")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_float_codegen(self):
        source = self.source("def main() -> i64:\n    print(1e0 / 2e0)\n    return 0\n")
        binary = self.directory / "program"
        result = self.compile(source, "-o", binary)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        run = subprocess.run([binary], capture_output=True, text=True, check=True)
        self.assertEqual(run.stdout.strip(), "0.5")

    def test_output_paths_are_arguments(self):
        source = self.source("def main() -> i64:\n    return 0\n")
        marker = ROOT / ("Z_HARDEN_" + uuid.uuid4().hex)
        self.addCleanup(lambda: marker.unlink(missing_ok=True))
        binary = self.directory / ("out$(touch " + marker.name + ")")
        result = self.compile(source, "-o", binary)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertTrue(binary.exists())
        self.assertFalse(marker.exists())

    def test_source_and_output_collisions(self):
        source = self.source("def main() -> i64:\n    return 0\n")
        original = source.read_bytes()
        link = self.directory / "alias"
        os.link(source, link)
        for args in (("--emit-c", link), ("-o", source), ("--emit-smt2", link)):
            result = self.compile(source, *args)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("E_OUTPUT_COLLISION", result.stdout)
            self.assertEqual(source.read_bytes(), original)

    def test_embedded_nul_is_rejected(self):
        path = self.directory / "input.z"
        path.write_bytes(b"def main() -> i64:\n    return 0\n\x00ignored")
        self.assertNotEqual(self.compile(path, "--verify-only").returncode, 0)

    def test_continue_must_decrease(self):
        source = self.source("""def main() -> i64:
    i: i64 = 0
    while i < 10:
        invariant i >= 0 and i <= 10
        decreases 10 - i
        if i == 0:
            continue
        i += 1
    return 0
""")
        self.rejected(source, "E_PROOF_TERM")

    def test_break_does_not_assume_loop_exit(self):
        source = self.source("""def main() -> i64:
    i: i64 = 0
    while i < 10:
        invariant i >= 0 and i <= 10
        decreases 10 - i
        break
    assert i >= 10
    return 0
""")
        self.rejected(source, "E_PROOF_ASSERT")

    def test_for_invariant_checks_next_index(self):
        source = self.source("""def main() -> i64:
    for i in range(0, 2):
        invariant i == 0
        pass
    return 0
""")
        self.rejected(source, "E_PROOF_INV_STEP")

    def test_loop_and_slice_restrictions(self):
        cases = [
            ("""def main() -> i64:
    while True:
        pass
    return 0
""", "E_PROOF_TERM"),
            ("""def main() -> i64:
    for i in range(0, 2):
        i = 0
    return 0
""", "E_TYPE_MUT"),
            ("""def main() -> i64:
    a: mut slice[i64] = alloc_i64(1)
    b: slice[i64] = a
    free_slice(a)
    return 0
""", "E_TYPE_SLICE_ALIAS"),
            ("""def main() -> i64:
    a: mut slice[i64] = alloc_i64(1)
    for i in range(0, 2):
        free_slice(a)
    return 0
""", "E_PROOF_OWNERSHIP"),
            ("""def effect() -> bool:
    print(1)
    return True
def f() -> i64:
    requires effect()
    return 0
""", "E_PURE"),
            ("""def main() -> i64:
    n: i64 = 3
    for i in range(0, n):
        n = 0
    return 0
""", "E_PROOF_FOR_BOUND"),
        ]
        for program, code in cases:
            with self.subTest(code=code):
                self.rejected(self.source(program), code)

    @unittest.skipUnless(os.environ.get("Z_SELFHOST"), "self-host stage not supplied")
    def test_selfhost_rejections(self):
        programs = [
            """def main() -> i64:
    x: i64 = -9223372036854775807 - 1
    return x // -1
""",
            """def main() -> i64:
    i: i64 = 0
    while i < 10:
        invariant i >= 0 and i <= 10
        decreases 10 - i
        if i == 0:
            continue
        i += 1
    return 0
""",
            """def main() -> i64:
    i: i64 = 0
    while i < 10:
        invariant i >= 0 and i <= 10
        decreases 10 - i
        break
    assert i >= 10
    return 0
""",
            """def main() -> i64:
    a: mut slice[i64] = alloc_i64(1)
    for i in range(0, 2):
        free_slice(a)
    return 0
""",
            """def main() -> i64:
    while True:
        pass
    return 0
""",
        ]
        for program in programs:
            with self.subTest(program=program):
                source = self.source(program)
                result = subprocess.run(
                    [os.environ["Z_SELFHOST"], str(source), str(self.directory / "out.c")],
                    capture_output=True, timeout=30,
                )
                self.assertEqual(result.returncode, 1, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
