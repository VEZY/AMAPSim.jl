from __future__ import annotations

import importlib.util
import tempfile
import unittest
from pathlib import Path


DOCKER_DIR = Path(__file__).resolve().parents[1] / "docker"


def load_module(name: str, filename: str):
    spec = importlib.util.spec_from_file_location(name, DOCKER_DIR / filename)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Cannot load {filename}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


run_case = load_module("amapsim_reference_run_case", "run_case.py")
compare_runs = load_module("amapsim_reference_compare_runs", "compare_runs.py")


VALID_CASE = """
case_name = "synthetic_age10_seed2"
source_bundle = "samples/synthetic"
fpa = "synthetic.fpa"
age = 10
seed = 2
output_modes = ["linetree", "opf", "mtg"]
output_prefix = "synthetic_reference"
bundle_files = ["synthetic.fpa", "symbol.smb"]
"""


class CaseValidationTests(unittest.TestCase):
    def write_case(self, root: Path, text: str) -> Path:
        path = root / "case.toml"
        path.write_text(text, encoding="utf-8")
        return path

    def test_valid_case_is_loaded(self):
        with tempfile.TemporaryDirectory() as directory:
            case = run_case.load_case(self.write_case(Path(directory), VALID_CASE))
        self.assertEqual(case["case_name"], "synthetic_age10_seed2")
        self.assertEqual(case["output_modes"], ["linetree", "opf", "mtg"])

    def test_path_escape_is_rejected(self):
        invalid = VALID_CASE.replace('fpa = "synthetic.fpa"', 'fpa = "../synthetic.fpa"')
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(run_case.HarnessError, "normalized relative path"):
                run_case.load_case(self.write_case(Path(directory), invalid))

    def test_duplicate_output_mode_is_rejected(self):
        invalid = VALID_CASE.replace(
            'output_modes = ["linetree", "opf", "mtg"]',
            'output_modes = ["mtg", "mtg"]',
        )
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(run_case.HarnessError, "must not contain duplicates"):
                run_case.load_case(self.write_case(Path(directory), invalid))

    def test_negative_seed_is_rejected(self):
        invalid = VALID_CASE.replace("seed = 2", "seed = -1")
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(run_case.HarnessError, "seed must be non-negative"):
                run_case.load_case(self.write_case(Path(directory), invalid))


class OutputValidationTests(unittest.TestCase):
    def test_supported_outputs_are_validated(self):
        with tempfile.TemporaryDirectory() as directory:
            raw = Path(directory)
            (raw / "plant.lig").write_bytes(b"lig")
            (raw / "plant.brc").write_bytes(b"brc")
            (raw / "plant.inf").write_text(
                "File : plant\nAge : 10\nRandom_seed : 2\n",
                encoding="latin-1",
            )
            (raw / "plant.opf").write_text("<?xml version='1.0'?><opf></opf>\n", encoding="utf-8")
            (raw / "plant.mtg").write_text(
                "#timestamp\nCODE: FORM-A\nCLASSES:\n",
                encoding="latin-1",
            )
            validation = run_case.validate_outputs(raw, ["linetree", "opf", "mtg"])
        self.assertTrue(validation["all_passed"])

    def test_missing_companion_fails_linetree_validation(self):
        with tempfile.TemporaryDirectory() as directory:
            raw = Path(directory)
            (raw / "plant.lig").write_bytes(b"lig")
            validation = run_case.validate_outputs(raw, ["linetree"])
        self.assertFalse(validation["all_passed"])


class ComparisonTests(unittest.TestCase):
    def test_timestamp_only_mtg_difference_is_identified_without_rewriting(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            left = root / "left.mtg"
            right = root / "right.mtg"
            content = b"CODE: FORM-A\nCLASSES:\n"
            left.write_bytes(b"#Tue Aug  4 08:03:27 2026\n" + content)
            right.write_bytes(b"#Tue Aug  4 08:03:50 2026\n" + content)
            before = (left.read_bytes(), right.read_bytes())
            diagnostic = compare_runs.difference_diagnostic(left, right)
            after = (left.read_bytes(), right.read_bytes())

        self.assertEqual(diagnostic["differing_line_numbers"], [1])
        self.assertTrue(diagnostic["content_after_timestamp"]["identical"])
        self.assertEqual(before, after)

    def test_manifest_output_map_uses_relative_paths(self):
        manifest = {
            "raw_outputs": [
                {"path": "raw/a.mtg", "sha256": "abc", "size_bytes": 3},
                {"path": "raw/a.opf", "sha256": "def", "size_bytes": 4},
            ]
        }
        self.assertEqual(sorted(compare_runs.output_map(manifest)), ["raw/a.mtg", "raw/a.opf"])


if __name__ == "__main__":
    unittest.main()
