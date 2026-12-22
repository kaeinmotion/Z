#!/usr/bin/env python3
"""Summarize independently recorded agent attempts in JSON Lines format."""

import argparse
import json
import math
import statistics
from collections import defaultdict
from pathlib import Path


def summarize(records):
    groups = defaultdict(list)
    seen = set()
    for record in records:
        language, task, run = (record[key] for key in ("language", "task", "run"))
        identity = (language, task, run)
        if identity in seen:
            raise ValueError(f"Duplicate attempt {identity}")
        seen.add(identity)
        for key in ("completed", "verified", "correct"):
            if type(record[key]) is not bool:
                raise ValueError(f"{key} must be a boolean")
        if record["correct"] and not record["completed"]:
            raise ValueError("An incomplete attempt cannot be correct")
        for key in ("seconds", "cost_usd"):
            value = record[key]
            if value is not None and (type(value) not in (int, float) or
                                      not math.isfinite(value) or value < 0):
                raise ValueError(f"{key} must be nonnegative or null")
        groups[language].append(record)
    result = {}
    for language, attempts in sorted(groups.items()):
        timing = [r["seconds"] for r in attempts if r["seconds"] is not None]
        costs = [r["cost_usd"] for r in attempts if r["cost_usd"] is not None]
        result[language] = {
            "attempts": len(attempts),
            "tasks": sorted({r["task"] for r in attempts}),
            **{key + "_rate": sum(r[key] for r in attempts) / len(attempts)
               for key in ("completed", "verified", "correct")},
            "median_seconds": statistics.median(timing) if timing else None,
            "timed_attempts": len(timing),
            "total_cost_usd": sum(costs) if costs else None,
            "costed_attempts": len(costs),
        }
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("records", type=Path)
    args = parser.parse_args()
    try:
        with args.records.open() as stream:
            records = [json.loads(line) for line in stream if line.strip()]
        if not records:
            raise ValueError("No attempts recorded")
        print(json.dumps(summarize(records), indent=2, allow_nan=False))
    except (KeyError, TypeError, ValueError, OSError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
