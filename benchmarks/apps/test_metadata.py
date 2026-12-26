import unittest
from unittest.mock import patch

from benchmarks.apps import compare
from benchmarks.apps.compare_native import paired_speedup


class RunMetadataTests(unittest.TestCase):
    def test_paired_speedup(self):
        self.assertEqual(paired_speedup({"Rust": [2, 8, 3], "z-native": [1, 4, 6]}),
                         {"median": 2, "candidate_wins": 2, "pairs": 3})
        for samples in (([], []), ([1], [1, 2]), ([1], [0])):
            with self.assertRaises(ValueError):
                paired_speedup(dict(zip(("Rust", "z-native"), samples)))

    def test_metadata_records_environment_tools_commands_and_run_count(self):
        metadata = compare.run_metadata(7, "rustc")

        self.assertEqual(metadata["runs"], 7)
        self.assertEqual(metadata["implementations"], ["z-native", "C", "Rust"])
        self.assertEqual(set(metadata["platform"]), {"system", "release", "machine", "python"})
        self.assertEqual(set(metadata["tools"]), {"clang", "rustc", "z_revision"})
        self.assertIn("version", metadata["tools"]["clang"])
        self.assertIn("version", metadata["tools"]["rustc"])
        self.assertEqual(metadata["commands"]["clang_flags"], list(compare.CLANG_FLAGS))
        self.assertEqual(metadata["commands"]["rust_flags"], list(compare.RUST_FLAGS))
        templates = metadata["commands"]["templates"]
        self.assertEqual(templates["z_native"][1], "tools/z_native.sh")
        self.assertEqual(templates["C"][0], "clang")
        self.assertEqual(templates["Rust"][0], "rustc")
        self.assertIn("<source.c>", templates["C"])
        self.assertIn("<source.rs>", templates["Rust"])

    def test_missing_repository_metadata_is_explicit(self):
        with patch("benchmarks.apps.compare.subprocess.run", side_effect=FileNotFoundError):
            metadata = compare.repository_revision()

        self.assertEqual(set(metadata), {"revision", "dirty"})
        self.assertIsNone(metadata["revision"])
        self.assertIsNone(metadata["dirty"])


if __name__ == "__main__":
    unittest.main()
