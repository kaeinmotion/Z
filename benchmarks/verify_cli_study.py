#!/usr/bin/env python3
"""Rebuild saved CLI submissions and summarize their measured results."""
import argparse
import json
import os
from pathlib import Path
import statistics
import tempfile

from benchmarks.run_agent_comparison import DEFAULT_TASK, FILES, prepare, verify_program


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reports", nargs="+", type=Path)
    args = parser.parse_args()
    reports = [json.loads(path.read_text()) for path in args.reports]
    if len({r.get("task", DEFAULT_TASK) for r in reports}) != 1:
        parser.error("Summarize reports for one task at a time")
    if len({(r["model"], r["codex_version"]) for r in reports}) != 1:
        parser.error("Reports must use the same model and CLI version")
    for report in reports:
        for language, filename in FILES.items():
            result = report["results"][language]
            if "source" not in result:
                if result["correct"]:
                    raise RuntimeError("Correct result without source")
                continue
            with tempfile.TemporaryDirectory(prefix="z-cli-verify-") as directory:
                work = Path(directory) / language
                task = report.get("task", DEFAULT_TASK)
                prepare(work, language, task)
                (work / filename).write_text(result["source"])
                env = os.environ.copy()
                if language == "z":
                    env["Z_NATIVE_HOME"] = str(work / ".z-native")
                actual = verify_program(language, work, env, 180, task)
                if any(actual[key] != result[key] for key in ("verified", "correct")):
                    raise RuntimeError(f"{language}: saved result disagrees with verification")
    summary = {}
    for language in FILES:
        results = [report["results"][language] for report in reports]
        costs = [float(r["estimated_cost_usd"]) for r in results if r["estimated_cost_usd"] is not None]
        summary[language] = {
            "correct": sum(r["correct"] for r in results),
            "attempts": len(results),
            "median_seconds": statistics.median(r["seconds"] for r in results),
            "median_estimated_cost_usd": statistics.median(costs) if costs else None,
        }
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
