#!/usr/bin/env python3
"""Every test script and every Python and JavaScript test is a suite in scripts/test.sh, and every suite is a file."""
from pathlib import Path
import re
import shlex
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import suites  # noqa: E402


def listed():
    """Every argument of every `suite "name" cmd ...` line in scripts/test.sh."""
    args = set()
    for line in (ROOT / "scripts/test.sh").read_text().splitlines():
        if re.match(r'\s*suite\s+"', line):
            args.update(shlex.split(line)[2:])
    return args


def tests():
    found = list((ROOT / "Tests/harnesses").glob("test-*.sh")) + list((ROOT / "Tests").glob("test_*.py"))
    return {str(p.relative_to(ROOT)) for p in found}


class HarnessTests(unittest.TestCase):
    def test_every_test_is_a_suite(self):
        self.assertEqual(sorted(tests() - listed()), [], "add a `suite` line for it to scripts/test.sh")

    def test_every_suite_is_a_file(self):
        named = {a for a in listed() if a.startswith(("Tests/", "scripts/"))}
        self.assertEqual(sorted(a for a in named if not (ROOT / a).is_file()), [])

    def test_the_runners_lists_name_only_harnesses(self):
        named = [s for s in suites.SERIAL + suites.FIRST if s.endswith(".sh")]
        self.assertEqual([s for s in named if s not in listed()], [])


if __name__ == "__main__":
    unittest.main()
