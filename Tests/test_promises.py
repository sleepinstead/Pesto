#!/usr/bin/env python3
"""scripts/promises.py pins tests by bug ID (bug-n) and by crash ID (crash-a-b), on a throwaway copy of the layout."""
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / "scripts/promises.py"

CORE = """import Testing
struct PerfTests {
    @Test(.bug(id: "crash-perf-counter-overflow")) func saturates() {
        #expect(Int64.max.addingReportingOverflow(0).overflow == false)
    }
    @Test(.bug(id: "bug-155")) func themeFollowsMacOS() {
        #expect(true)
    }
    @Test func untagged() {}
}
"""

HARNESS = """enum StoreTests {
    static func main() { zenFaviconSize() }

    // promise: crash-zen-favicon-size
    /// An SVG favicon is drawn small.
    private static func zenFaviconSize() {
        check(64)
    }
}
"""


class PromisesTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        (self.root / "scripts").mkdir()
        shutil.copy(SCRIPT, self.root / "scripts/promises.py")
        self.write("Packages/PestoCore/Tests/PestoCoreTests/PerfTests.swift", CORE)
        self.write("Tests/StoreTests.swift", HARNESS)

    def tearDown(self):
        self.temp.cleanup()

    def write(self, rel, text):
        path = self.root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)

    def run_script(self, *args):
        return subprocess.run(["python3", "-I", str(self.root / "scripts/promises.py"), *args],
                              capture_output=True, text=True)

    def lock(self):
        result = self.run_script("--update")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        return (self.root / "Tests/promises.lock").read_text()

    def test_crash_ids_and_bugs_are_locked(self):
        lock = self.lock()
        entries = [line.split()[:2] for line in lock.splitlines() if not line.startswith("# ")]
        self.assertEqual(entries, [
            ["bug-155", "Packages/PestoCore/Tests/PestoCoreTests/PerfTests.swift::themeFollowsMacOS"],
            ["crash-perf-counter-overflow", "Packages/PestoCore/Tests/PestoCoreTests/PerfTests.swift::saturates"],
            ["crash-zen-favicon-size", "Tests/StoreTests.swift::zenFaviconSize"],
        ])
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("3 tests pinned for 1 bugs and 2 crash fixes, unchanged", result.stdout)

    def test_a_bug_line_pads_its_id(self):
        lock = self.lock()
        self.assertRegex(lock, r"(?m)^bug-155  Packages/PestoCore/Tests/PestoCoreTests/PerfTests\.swift::themeFollowsMacOS  [0-9a-f]{12}$")

    def test_a_changed_crash_test_fails(self):
        self.lock()
        self.write("Tests/StoreTests.swift", HARNESS.replace("check(64)", "check(4096)"))
        result = self.run_script()
        self.assertEqual(result.returncode, 1)
        self.assertIn("crash-zen-favicon-size Tests/StoreTests.swift::zenFaviconSize changed", result.stdout)

    def test_a_deleted_or_untagged_crash_test_fails(self):
        self.lock()
        self.write("Packages/PestoCore/Tests/PestoCoreTests/PerfTests.swift",
                   CORE.replace('@Test(.bug(id: "crash-perf-counter-overflow")) func saturates', "@Test func saturates"))
        result = self.run_script()
        self.assertEqual(result.returncode, 1)
        self.assertIn("crash-perf-counter-overflow Packages/PestoCore/Tests/PestoCoreTests/PerfTests.swift::saturates is gone",
                      result.stdout)

    def test_a_new_crash_test_needs_the_lock(self):
        self.lock()
        self.write("Tests/StoreTests.swift", HARNESS.replace("crash-zen-favicon-size", "crash-zen-favicon-size crash-tooltip-over-sheet"))
        result = self.run_script()
        self.assertEqual(result.returncode, 1)
        self.assertIn("crash-tooltip-over-sheet Tests/StoreTests.swift::zenFaviconSize is new", result.stdout)

    def test_a_promise_line_it_cant_read_stops_the_check(self):
        # A misspelt tag would otherwise leave the test unpinned without a word.
        for tag in ["Crash-FedCM", "crash_fedcm", "crash-", "fedcm"]:
            with self.subTest(tag=tag):
                self.write("Tests/StoreTests.swift", HARNESS.replace("crash-zen-favicon-size", tag))
                result = self.run_script("--update")
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("names no bug ID (bug-n) or crash ID", result.stdout + result.stderr)

    def test_a_crash_promise_nothing_calls_stops_the_check(self):
        self.write("Tests/StoreTests.swift", HARNESS.replace("static func main() { zenFaviconSize() }", "static func main() {}"))
        result = self.run_script("--update")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("zenFaviconSize is a promise that nothing calls", result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
