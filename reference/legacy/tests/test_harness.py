from __future__ import annotations

import importlib.util
import json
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
summarize_mtg = load_module("amapsim_reference_summarize_mtg", "summarize_mtg.py")
compare_structures = load_module(
    "amapsim_reference_compare_structures",
    "compare_structures.py",
)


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


class LegacyMtgSummaryTests(unittest.TestCase):
    def legacy_mtg(self, timestamp: str) -> bytes:
        return (
            f"#{timestamp}\n\n"
            "#file /work/case/example.fpa\n"
            "#age 12\n"
            "#seed 7\n\n"
            "CODE:\tFORM-A\n\n"
            "MTG:\n\n"
            "ENTITY-CODE\t\tXX\tYY\tZZ\tDia\tSTEP\tDEATH\n"
            "/P1\n"
            "\t^/B1\t0\t0\t0\t2\t\t0\n"
            "\t^/U1\t\t\t\t\t4\t\n"
            "\t^/Z1\n"
            "\t^/E1\t0\t0\t1.5\t2\t\t\n"
            "\t^<E2\t1\t-2\t3.5\t1.5\t\t\n"
        ).encode("latin-1")

    def test_summary_captures_common_botanical_and_geometry_metrics(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "legacy.mtg"
            path.write_bytes(self.legacy_mtg("Tue Aug  4 08:03:27 2026"))
            before = path.read_bytes()
            summary = summarize_mtg.summarize_mtg(path)
            after = path.read_bytes()

        self.assertEqual(summary["legacy_run"], {"parameter_file": "example.fpa", "age": 12, "seed": 7})
        self.assertEqual(
            summary["structure"]["symbol_counts"],
            {"B": 1, "E": 2, "P": 1, "U": 1, "Z": 1},
        )
        self.assertEqual(summary["structure"]["axis_death_counts"], {"0": 1})
        self.assertEqual(summary["structure"]["growth_unit_step"]["minimum"], 4)
        self.assertEqual(
            summary["structure"]["geometry"]["ranges"]["ZZ"],
            {"minimum": 1.5, "maximum": 3.5},
        )
        self.assertEqual(before, after)

    def test_structural_hash_ignores_timestamp_and_source_filename(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            left = root / "left.mtg"
            right = root / "right.mtg"
            left.write_bytes(self.legacy_mtg("Tue Aug  4 08:03:27 2026"))
            right.write_bytes(self.legacy_mtg("Tue Aug  4 08:03:50 2026"))
            left_summary = summarize_mtg.summarize_mtg(left)
            right_summary = summarize_mtg.summarize_mtg(right)

        self.assertNotEqual(left_summary["source"]["sha256"], right_summary["source"]["sha256"])
        self.assertEqual(left_summary["structural_sha256"], right_summary["structural_sha256"])

    def test_missing_expected_hierarchy_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "invalid.mtg"
            path.write_bytes(self.legacy_mtg("Tue Aug  4 08:03:27 2026").replace(b"\t^/Z1\n", b""))
            with self.assertRaisesRegex(summarize_mtg.SummaryError, "contains no nodes"):
                summarize_mtg.summarize_mtg(path)

    def test_summary_writer_never_replaces_raw_input(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "legacy.mtg"
            path.write_bytes(self.legacy_mtg("Tue Aug  4 08:03:27 2026"))
            before = path.read_bytes()
            summary = summarize_mtg.summarize_mtg(path)
            with self.assertRaisesRegex(summarize_mtg.SummaryError, "must not replace"):
                summarize_mtg.write_summary(summary, path, True, path)
            after = path.read_bytes()

        self.assertEqual(before, after)


class StructureComparisonTests(unittest.TestCase):
    def legacy_summary(self) -> dict:
        return {
            "schema_version": 1,
            "source": {"sha256": "legacy-raw"},
            "legacy_run": {"parameter_file": "example.fpa", "age": 12, "seed": 7},
            "structural_sha256": "legacy-structure",
            "structure": {
                "symbol_counts": {"P": 1, "B": 3, "U": 5, "Z": 8, "E": 13},
                "axis_death_counts": {"0": 1, "1": 1, "2": 1},
                "geometry": {
                    "complete_internode_rows": 13,
                    "incomplete_internode_rows": 0,
                    "ranges": {
                        "XX": {"minimum": -1.0, "maximum": 2.0},
                        "YY": {"minimum": -3.0, "maximum": 4.0},
                        "ZZ": {"minimum": 0.5, "maximum": 12.0},
                        "Dia": {"minimum": 0.1, "maximum": 1.5},
                    },
                },
            },
        }

    def julia_manifest(self, *, internodes: int = 13, geometry: bool = False) -> dict:
        manifest = {
            "schema_version": 1,
            "generator": "AMAPSim.jl",
            "plants": [
                {
                    "plant_id": 10,
                    "plant_index": 1,
                    "random_seed": "7",
                    "summary": {
                        "axis_count": 3,
                        "active_axis_count": 1,
                        "ended_axis_count": 1,
                        "dead_axis_count": 1,
                        "pruned_axis_count": 0,
                        "other_axis_state_count": 0,
                        "growth_unit_count": 5,
                        "zone_count": 8,
                        "internode_count": internodes,
                    },
                }
            ],
        }
        if geometry:
            manifest["plants"][0]["geometry"] = {
                "complete_internode_rows": internodes,
                "incomplete_internode_rows": 0,
                "ranges": {
                    "XX": {"minimum": -1.02, "maximum": 2.01},
                    "YY": {"minimum": -3.0, "maximum": 4.0},
                    "ZZ": {"minimum": 0.5, "maximum": 12.0},
                    "Dia": {"minimum": 0.1, "maximum": 1.5},
                },
            }
        return manifest

    def test_equal_common_structure_passes_without_time_comparison(self):
        result = compare_structures.compare_structures(
            self.legacy_summary(),
            self.julia_manifest(),
        )

        self.assertTrue(result["all_equal"])
        self.assertEqual(result["julia"]["plant_index"], 1)
        self.assertTrue(any("development time" in item for item in result["excluded"]))

    def test_mismatch_is_reported_per_metric(self):
        result = compare_structures.compare_structures(
            self.legacy_summary(),
            self.julia_manifest(internodes=12),
        )

        self.assertFalse(result["all_equal"])
        internodes = next(
            item for item in result["metrics"] if item["metric"] == "internode_count"
        )
        self.assertEqual(internodes["difference"], -1)
        self.assertFalse(internodes["equal"])

    def test_multiple_plants_require_an_explicit_index(self):
        manifest = self.julia_manifest()
        second = dict(manifest["plants"][0])
        second["plant_index"] = 2
        manifest["plants"].append(second)

        with self.assertRaisesRegex(compare_structures.ComparisonError, "multiple plants"):
            compare_structures.compare_structures(self.legacy_summary(), manifest)
        selected = compare_structures.compare_structures(
            self.legacy_summary(),
            manifest,
            plant_index=2,
        )
        self.assertEqual(selected["julia"]["plant_index"], 2)

    def test_unknown_legacy_axis_state_is_not_silently_ignored(self):
        legacy = self.legacy_summary()
        legacy["structure"]["axis_death_counts"]["missing"] = 1
        result = compare_structures.compare_structures(legacy, self.julia_manifest())
        unclassified = next(
            item
            for item in result["metrics"]
            if item["metric"] == "unclassified_axis_state_count"
        )
        self.assertEqual(unclassified["legacy"], 1)
        self.assertFalse(result["all_equal"])

    def test_geometry_envelopes_pass_with_explicit_tolerance(self):
        result = compare_structures.compare_structures(
            self.legacy_summary(),
            self.julia_manifest(geometry=True),
            geometry_absolute_tolerance=0.021,
        )

        self.assertTrue(result["all_equal"])
        self.assertEqual(result["geometry_absolute_tolerance"], 0.021)
        x_minimum = next(
            item
            for item in result["metrics"]
            if item["metric"] == "geometry.XX.minimum"
        )
        self.assertAlmostEqual(x_minimum["absolute_difference"], 0.02)
        self.assertTrue(
            any("per-internode coordinate pairing" in item for item in result["excluded"])
        )

    def test_geometry_envelope_mismatch_is_reported(self):
        result = compare_structures.compare_structures(
            self.legacy_summary(),
            self.julia_manifest(geometry=True),
            geometry_absolute_tolerance=0.01,
        )

        self.assertFalse(result["all_equal"])
        x_minimum = next(
            item
            for item in result["metrics"]
            if item["metric"] == "geometry.XX.minimum"
        )
        self.assertFalse(x_minimum["equal"])

    def test_geometry_comparison_requires_opt_in_manifest_data(self):
        with self.assertRaisesRegex(
            compare_structures.ComparisonError,
            "include_geometry=true",
        ):
            compare_structures.compare_structures(
                self.legacy_summary(),
                self.julia_manifest(),
                geometry_absolute_tolerance=0.1,
            )

    def test_geometry_tolerance_must_be_finite_and_non_negative(self):
        for tolerance in (-0.1, float("inf"), float("nan")):
            with self.subTest(tolerance=tolerance):
                with self.assertRaisesRegex(
                    compare_structures.ComparisonError,
                    "finite and non-negative",
                ):
                    compare_structures.compare_structures(
                        self.legacy_summary(),
                        self.julia_manifest(geometry=True),
                        geometry_absolute_tolerance=tolerance,
                    )

    def test_file_loaders_and_writer_preserve_both_inputs(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            legacy_path = root / "legacy-summary.json"
            julia_path = root / "run.toml"
            output_path = root / "comparison.json"
            legacy_path.write_text(
                json.dumps(self.legacy_summary()),
                encoding="utf-8",
            )
            julia_path.write_text(
                """
schema_version = 1
generator = "AMAPSim.jl"

[[plants]]
plant_id = 10
plant_index = 1
random_seed = "7"

[plants.summary]
axis_count = 3
active_axis_count = 1
ended_axis_count = 1
dead_axis_count = 1
pruned_axis_count = 0
other_axis_state_count = 0
growth_unit_count = 5
zone_count = 8
internode_count = 13
""".lstrip(),
                encoding="utf-8",
            )
            before = (legacy_path.read_bytes(), julia_path.read_bytes())
            result = compare_structures.compare_structures(
                compare_structures.load_legacy_summary(legacy_path),
                compare_structures.load_julia_manifest(julia_path),
            )
            compare_structures.write_comparison(
                result,
                output_path,
                (legacy_path, julia_path),
            )
            after = (legacy_path.read_bytes(), julia_path.read_bytes())

            self.assertTrue(json.loads(output_path.read_text(encoding="utf-8"))["all_equal"])
            with self.assertRaisesRegex(compare_structures.ComparisonError, "already exists"):
                compare_structures.write_comparison(
                    result,
                    output_path,
                    (legacy_path, julia_path),
                )

        self.assertEqual(before, after)


if __name__ == "__main__":
    unittest.main()
