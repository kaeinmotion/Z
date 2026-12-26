import unittest

from benchmarks.run_agent_comparison import FILES
from benchmarks.summarize_agent_matrix import summarize


class MatrixTests(unittest.TestCase):
    def test_separates_tasks_and_missing_costs(self):
        results = {language: {"completed": True, "verified": True, "correct": True,
                              "seconds": 4, "estimated_cost_usd": None}
                   for language in FILES}
        report = {"model": "test", "codex_version": "1", "results": results}
        summary = summarize([report, {**report, "task": "window-sum"}])
        self.assertEqual(set(summary), {"histogram", "window-sum"})
        self.assertEqual(summary["histogram"]["z"]["correct"], 1)
        self.assertIsNone(summary["window-sum"]["z"]["median_estimated_cost_usd"])

    def test_rejects_mixed_models(self):
        with self.assertRaises(ValueError):
            summarize([{"model": "a", "codex_version": "1"},
                       {"model": "b", "codex_version": "1"}])

    def test_rejects_changed_inputs_within_task(self):
        report = {"model": "test", "codex_version": "1", "fingerprints": {"compiler": "a"}}
        for key, value in (("fingerprints", {"compiler": "b"}),
                           ("platform", "other"), ("rates", {"output": "2"})):
            with self.subTest(key=key), self.assertRaises(ValueError):
                summarize([report, {**report, key: value}])


if __name__ == "__main__":
    unittest.main()
