#!/usr/bin/env python3
"""Compile and run the checked-window example shown to agents."""
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    guide = (ROOT / "docs/agent-quickstart.md").read_text()
    blocks = re.findall(r"```z\n(.*?)\n```", guide, re.DOTALL)
    examples = [block for block in blocks if 'import "stdlib/slices.z"' in block]
    if len(examples) != 1:
        raise AssertionError("Expected one checked-window example")
    source = examples[0].replace('"stdlib/slices.z"', f'"{ROOT}/stdlib/slices.z"')
    with tempfile.TemporaryDirectory(prefix="z-agent-example-") as directory:
        program = Path(directory) / "example.z"
        binary = Path(directory) / "example"
        program.write_text(source + "\n")
        subprocess.run(["sh", "tools/z_native.sh", program, "-o", binary, "--json"],
                       cwd=ROOT, check=True, capture_output=True, timeout=60)
        if subprocess.check_output([binary], text=True, timeout=30) != "9\n2\n":
            raise AssertionError("Checked-window example produced the wrong result")
    print("Agent checked-window example passed")


if __name__ == "__main__":
    main()
