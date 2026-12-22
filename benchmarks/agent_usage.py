#!/usr/bin/env python3
"""Summarize token usage from an explicitly supplied Codex session log."""
import argparse
from decimal import Decimal
import json
from pathlib import Path


def summarize(lines, rates=None):
    responses = {}
    for line in lines:
        record = json.loads(line)
        if record.get("type") != "token_usage_record":
            continue
        payload = record["payload"]
        response = payload["response_id"]
        usage = (payload["model"], payload["usage"])
        if response in responses and responses[response] != usage:
            raise ValueError("Conflicting usage for a response")
        responses[response] = usage
    if not responses:
        raise ValueError("No token usage records")
    models = sorted({model for model, _ in responses.values()})
    totals = {"input_tokens": 0, "cached_input_tokens": 0,
              "cache_write_input_tokens": 0, "output_tokens": 0,
              "reasoning_output_tokens": 0}
    for _, usage in responses.values():
        for key in totals:
            value = usage.get(key, 0)
            if type(value) is not int or value < 0:
                raise ValueError("Invalid token count")
            totals[key] += value
    def token_counts(usage):
        cached = usage.get("cached_input_tokens", 0)
        writes = usage.get("cache_write_input_tokens", 0)
        uncached = usage.get("input_tokens", 0) - cached - writes
        output = usage.get("output_tokens", 0)
        if uncached < 0 or usage.get("reasoning_output_tokens", 0) > output:
            raise ValueError("Inconsistent token counts")
        return {"uncached_input": uncached, "cached_input": cached,
                "cache_write": writes, "output": output}

    requests = [(usage, token_counts(usage)) for _, usage in responses.values()]
    cost = None
    if rates is not None:
        if len(models) != 1:
            raise ValueError("Pricing requires one model per log")
        if rates.get("model", models[0]) != models[0]:
            raise ValueError("Pricing model does not match the session")
        prices = {key: Decimal(str(rates[key])) for key in requests[0][1]}
        if any(not price.is_finite() or price < 0 for price in prices.values()):
            raise ValueError("Rates must be finite and nonnegative")
        threshold = rates.get("long_context_threshold")
        input_multiplier = Decimal(str(rates.get("long_context_input_multiplier", 1)))
        output_multiplier = Decimal(str(rates.get("long_context_output_multiplier", 1)))
        if (threshold is not None and (type(threshold) is not int or threshold < 0)
                or any(not x.is_finite() or x < 0 for x in (input_multiplier, output_multiplier))):
            raise ValueError("Invalid long-context pricing")
        total = Decimal(0)
        for usage, counts in requests:
            long_context = threshold is not None and usage.get("input_tokens", 0) > threshold
            for key, count in counts.items():
                multiplier = (output_multiplier if key == "output" else input_multiplier) if long_context else 1
                total += Decimal(count) * prices[key] * multiplier
        cost = str(total / 1000000)
    return {"models": models, "responses": len(responses), **totals,
            "estimated_cost_usd": cost}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("session", type=Path)
    parser.add_argument("--rates", type=Path, help="USD per million tokens by category")
    args = parser.parse_args()
    try:
        rates = json.loads(args.rates.read_text()) if args.rates else None
        with args.session.open() as stream:
            result = summarize(stream, rates)
        print(json.dumps(result, indent=2))
    except (OSError, ValueError, KeyError, ArithmeticError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
