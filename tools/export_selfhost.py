#!/usr/bin/env python3
"""Export the reachable compositional compiler as a single z source file."""
import argparse
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ENTRY = ROOT / "bootstrap/composed_main.z"
OUTPUT = ROOT / "bootstrap/selfhost.z"
IMPORT = re.compile(rb'^import "([^"\n]+)"[^\n]*(?:\n|$)', re.M)
MASK = re.compile(rb'#[^\n]*|"(?:\\.|[^"\\])*"')
FUNCTION = re.compile(rb'^(?:(?:@pure|@inline)\n)*def (\w+)\(', re.M)
CALL = re.compile(rb'\b(\w+)\s*\(')


def flatten(path, done, active):
    path = path.resolve()
    if path in active:
        raise ValueError(f"Import cycle at {path}")
    if path in done:
        return b""
    active.add(path)
    source = path.read_bytes()
    children = []
    for match in IMPORT.finditer(source):
        children.append(flatten(path.parent / match[1].decode(), done, active))
    active.remove(path)
    done.add(path)
    return b"".join(children) + IMPORT.sub(b"", source) + b"\n"


def export():
    source = flatten(ENTRY, set(), set())
    clean = MASK.sub(lambda match: b" " * len(match[0]), source)
    functions = list(FUNCTION.finditer(clean))
    bodies = {}
    for index, match in enumerate(functions):
        name = match[1]
        if name in bodies:
            raise ValueError(f"Duplicate function {name.decode()}")
        end = functions[index + 1].start() if index + 1 < len(functions) else len(source)
        bodies[name] = clean[match.end():end]
    reachable = set()
    pending = [b"main"]
    while pending:
        name = pending.pop()
        if name in reachable or name not in bodies:
            continue
        reachable.add(name)
        pending.extend(CALL.findall(bodies[name]))
    if b"main" not in reachable:
        raise ValueError("Missing main")
    parts = []
    for index, match in enumerate(functions):
        if match[1] in reachable:
            end = functions[index + 1].start() if index + 1 < len(functions) else len(source)
            parts.append(source[match.start():end].rstrip())
    return b"\n".join(parts) + b"\n"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    result = export()
    if args.check:
        if not OUTPUT.exists() or OUTPUT.read_bytes() != result:
            raise SystemExit("bootstrap/selfhost.z is out of date")
    else:
        OUTPUT.write_bytes(result)


if __name__ == "__main__":
    main()
