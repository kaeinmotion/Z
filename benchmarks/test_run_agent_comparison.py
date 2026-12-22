import unittest

from benchmarks.run_agent_comparison import TASKS, estimate_cost, expected_output, usage_from_events


class AgentComparisonTests(unittest.TestCase):
    def test_oracle(self):
        self.assertEqual(expected_output(), "11\n34\n")

    def test_task_oracles(self):
        self.assertEqual(expected_output("increasing-run"), "3\n0\n")
        self.assertEqual(expected_output("window-sum"), "753\n85\n")
        for task in TASKS:
            self.assertEqual(len(expected_output(task).splitlines()), 2)
        with self.assertRaises(ValueError):
            expected_output("unknown")

    def test_usage(self):
        events = '{"type":"turn.completed","usage":{"input_tokens":20,"cached_input_tokens":5,"output_tokens":3}}'
        self.assertEqual(usage_from_events(events), {
            "input_tokens": 20, "cached_input_tokens": 5, "output_tokens": 3
        })
        self.assertIsNone(usage_from_events("invalid"))

    def test_cost(self):
        rates = {"model": "test", "uncached_input": "1", "cached_input": "0.1",
                 "output": "2", "long_context_threshold": 100}
        usage = {"input_tokens": 20, "cached_input_tokens": 5, "output_tokens": 3}
        self.assertEqual(estimate_cost(usage, rates, "test"), "0.0000215")
        self.assertIsNone(estimate_cost(usage, rates, "other"))
        usage["input_tokens"] = 101
        self.assertIsNone(estimate_cost(usage, rates, "test"))


if __name__ == "__main__":
    unittest.main()
