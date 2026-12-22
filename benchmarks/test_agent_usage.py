import json
import unittest

from benchmarks.agent_usage import summarize


class UsageTests(unittest.TestCase):
    def record(self, response="a", **changes):
        usage = {"input_tokens": 100, "cached_input_tokens": 40,
                 "cache_write_input_tokens": 10, "output_tokens": 20,
                 "reasoning_output_tokens": 5}
        usage.update(changes)
        return json.dumps({"type": "token_usage_record", "payload": {
            "response_id": response, "model": "test", "usage": usage}})

    def test_deduplication_and_pricing(self):
        record = self.record()
        rates = {"uncached_input": 2, "cached_input": 1, "cache_write": 3, "output": 4}
        result = summarize([record, record], rates)
        self.assertEqual(result["responses"], 1)
        self.assertEqual(result["estimated_cost_usd"], "0.00025")

    def test_unknown_cost(self):
        self.assertIsNone(summarize([self.record()])["estimated_cost_usd"])

    def test_invalid_usage(self):
        with self.assertRaises(ValueError):
            summarize([self.record(cached_input_tokens=101)])
        with self.assertRaises(ValueError):
            summarize([self.record(), self.record(output_tokens=1)])


if __name__ == "__main__":
    unittest.main()
