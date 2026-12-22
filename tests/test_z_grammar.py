"""Check the editor grammar against representative z syntax."""
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1] / "editors/vscode"


class GrammarTest(unittest.TestCase):
    def test_language_registration(self):
        package = json.loads((ROOT / "package.json").read_text())
        grammar = json.loads((ROOT / "syntaxes/z.tmLanguage.json").read_text())
        language = package["contributes"]["languages"][0]
        self.assertIn(".z", language["extensions"])
        self.assertEqual(grammar["scopeName"], package["contributes"]["grammars"][0]["scopeName"])
        for rule in grammar["repository"].values():
            for key in ("match", "begin", "end"):
                if key in rule:
                    re.compile(rule[key])

    def test_syntax(self):
        rules = json.loads((ROOT / "syntaxes/z.tmLanguage.json").read_text())["repository"]
        for name, example in (
            ("comment", "# contract"),
            ("function", "def sum_values"),
            ("decorator", "@pure"),
            ("keyword", "requires"),
            ("type", "i64"),
            ("constant", "True"),
            ("number", "42"),
            ("builtin", "alloc_i64"),
            ("operator", "//"),
        ):
            with self.subTest(name=name):
                self.assertIsNotNone(re.fullmatch(rules[name]["match"], example))
        self.assertIsNotNone(re.fullmatch(rules["string"]["patterns"][0]["match"], r"\n"))


if __name__ == "__main__":
    unittest.main()
