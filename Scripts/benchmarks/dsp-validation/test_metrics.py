"""Small tests for the benchmark itself. Not counted as detector results."""
from pathlib import Path
import io
import tempfile
import unittest
from unittest.mock import patch

import numpy as np

import run
from scoring import chord_cases, compare


class MetricTests(unittest.TestCase):
    def test_known_cents_held_missing_and_wrong_target(self):
        error = run.calibration.cents(220 * 2 ** (7 / 1200), 220)
        self.assertAlmostEqual(error, 7)
        rows = [dict(gauge_error=e, held=h, target_correct=ok)
                for e, h, ok in [(0.2, "0", True), (0.1, "1", True), (None, "0", True),
                                 (0.1, "0", False), (error, "0", True)]]
        result = run.calibration.summarize(rows, "gauge")
        self.assertEqual((result["eligible"], result["fresh"], result["within"]["1"]), (5, 3, 1))
        self.assertEqual(result["wrong_target"], 1)

    def test_gate_boundaries_and_missing_metrics(self):
        def reg(old, new, direction):
            def metric(x):
                return {"m": dict(value=x, better=direction, tolerance=0.5)}
            return compare(metric(old), metric(new))["m"]["regression"]
        self.assertFalse(reg(3, 3.5, "lower"))
        self.assertTrue(reg(3, 3.51, "lower"))
        self.assertTrue(reg(2, 1, "higher"))
        self.assertTrue(reg(1, None, "higher"))
        self.assertFalse(reg(None, None, "higher"))
        with self.assertRaises(ValueError):
            compare({"a": {}}, {"b": {}})

    def test_corpus(self):
        self.assertEqual(len(run.quick_cases()), 84)
        self.assertEqual(len(run.calibration.full_cases()), 756)
        self.assertEqual(len(set(run.quick_cases())), 84)
        first = next(chord_cases())[-1]
        self.assertTrue(np.array_equal(first, next(chord_cases())[-1]))
        self.assertTrue(np.isfinite(first).all() and np.max(np.abs(first)) < 1)

    def test_refuse_reusing_run_directory(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "summary.json"
            path.write_text("123")
            with patch("sys.argv", ["run.py", "--baseline", "HEAD", "--skip-september", "--out", d]):
                with patch("sys.stderr", new=io.StringIO()) as stderr:
                    self.assertEqual(run.main(), 2)
                    self.assertIn("FileExistsError", stderr.getvalue())
            self.assertEqual(path.read_text(), "123")


if __name__ == "__main__":
    unittest.main()
