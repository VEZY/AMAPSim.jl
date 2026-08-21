from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path


DOCKER_DIR = Path(__file__).resolve().parents[1] / "docker"
sys.path.insert(0, str(DOCKER_DIR))

import compare_ensembles  # noqa: E402


PARAMETER_SHA256 = "a" * 64


def criterion(*, maximum_mean_difference: float = 2.0) -> dict:
    return {
        "schema_version": 1,
        "case_name": "synthetic_age20",
        "legacy_parameter_file": "example.fpa",
        "legacy_age": 20,
        "julia_parameter_sha256": PARAMETER_SHA256,
        "julia_development_time": 20.0,
        "calibration_seeds": [1, 2],
        "holdout_seeds": [3, 4],
        "confidence_level": 0.95,
        "quantiles": [0.1, 0.5, 0.9],
        "metrics": [
            {
                "name": "axis_count",
                "max_absolute_mean_difference": maximum_mean_difference,
                "max_symmetric_relative_mean_difference": 0.05,
                "max_ecdf_distance": 1.0,
                "max_quantile_symmetric_relative_difference": 0.05,
            }
        ],
    }


def legacy_summary(seed: int, axis_count: int) -> dict:
    return {
        "schema_version": 1,
        "source": {"sha256": f"legacy-{seed}"},
        "legacy_run": {
            "parameter_file": "example.fpa",
            "age": 20,
            "seed": seed,
        },
        "structural_sha256": f"legacy-structure-{seed}",
        "structure": {
            "symbol_counts": {
                "P": 1,
                "B": axis_count,
                "U": 5,
                "Z": 8,
                "E": 13,
            },
            "axis_death_counts": {"0": axis_count},
        },
    }


def julia_manifest(seed: int, axis_count: int) -> dict:
    return {
        "schema_version": 1,
        "generator": "AMAPSim.jl",
        "plants": [
            {
                "plant_id": 10,
                "plant_index": 1,
                "random_seed": str(seed),
                "development_time": 20.0,
                "parameters": {"sha256": PARAMETER_SHA256},
                "summary": {
                    "axis_count": axis_count,
                    "active_axis_count": axis_count,
                    "ended_axis_count": 0,
                    "dead_axis_count": 0,
                    "pruned_axis_count": 0,
                    "other_axis_state_count": 0,
                    "growth_unit_count": 5,
                    "zone_count": 8,
                    "internode_count": 13,
                },
            }
        ],
    }


def sample_maps(
    legacy_axis_counts: list[int],
    julia_axis_counts: list[int],
) -> tuple[dict[int, dict], dict[int, dict]]:
    seeds = (1, 2, 3, 4)
    legacy = {
        seed: legacy_summary(seed, axes)
        for seed, axes in zip(seeds, legacy_axis_counts, strict=True)
    }
    julia = {
        seed: julia_manifest(seed, axes)
        for seed, axes in zip(seeds, julia_axis_counts, strict=True)
    }
    return legacy, julia


def add_branch_order_summaries(
    legacy: dict[int, dict],
    julia: dict[int, dict],
) -> None:
    for seed in legacy:
        legacy_axes = legacy[seed]["structure"]["symbol_counts"]["B"]
        legacy[seed]["schema_version"] = 2
        legacy[seed]["structure"]["branching_orders"] = [
            {
                "branching_order": 0,
                "symbol_counts": {"B": 1, "U": 2, "Z": 3, "E": 4},
                "axis_death_counts": {"0": 1},
            },
            {
                "branching_order": 1,
                "symbol_counts": {
                    "B": legacy_axes - 1,
                    "U": 3,
                    "Z": 5,
                    "E": 9,
                },
                "axis_death_counts": {"0": legacy_axes - 1},
            },
        ]
        plant = julia[seed]["plants"][0]
        julia_axes = plant["summary"]["axis_count"]
        plant["legacy_mtg_branch_orders"] = [
            {
                "branching_order": 0,
                "axis_count": 1,
                "active_axis_count": 1,
                "ended_axis_count": 0,
                "dead_axis_count": 0,
                "pruned_axis_count": 0,
                "other_axis_state_count": 0,
                "growth_unit_count": 2,
                "zone_count": 3,
                "element_count": 4,
            },
            {
                "branching_order": 1,
                "axis_count": julia_axes - 1,
                "active_axis_count": julia_axes - 1,
                "ended_axis_count": 0,
                "dead_axis_count": 0,
                "pruned_axis_count": 0,
                "other_axis_state_count": 0,
                "growth_unit_count": 3,
                "zone_count": 5,
                "element_count": 9,
            },
        ]


def add_complete_axis_strata(
    legacy: dict[int, dict],
    julia: dict[int, dict],
) -> None:
    for seed in legacy:
        legacy_axes = legacy[seed]["structure"]["symbol_counts"]["B"]
        legacy[seed]["structure"]["physiological_ages"] = [
            {"physiological_age": 1, "axis_count": 1},
            {"physiological_age": 61, "axis_count": legacy_axes - 1},
        ]
        legacy[seed]["structure"]["physiological_age_capture"] = {
            "status": "complete",
            "observed_axis_count": legacy_axes,
            "unobserved_axis_count": 0,
        }
        legacy[seed]["structure"]["branch_types"] = [
            {"branch_type": "delayed_type_1", "axis_count": legacy_axes - 1},
            {"branch_type": "primary", "axis_count": 1},
        ]
        legacy[seed]["structure"]["branch_type_capture"] = {
            "status": "complete",
        }

        plant = julia[seed]["plants"][0]
        julia_axes = plant["summary"]["axis_count"]
        plant["legacy_mtg_physiological_ages"] = [
            {"physiological_age": 1, "axis_count": 1},
            {"physiological_age": 61, "axis_count": julia_axes - 1},
        ]
        plant["legacy_mtg_branch_types"] = [
            {"branch_type": "delayed_type_1", "axis_count": julia_axes - 1},
            {"branch_type": "primary", "axis_count": 1},
        ]


def add_bearer_rank_summaries(
    legacy: dict[int, dict],
    julia: dict[int, dict],
) -> None:
    for seed in legacy:
        legacy_axes = legacy[seed]["structure"]["symbol_counts"]["B"]
        legacy[seed]["structure"]["bearer_ranks"] = [
            {"bearer_axis_internode_index": 2, "axis_count": legacy_axes - 1},
        ]
        plant = julia[seed]["plants"][0]
        julia_axes = plant["summary"]["axis_count"]
        plant["legacy_mtg_bearer_ranks"] = [
            {"bearer_axis_internode_index": 2, "axis_count": julia_axes - 1},
        ]



class EnsembleComparisonTests(unittest.TestCase):
    def test_future_criterion_and_index_schemas_are_rejected(self):
        future_criterion = criterion()
        future_criterion["schema_version"] = 2
        with self.assertRaisesRegex(compare_ensembles.EnsembleError, "unsupported"):
            compare_ensembles.validate_criterion(future_criterion)

        with tempfile.TemporaryDirectory() as directory:
            future_index = Path(directory) / "future-index.toml"
            future_index.write_text("schema_version = 2\n", encoding="utf-8")
            with self.assertRaisesRegex(compare_ensembles.EnsembleError, "unsupported"):
                compare_ensembles.load_index(
                    future_index,
                    "legacy",
                    "synthetic_age20",
                )

    def test_calibration_and_holdout_statistics_pass_independently(self):
        legacy, julia = sample_maps(
            [100, 110, 105, 95],
            [101, 109, 106, 96],
        )
        result = compare_ensembles.compare_ensembles(criterion(), legacy, julia)

        self.assertTrue(result["accepted"])
        self.assertTrue(result["partitions"]["calibration"]["accepted"])
        self.assertTrue(result["partitions"]["holdout"]["accepted"])
        calibration = result["partitions"]["calibration"]["metrics"][0]
        self.assertEqual(calibration["legacy"]["count"], 2)
        self.assertEqual(
            calibration["legacy"]["mean_confidence_interval"]["method"],
            "normal approximation",
        )
        self.assertEqual(
            sorted(calibration["legacy"]["quantiles"]),
            ["0.1", "0.5", "0.9"],
        )
        self.assertIn("ecdf_distance", calibration["comparison"])

    def test_holdout_failure_cannot_be_hidden_by_calibration(self):
        legacy, julia = sample_maps(
            [100, 110, 100, 100],
            [100, 110, 110, 110],
        )
        result = compare_ensembles.compare_ensembles(
            criterion(maximum_mean_difference=1.0),
            legacy,
            julia,
        )

        self.assertTrue(result["partitions"]["calibration"]["accepted"])
        self.assertFalse(result["partitions"]["holdout"]["accepted"])
        self.assertFalse(result["accepted"])

    def test_branching_order_metrics_can_define_an_ensemble_criterion(self):
        legacy, julia = sample_maps(
            [100, 110, 105, 95],
            [101, 109, 106, 96],
        )
        add_branch_order_summaries(legacy, julia)
        branch_criterion = criterion()
        branch_criterion["metrics"] = [
            {
                "name": "branching_order.1.axis_count",
                "max_absolute_mean_difference": 2.0,
                "max_symmetric_relative_mean_difference": 0.05,
                "max_ecdf_distance": 1.0,
            }
        ]

        result = compare_ensembles.compare_ensembles(
            branch_criterion,
            legacy,
            julia,
        )
        self.assertTrue(result["accepted"])
        self.assertEqual(
            result["partitions"]["calibration"]["metrics"][0]["metric"],
            "branching_order.1.axis_count",
        )

    def test_axis_strata_can_define_ensemble_criteria_when_captured(self):
        legacy, julia = sample_maps(
            [100, 110, 105, 95],
            [101, 109, 106, 96],
        )
        add_complete_axis_strata(legacy, julia)
        strata_criterion = criterion()
        strata_criterion["metrics"] = [
            {
                "name": "physiological_age.61.axis_count",
                "max_absolute_mean_difference": 2.0,
                "max_ecdf_distance": 1.0,
            },
            {
                "name": "branch_type.delayed_type_1.axis_count",
                "max_absolute_mean_difference": 2.0,
                "max_ecdf_distance": 1.0,
            },
        ]

        result = compare_ensembles.compare_ensembles(
            strata_criterion,
            legacy,
            julia,
        )

        self.assertTrue(result["accepted"])
        self.assertEqual(
            [
                item["metric"]
                for item in result["partitions"]["holdout"]["metrics"]
            ],
            [
                "physiological_age.61.axis_count",
                "branch_type.delayed_type_1.axis_count",
            ],
        )

    def test_bearer_rank_can_define_an_ensemble_criterion(self):
        legacy, julia = sample_maps(
            [100, 110, 105, 95],
            [101, 109, 106, 96],
        )
        add_bearer_rank_summaries(legacy, julia)
        rank_criterion = criterion()
        rank_criterion["metrics"] = [
            {
                "name": "bearer_rank.2.axis_count",
                "max_absolute_mean_difference": 2.0,
                "max_ecdf_distance": 1.0,
            },
        ]

        result = compare_ensembles.compare_ensembles(
            rank_criterion,
            legacy,
            julia,
        )

        self.assertTrue(result["accepted"])
        self.assertEqual(
            result["partitions"]["holdout"]["metrics"][0]["metric"],
            "bearer_rank.2.axis_count",
        )

    def test_absent_age_is_not_zero_filled_from_partial_legacy_capture(self):
        legacy, julia = sample_maps(
            [100, 110, 105, 95],
            [100, 110, 105, 95],
        )
        add_complete_axis_strata(legacy, julia)
        for seed, summary in legacy.items():
            axes = summary["structure"]["symbol_counts"]["B"]
            summary["structure"]["physiological_ages"] = [
                {"physiological_age": 1, "axis_count": 1},
            ]
            summary["structure"]["physiological_age_capture"] = {
                "status": "partial",
                "observed_axis_count": 1,
                "unobserved_axis_count": axes - 1,
            }
        age_criterion = criterion()
        age_criterion["metrics"] = [
            {
                "name": "physiological_age.61.axis_count",
                "max_absolute_mean_difference": 0.0,
            }
        ]

        with self.assertRaisesRegex(
            compare_ensembles.EnsembleError,
            "unavailable",
        ):
            compare_ensembles.compare_ensembles(
                age_criterion,
                legacy,
                julia,
            )

    def test_seed_partitions_must_be_disjoint(self):
        invalid = criterion()
        invalid["holdout_seeds"] = [2, 3]
        with self.assertRaisesRegex(compare_ensembles.EnsembleError, "must be disjoint"):
            compare_ensembles.validate_criterion(invalid)

    def test_sample_seed_set_must_match_the_predeclared_criterion(self):
        legacy, julia = sample_maps(
            [100, 110, 105, 95],
            [101, 109, 106, 96],
        )
        del julia[4]
        with self.assertRaisesRegex(compare_ensembles.EnsembleError, r"missing=\[4\]"):
            compare_ensembles.compare_ensembles(criterion(), legacy, julia)

    def test_unknown_threshold_names_are_rejected(self):
        invalid = criterion()
        invalid["metrics"][0]["max_ecdf_distnace"] = 0.5
        with self.assertRaisesRegex(compare_ensembles.EnsembleError, "unknown fields"):
            compare_ensembles.validate_criterion(invalid)

        noncanonical_age = criterion()
        noncanonical_age["metrics"][0]["name"] = (
            "physiological_age.61.0.axis_count"
        )
        with self.assertRaisesRegex(
            compare_ensembles.EnsembleError,
            "canonical numeric age",
        ):
            compare_ensembles.validate_criterion(noncanonical_age)

    def test_parameter_and_horizon_provenance_are_enforced(self):
        legacy, julia = sample_maps(
            [100, 110, 105, 95],
            [101, 109, 106, 96],
        )
        julia[3]["plants"][0]["parameters"]["sha256"] = "b" * 64
        with self.assertRaisesRegex(compare_ensembles.EnsembleError, "SHA-256"):
            compare_ensembles.compare_ensembles(criterion(), legacy, julia)

        julia[3]["plants"][0]["parameters"]["sha256"] = PARAMETER_SHA256
        legacy[2]["legacy_run"]["age"] = 19
        with self.assertRaisesRegex(compare_ensembles.EnsembleError, "age"):
            compare_ensembles.compare_ensembles(criterion(), legacy, julia)

    def test_file_indexes_record_hashes_and_inputs_remain_immutable(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            legacy_directory = root / "legacy"
            julia_directory = root / "julia"
            legacy_directory.mkdir()
            julia_directory.mkdir()
            legacy_files = []
            julia_files = []
            for seed, legacy_axes, julia_axes in zip(
                (1, 2, 3, 4),
                (100, 110, 105, 95),
                (101, 109, 106, 96),
                strict=True,
            ):
                legacy_path = legacy_directory / f"seed-{seed}.json"
                legacy_path.write_text(
                    json.dumps(legacy_summary(seed, legacy_axes)),
                    encoding="utf-8",
                )
                legacy_files.append(f"legacy/{legacy_path.name}")

                julia_path = julia_directory / f"seed-{seed}.toml"
                julia_path.write_text(
                    f'''schema_version = 1
generator = "AMAPSim.jl"

[[plants]]
plant_id = 10
plant_index = 1
random_seed = "{seed}"
development_time = 20.0

[plants.parameters]
sha256 = "{PARAMETER_SHA256}"

[plants.summary]
axis_count = {julia_axes}
active_axis_count = {julia_axes}
ended_axis_count = 0
dead_axis_count = 0
pruned_axis_count = 0
other_axis_state_count = 0
growth_unit_count = 5
zone_count = 8
internode_count = 13
''',
                    encoding="utf-8",
                )
                julia_files.append(f"julia/{julia_path.name}")

            criterion_path = root / "criterion.toml"
            criterion_path.write_text(
                f'''schema_version = 1
case_name = "synthetic_age20"
legacy_parameter_file = "example.fpa"
legacy_age = 20
julia_parameter_sha256 = "{PARAMETER_SHA256}"
julia_development_time = 20.0
calibration_seeds = [1, 2]
holdout_seeds = [3, 4]
confidence_level = 0.95
quantiles = [0.1, 0.5, 0.9]

[[metrics]]
name = "axis_count"
max_absolute_mean_difference = 2.0
max_symmetric_relative_mean_difference = 0.05
max_ecdf_distance = 1.0
max_quantile_symmetric_relative_difference = 0.05
''',
                encoding="utf-8",
            )
            legacy_index_path = root / "legacy-index.toml"
            legacy_index_path.write_text(
                "schema_version = 1\n"
                'case_name = "synthetic_age20"\n'
                'kind = "legacy"\n'
                f"files = {json.dumps(legacy_files)}\n",
                encoding="utf-8",
            )
            julia_index_path = root / "julia-index.toml"
            julia_index_path.write_text(
                "schema_version = 1\n"
                'case_name = "synthetic_age20"\n'
                'kind = "julia"\n'
                "plant_index = 1\n"
                f"files = {json.dumps(julia_files)}\n",
                encoding="utf-8",
            )
            input_paths = (
                criterion_path,
                legacy_index_path,
                julia_index_path,
                *(root / path for path in legacy_files),
                *(root / path for path in julia_files),
            )
            before = {path: path.read_bytes() for path in input_paths}

            result, resolved_inputs = compare_ensembles.compare_ensemble_files(
                criterion_path,
                legacy_index_path,
                julia_index_path,
            )
            output_path = root / "comparison.json"
            compare_ensembles.write_comparison(result, output_path, resolved_inputs)

            self.assertTrue(result["accepted"])
            self.assertEqual(len(result["inputs"]["legacy_index"]["samples"]), 4)
            self.assertEqual(len(result["inputs"]["julia_index"]["samples"]), 4)
            self.assertTrue(
                all(
                    item["sha256"]
                    for item in result["inputs"]["legacy_index"]["samples"]
                )
            )
            self.assertTrue(output_path.is_file())
            self.assertEqual(before, {path: path.read_bytes() for path in input_paths})
            with self.assertRaisesRegex(compare_ensembles.EnsembleError, "already exists"):
                compare_ensembles.write_comparison(result, output_path, resolved_inputs)


if __name__ == "__main__":
    unittest.main()
