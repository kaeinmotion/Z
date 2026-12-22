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
    uncached = (totals["input_tokens"] - totals["cached_input_tokens"]
                - totals["cache_write_input_tokens"])
    if uncached < 0 or totals["reasoning_output_tokens"] > totals["output_tokens"]:
        raise ValueError("Inconsistent token counts")
    cost = None
    if rates is not None:
        if len(models) != 1:
            raise ValueError("Pricing requires one model per log")
        counts = {"uncached_input": uncached, "cached_input": totals["cached_input_tokens"],
                  "cache_write": totals["cache_write_input_tokens"],
                  "output": totals["output_tokens"]}
        prices = {key: Decimal(str(rates[key])) for key in counts}
        if any(not price.is_finite() or price < 0 for price in prices.values()):
            raise ValueError("Rates must be finite and nonnegative")
        cost = str(sum(Decimal(counts[k]) * prices[k] for k in counts) / 1000000)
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
