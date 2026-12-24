import pathlib
import subprocess
import tempfile
import unittest

SCRIPT = pathlib.Path(__file__).resolve().parent / "keep-guard.py"
RULES = "native/Engine/Sources/rules.json"
LIST = "native/plans/REMOVALS.md"


class KeepGuard(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self.folder.name)
        self.git("init", "-q")
        self.write(RULES, '{"prices": {"steel": 1, "glass": 2}, "trades": [{"id": "cafe"}, {"id": "bar"}]}')
        self.write("native/Engine/Sources/Suppliers.swift", "struct Suppliers {}\n")
        self.write("native/Engine/Tests/A.swift", "func testOne() {}\nfunc testTwo() {}\n")
        self.write("native/plans/GAME_MAP.md", "| Feature | Home | Rule |\n|---|---|---|\n| Suppliers | Market | x |\n")
        self.commit()

    def tearDown(self):
        self.folder.cleanup()

    def git(self, *args):
        subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t", "-c", "core.hooksPath=/dev/null", *args],
                       cwd=self.root, check=True, capture_output=True)

    def write(self, path, body):
        file = self.root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(body)

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-qm", "x")

    def guard(self):
        self.git("add", "-A")
        run = subprocess.run(["python3", str(SCRIPT), "--staged"], cwd=self.root, capture_output=True, text=True)
        return run.returncode, run.stdout

    def test_adding_and_changing_is_free(self):
        self.write(RULES, '{"prices": {"steel": 9, "glass": 2, "wood": 3}, "trades": [{"id": "bar"}, {"id": "cafe"}]}')
        self.assertEqual(self.guard()[0], 0)

    def test_a_lost_rule_stops(self):
        self.write(RULES, '{"trades": [{"id": "cafe"}, {"id": "bar"}]}')
        code, said = self.guard()
        self.assertEqual(code, 1)
        self.assertIn("/prices", said)

    def test_a_lost_trade_stops(self):
        self.write(RULES, '{"prices": {"steel": 1, "glass": 2}, "trades": [{"id": "cafe"}]}')
        self.assertIn("#bar", self.guard()[1])

    def test_an_unreadable_rule_file_stops(self):
        self.write(RULES, "{")
        self.assertEqual(self.guard()[0], 1)

    def test_a_lost_file_stops_until_it_is_listed(self):
        (self.root / "native/Engine/Sources/Suppliers.swift").unlink()
        self.assertEqual(self.guard()[0], 1)
        self.write(LIST, "- `native/Engine/Sources/Suppliers.swift`: owner, today.\n")
        self.assertEqual(self.guard()[0], 0)

    def test_a_reason_is_required(self):
        (self.root / "native/Engine/Sources/Suppliers.swift").unlink()
        self.write(LIST, "- `native/Engine/Sources/Suppliers.swift`:\n")
        self.assertEqual(self.guard()[0], 1)

    def test_a_lost_test_and_feature_stop(self):
        self.write("native/Engine/Tests/A.swift", "func testOne() {}\n")
        self.write("native/plans/GAME_MAP.md", "| Feature | Home | Rule |\n|---|---|---|\n")
        said = self.guard()[1]
        self.assertIn("test testTwo", said)
        self.assertIn("feature Suppliers", said)

    def test_a_moved_file_is_not_lost(self):
        self.write("native/Engine/Sources/Market/Suppliers.swift", "struct Suppliers {}\n")
        (self.root / "native/Engine/Sources/Suppliers.swift").unlink()
        self.assertEqual(self.guard()[0], 0)

    def branches(self):
        self.git("branch", "-M", "one")
        self.git("checkout", "-qb", "two")

    def merge_check(self):
        run = subprocess.run(["python3", str(SCRIPT), "--staged"], cwd=self.root, capture_output=True, text=True)
        return run.returncode, run.stdout

    def test_a_merge_accepts_what_the_other_side_removed(self):
        self.branches()
        (self.root / "native/Engine/Sources/Suppliers.swift").unlink()
        self.commit()
        self.git("checkout", "-q", "one")
        self.write("native/Engine/Sources/New.swift", "struct New {}\n")
        self.commit()
        self.git("merge", "--no-commit", "--no-ff", "two")
        self.assertEqual(self.merge_check()[0], 0)

    def test_a_merge_that_drops_our_own_work_stops(self):
        self.branches()
        self.write("native/Engine/Sources/Other.swift", "struct Other {}\n")
        self.commit()
        self.git("checkout", "-q", "one")
        self.write("native/Engine/Sources/New.swift", "struct New {}\n")
        self.commit()
        self.git("merge", "--no-commit", "--no-ff", "two")
        self.git("rm", "-qf", "native/Engine/Sources/New.swift")
        code, said = self.merge_check()
        self.assertEqual(code, 1)
        self.assertIn("New.swift", said)


unittest.main()
