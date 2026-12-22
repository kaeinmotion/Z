import unittest
from unittest.mock import patch

from benchmarks.apps import compare


class RunMetadataTests(unittest.TestCase):
    def test_metadata_records_environment_tools_commands_and_run_count(self):
        metadata = compare.run_metadata(7, "rustc")

        self.assertEqual(metadata["runs"], 7)
        self.assertEqual(metadata["implementations"], ["z-selfhost", "C", "Rust"])
        self.assertIn("z", compare.run_metadata(7, "rustc", include_seed=True)["implementations"])
        self.assertEqual(set(metadata["platform"]), {"system", "release", "machine", "python"})
        self.assertEqual(set(metadata["tools"]), {"clang", "rustc", "z_revision"})
        self.assertIn("version", metadata["tools"]["clang"])
        self.assertIn("version", metadata["tools"]["rustc"])
        self.assertEqual(metadata["commands"]["clang_flags"], list(compare.CLANG_FLAGS))
        self.assertEqual(metadata["commands"]["rust_flags"], list(compare.RUST_FLAGS))
        templates = metadata["commands"]["templates"]
        self.assertEqual(templates["z_seed"][0], "./zc")
        self.assertEqual(templates["z_selfhost"][0], "./zbootstrap")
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
