#!/usr/bin/env python3
"""Run isolated Codex authoring sessions and verify their outputs independently."""
import argparse
import hashlib
from decimal import Decimal
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
TASKS = {
    "histogram": """Generate 4096 values using a[i] = (3*i*i + 17*i + 11) % 251 for i from 0
through 4095. Find the most frequent value and its frequency. Break ties by
choosing the smaller value. Print the value and frequency on separate lines.
Compile and run your program and verify the result independently.
""",
    "increasing-run": """Generate 2048 values using a[i] = (37*i + i//7) % 97 for i from 0
through 2047. Find the length and zero-based starting index of the longest
strictly increasing contiguous run. Break ties by choosing the earliest
start. Print the length and start on separate lines. Compile, run and verify
the result independently.
""",
    "window-sum": """Generate 2048 values using a[i] = (i*i + 23*i + 7) % 101 for i from 0
through 2047. Among all contiguous windows of exactly 9 values, find the
largest sum and its zero-based starting index. Break ties by choosing the
earliest start. Print the sum and start on separate lines. Compile, run and
verify the result independently.
""",
}
DEFAULT_TASK = "histogram"
FILES = {"z": "run.z", "C": "run.c", "Rust": "run.rs"}


def input_fingerprints(task):
    """Identify the exact compiler, guidance and library used by a trial."""
    arch = {"arm64": "arm64", "x86_64": "x64"}.get(platform.machine())
    if not arch:
        raise RuntimeError("Unsupported native architecture")

    def digest(paths):
        value = hashlib.sha256()
        for path in sorted(paths):
            name = path.relative_to(ROOT).as_posix().encode()
            content = path.read_bytes()
            value.update(len(name).to_bytes(8, "big"))
            value.update(name)
            value.update(len(content).to_bytes(8, "big"))
            value.update(content)
        return value.hexdigest()

    return {
        "guidance_sha256": hashlib.sha256((ROOT / "docs/agent-quickstart.md").read_bytes()).hexdigest(),
        "compiler_sha256": hashlib.sha256((ROOT / ".z-native" / f"driver-{arch}").read_bytes()).hexdigest(),
        "task_sha256": hashlib.sha256(TASKS[task].encode()).hexdigest(),
        "environment_sha256": digest([
            ROOT / ".z-native/zdiagnostic", ROOT / "docs/native-backend.md",
            ROOT / "tools/z_native.sh", ROOT / "tools/link_native.sh",
            ROOT / "benchmarks/run_agent_comparison.py",
            *(path for path in (ROOT / "stdlib").rglob("*") if path.is_file()),
        ]),
    }


def expected_output(task=DEFAULT_TASK):
    if task == "histogram":
        counts = [0] * 251
        for i in range(4096):
            counts[(3 * i * i + 17 * i + 11) % 251] += 1
        best = max(range(251), key=lambda value: (counts[value], -value))
        return f"{best}\n{counts[best]}\n"
    if task == "increasing-run":
        values = [(37 * i + i // 7) % 97 for i in range(2048)]
        start = 0
        runs = []
        for i in range(1, len(values)):
            if values[i] <= values[i - 1]:
                runs.append((i - start, start))
                start = i
        runs.append((len(values) - start, start))
        length, start = max(runs, key=lambda pair: (pair[0], -pair[1]))
        return f"{length}\n{start}\n"
    if task == "window-sum":
        values = [(i * i + 23 * i + 7) % 101 for i in range(2048)]
        sums = [sum(values[i:i + 9]) for i in range(len(values) - 8)]
        start = max(range(len(sums)), key=lambda i: (sums[i], -i))
        return f"{sums[start]}\n{start}\n"
    raise ValueError(f"Unknown task {task}")


def usage_from_events(output):
    usage = []
    for line in output.splitlines():
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            continue
        if event.get("type") == "turn.completed" and isinstance(event.get("usage"), dict):
            usage.append(event["usage"])
    return {key: sum(item.get(key, 0) for item in usage)
            for key in ("input_tokens", "cached_input_tokens", "output_tokens")} if usage else None


def estimate_cost(usage, rates, model):
    if not usage or not rates or rates.get("model") != model:
        return None
    total = usage["input_tokens"]
    cached = usage["cached_input_tokens"]
    # Aggregated events cannot identify individual long-context requests.
    if cached > total or total > int(rates["long_context_threshold"]):
        return None
    cost = (Decimal(total - cached) * Decimal(rates["uncached_input"])
            + Decimal(cached) * Decimal(rates["cached_input"])
            + Decimal(usage["output_tokens"]) * Decimal(rates["output"]))
    return str(cost / Decimal(1000000))


def prepare(work, language, task=DEFAULT_TASK):
    work.mkdir()
    if language == "z":
        arch = {"arm64": "arm64", "x86_64": "x64"}.get(platform.machine())
        if not arch:
            raise RuntimeError("Unsupported native architecture")
        home = work / ".z-native"
        home.mkdir()
        for name in (f"driver-{arch}", "zdiagnostic"):
            shutil.copy2(ROOT / ".z-native" / name, home / name)
        tools = work / "tools"
        tools.mkdir()
        for name in ("z_native.sh", "link_native.sh"):
            shutil.copy2(ROOT / "tools" / name, tools / name)
        shutil.copytree(ROOT / "stdlib", work / "stdlib")
        shutil.copy2(ROOT / "docs/native-backend.md", work / "native-backend.md")
        shutil.copy2(ROOT / "docs/agent-quickstart.md", work / "AGENTS.md")
    (work / "task.md").write_text(TASKS[task])


def run_trial(language, work, executable, model, timeout, task=DEFAULT_TASK):
    prepare(work, language, task)
    prompt = (f"Implement the task in task.md using {language}. Save the source as "
              f"{FILES[language]}. Compile and run it, verify independently, and report results. "
              "Only use files in this workspace. For z use sh tools/z_native.sh run.z -o run --json.")
    command = [executable, "exec", "--json", "--ephemeral", "--no-subagents",
               "--ignore-user-config", "--ignore-rules", "--skip-git-repo-check", "--sandbox", "workspace-write",
               "--model", model, "--cd", str(work), prompt]
    env = os.environ.copy()
    if language == "z":
        env["Z_NATIVE_HOME"] = str(work / ".z-native")
    start = time.perf_counter()
    try:
        result = subprocess.run(command, cwd=work, env=env, stdin=subprocess.DEVNULL, capture_output=True,
                                text=True, timeout=timeout)
        elapsed = time.perf_counter() - start
    except subprocess.TimeoutExpired:
        return {"completed": False, "verified": False, "correct": False,
                "seconds": time.perf_counter() - start, "usage": None, "error": "timeout"}
    report = {"completed": result.returncode == 0, "verified": False, "correct": False,
              "seconds": elapsed, "usage": usage_from_events(result.stdout)}
    source = work / FILES[language]
    if result.returncode or not source.is_file():
        report["error"] = "agent failed or source missing"
        report["exit_code"] = result.returncode
        report["error_detail"] = (result.stderr or result.stdout)[-1000:]
        return report
    report["source"] = source.read_text()
    report.update(verify_program(language, work, env, timeout, task))
    return report


def verify_program(language, work, env, timeout, task=DEFAULT_TASK):
    report = {"verified": False, "correct": False}
    binary = work / "verified-program"
    commands = {
        "z": ["sh", "tools/z_native.sh", FILES["z"], "-o", str(binary), "--json"],
        "C": ["clang", "-std=c11", "-O3", "-Wall", "-Wextra", "-Werror", FILES["C"], "-o", str(binary)],
        "Rust": [shutil.which("rustc") or str(Path.home() / ".cargo/bin/rustc"),
                 "-C", "opt-level=3", FILES["Rust"], "-o", str(binary)],
    }
    try:
        build = subprocess.run(commands[language], cwd=work, env=env, capture_output=True,
                               text=True, timeout=timeout)
        report["verified"] = build.returncode == 0
        if not report["verified"]:
            report["diagnostic"] = (build.stdout or build.stderr)[-1000:]
        if report["verified"]:
            run = subprocess.run([binary], cwd=work, capture_output=True, text=True, timeout=timeout)
            report["correct"] = run.returncode == 0 and run.stdout == expected_output(task)
    except subprocess.TimeoutExpired:
        report["error"] = "independent verification timed out"
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--task", choices=TASKS, default=DEFAULT_TASK)
    parser.add_argument("--model", required=True, help="Same Codex model for all languages")
    parser.add_argument("--codex", default="codex")
    parser.add_argument("--timeout", type=int, default=300)
    parser.add_argument("--rates", type=Path, help="Optional model rates JSON for estimated costs")
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    if args.timeout <= 0:
        parser.error("--timeout must be positive")
    executable = shutil.which(args.codex)
    if not executable:
        parser.error("Codex CLI not found")
    rates = json.loads(args.rates.read_text()) if args.rates else None
    if rates and rates.get("model") != args.model:
        parser.error("Rate model must match --model")
    fingerprints = input_fingerprints(args.task)
    with tempfile.TemporaryDirectory(prefix="z-agent-comparison-") as directory:
        root = Path(directory)
        with ThreadPoolExecutor(max_workers=3) as pool:
            futures = {lang: pool.submit(run_trial, lang, root / lang, executable,
                                         args.model, args.timeout, args.task) for lang in FILES}
            results = {lang: future.result() for lang, future in futures.items()}
    for result in results.values():
        result["estimated_cost_usd"] = estimate_cost(result["usage"], rates, args.model)
    version = subprocess.run([executable, "--version"], capture_output=True, text=True, check=True).stdout.strip()
    if fingerprints != input_fingerprints(args.task):
        raise RuntimeError("Benchmark inputs changed during the trial; discard this result")
    report = {"task": args.task, "fingerprints": fingerprints, "model": args.model, "codex_version": version, "platform": platform.platform(),
              "timing": "CLI process start through exit, including task reading and agent verification",
              "rates": rates, "results": results}
    args.output.write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))
    if not all(item["correct"] for item in results.values()):
        raise SystemExit(1)


if __name__ == "__main__":
    main()
