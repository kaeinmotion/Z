#!/usr/bin/env python3
"""Summarize independently verified agent comparison reports by task."""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import statistics

from benchmarks.run_agent_comparison import DEFAULT_TASK, FILES


def summarize(reports):
    if not reports:
        raise ValueError("At least one report is required")
    if len({(r["model"], r["codex_version"]) for r in reports}) != 1:
        raise ValueError("Reports must use the same model and CLI version")
    groups = defaultdict(list)
    for report in reports:
        groups[report.get("task", DEFAULT_TASK)].append(report)
    summary = {}
    for task, trials in sorted(groups.items()):
        for key in ("fingerprints", "platform", "rates"):
            values = {json.dumps(trial.get(key), sort_keys=True) for trial in trials}
            if len(values) != 1:
                raise ValueError(f"{task}: reports have different {key}")
        summary[task] = {}
        for language in FILES:
            results = [trial["results"][language] for trial in trials]
            costs = [float(r["estimated_cost_usd"]) for r in results
                     if r.get("estimated_cost_usd") is not None]
            summary[task][language] = {
                "attempts": len(results),
                "completed": sum(bool(r["completed"]) for r in results),
                "verified": sum(bool(r["verified"]) for r in results),
                "correct": sum(bool(r["correct"]) for r in results),
                "median_seconds": statistics.median(r["seconds"] for r in results),
                "cost_samples": len(costs),
                "median_estimated_cost_usd": statistics.median(costs) if costs else None,
            }
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reports", nargs="+", type=Path)
    args = parser.parse_args()
    reports = [json.loads(path.read_text()) for path in args.reports]
    try:
        summary = summarize(reports)
    except ValueError as exc:
        parser.error(str(exc))
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
