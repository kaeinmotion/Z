import unittest

from benchmarks.agent_results import summarize


class AgentResultsTests(unittest.TestCase):
    def test_rates_and_missing_costs(self):
        base = dict(language="z", task="sort", completed=True, verified=True,
                    correct=True, seconds=4, cost_usd=None)
        result = summarize([dict(base, run=1), dict(base, run=2, correct=False,
                                                    verified=False, seconds=8)])["z"]
        self.assertEqual(result["correct_rate"], 0.5)
        self.assertEqual(result["verified_rate"], 0.5)
        self.assertEqual(result["median_seconds"], 6)
        self.assertIsNone(result["total_cost_usd"])

    def test_duplicate_and_invalid_attempts(self):
        record = dict(language="C", task="sort", run=1, completed=True,
                      verified=False, correct=False, seconds=1, cost_usd=0.2)
        with self.assertRaises(ValueError):
            summarize([record, record])
        with self.assertRaises(ValueError):
            summarize([dict(record, completed=False, correct=True)])
        with self.assertRaises(ValueError):
            summarize([dict(record, seconds=-1)])


if __name__ == "__main__":
    unittest.main()
