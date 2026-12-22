import json
import os
import subprocess
import sys
import tempfile
import unittest

SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "perf_compare.py")

METRICS = [{
    "testIdentifier": "PerfMetricsTests/testDayAdvance()",
    "testRuns": [{"metrics": [
        {"displayName": "Duration (DayCompute)", "unitOfMeasurement": "s", "measurements": [0.1, 0.3]},
    ]}],
}]


class PerfCompareTests(unittest.TestCase):
    def run_compare(self, log, metrics=None):
        with tempfile.TemporaryDirectory() as d:
            paths = {name: os.path.join(d, name) for name in ("perf.log", "baseline.json", "metrics.json")}
            with open(paths["perf.log"], "w") as f:
                f.write(log)
            with open(paths["baseline.json"], "w") as f:
                f.write("{}")
            args = [sys.executable, SCRIPT, paths["perf.log"], paths["baseline.json"]]
            if metrics is not None:
                with open(paths["metrics.json"], "w") as f:
                    json.dump(metrics, f)
                args += ["--metrics", paths["metrics.json"]]
            return subprocess.run(args, capture_output=True, text=True)

    def test_reads_metrics_from_the_result_bundle(self):
        out = self.run_compare("", METRICS)
        self.assertIn("testDayAdvance|Duration (DayCompute)", out.stdout)
        self.assertIn("200.00", out.stdout)
        self.assertEqual(out.returncode, 0)

    def test_log_lines_still_count(self):
        log = "-[LedgerUITests.PerfMetricsTests testOpenApp] measured [Duration (ScreenOpen), s] average: 0.100,\n"
        out = self.run_compare(log)
        self.assertIn("testOpenApp|Duration (ScreenOpen)", out.stdout)
        self.assertEqual(out.returncode, 0)

    def test_no_numbers_is_a_failure(self):
        out = self.run_compare("** TEST SUCCEEDED **\n", [])
        self.assertIn("no metrics found", out.stdout)
        self.assertEqual(out.returncode, 1)


if __name__ == "__main__":
    unittest.main()
