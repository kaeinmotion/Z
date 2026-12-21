"""Compare Z token records with the seed lexer over repository Z sources."""

import subprocess
import sys
import tempfile
from pathlib import Path


def main() -> int:
    root = Path(__file__).resolve().parents[1]
    oracle = root / "tests/bin/lexer_oracle"
    scanner = root / "tests/bin/lexer_diff"
    tracked = subprocess.run(
        ["git", "-C", str(root), "ls-files", "-z", "--", "*.z", "*.zsrc"],
        check=True,
        capture_output=True,
    ).stdout
    sources = [root / raw.decode() for raw in tracked.split(b"\0") if raw]
    sources = sorted(path for path in sources if path.stat().st_size < 400000)
    failures = 0
    checked = 0

    def compare(source: Path, label: str | None = None) -> bool:
        if label is None:
            label = str(source.relative_to(root))
        expected = subprocess.run(
            [str(oracle), str(source)], capture_output=True, check=False
        )
        actual = subprocess.run(
            [str(scanner), str(source)], capture_output=True, check=False
        )
        if expected.returncode != actual.returncode:
            print(
                f"lexer acceptance differs for {label}: "
                f"seed={expected.returncode}, z={actual.returncode}",
                file=sys.stderr,
            )
            return False
        if expected.stdout != actual.stdout:
            print(f"lexer output differs for {label}", file=sys.stderr)
            return False
        return True

    for source in sources:
        checked += 1
        if not compare(source):
            failures += 1

    invalid_sources = {
        "bad_escape": b'"bad\\q"\n',
        "unterminated_string": b'"open\n',
        "bad_exponent": b"1e+\n",
        "bare_exponent": b"1e\n",
        "negative_exponent_without_digits": b"1e-\n",
        "decimal_without_fraction": b"1.\n",
        "multiple_decimal_points": b"1.2.3\n",
        "exponent_after_decimal": b".5e+\n",
        "integer_overflow": b"9223372036854775808\n",
        "mismatched_delimiter": b"([)]\n",
        "unclosed_delimiter": b"(\n",
        "unexpected_character": b"$\n",
        "tab_indentation": b"\tpass\n",
        "inline_tab": b"x\t+ 1\n",
        "trigraph_in_string": b'"??="\n',
        "inconsistent_dedent": b"def f():\n    pass\n  pass\n",
        "indentation_depth": b"".join(b" " * (4 * depth) + b"pass\n" for depth in range(33)),
        "too_many_line_tokens": (b"x " * 513) + b"\n",
        "too_many_delimiters": (b"(" * 65) + (b")" * 65) + b"\n",
    }
    with tempfile.TemporaryDirectory(prefix="z-lexer-invalid-") as tmp:
        for name, content in invalid_sources.items():
            source = Path(tmp) / f"{name}.zsrc"
            source.write_bytes(content)
            checked += 1
            if not compare(source, name):
                failures += 1

        numeric_sources = {
            "integer_boundaries": b"0 1 9223372036854775807 -9223372036854775808\n",
            "decimal_forms": b"0.0 .5 1.25 1. 10.0\n",
            "exponent_forms": b"1e0 1E+3 2.5e-4 .75E2\n",
            "numeric_operators": b"a-1 a+-2 3//2 3%2 4.0/2.0\n",
        }
        for name, content in numeric_sources.items():
            source = Path(tmp) / f"{name}.zsrc"
            source.write_bytes(content)
            checked += 1
            if not compare(source, name):
                failures += 1

    if failures:
        print(f"{failures}/{checked} lexer corpus comparisons failed", file=sys.stderr)
        return 1
    print(f"Z lexer matches seed tokens and diagnostics for {checked} corpus cases")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
