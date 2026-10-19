from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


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


def add_export_projection(legacy: dict, julia: dict, seed: int, *, exported: bool) -> None:
    plant = julia[seed]["plants"][0]
    summary = plant["summary"]
    summary.update(
        legacy_mtg_axis_count=summary["axis_count"],
        legacy_mtg_developed_growth_unit_count=5,
        legacy_mtg_developed_zone_count=8,
        legacy_mtg_element_count=13,
        legacy_mtg_export_growth_unit_count=5 if exported else 0,
        legacy_mtg_export_growth_cycle_count=0,
        legacy_mtg_export_zone_count=8 if exported else 0,
    )
    plant["legacy_mtg_observation_contract"] = {
        "export_level_projection": "global_max_children_before_visibility_filter",
        "export_projection_scope": "unsimplified_topology",
    }
    plant["legacy_mtg_export_levels"] = {
        name: {"symbol": symbol, "maximum_children": 2 if enabled else 1, "exported": enabled}
        for name, symbol, enabled in (
            ("growth_unit", "U", exported), ("growth_cycle", "C", False), ("zone", "Z", exported),
        )
    }
    plant["legacy_mtg_export_branch_orders"] = [
        {**row, "growth_unit_count": row["growth_unit_count"] if exported else 0,
         "zone_count": row["zone_count"] if exported else 0, "growth_cycle_count": 0}
        for row in plant["legacy_mtg_branch_orders"]
    ]
    if not exported:
        legacy[seed]["structure"]["symbol_counts"].update(U=0, Z=0)
        for row in legacy[seed]["structure"]["branching_orders"]:
            row["symbol_counts"].update(U=0, Z=0)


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



def write_file_inputs(root: Path, seeds=(1, 2, 3, 4)):
    """Write only the selected sample files, with a complete predeclared criterion."""
    legacy_directory = root / "legacy"
    julia_directory = root / "julia"
    legacy_directory.mkdir()
    julia_directory.mkdir()
    legacy_files = []
    julia_files = []
    legacy_counts = {1: 100, 2: 110, 3: 105, 4: 95}
    julia_counts = {1: 101, 2: 109, 3: 106, 4: 96}
    for seed in seeds:
        legacy_axes = legacy_counts[seed]
        julia_axes = julia_counts[seed]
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
    return (criterion_path, legacy_index_path, julia_index_path), input_paths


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
        self.assertEqual(result["partition"], "all")
        self.assertTrue(result["global_acceptance_evaluated"])
        self.assertEqual(
            result,
            compare_ensembles.compare_ensembles(criterion(), legacy, julia, partition="all"),
        )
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

    def test_partial_comparisons_never_declare_global_acceptance(self):
        legacy, julia = sample_maps(
            [100, 110, 105, 95],
            [101, 109, 106, 96],
        )
        for partition, seeds in (("calibration", (1, 2)), ("holdout", (3, 4))):
            with self.subTest(partition=partition):
                result = compare_ensembles.compare_ensembles(
                    criterion(),
                    {seed: legacy[seed] for seed in seeds},
                    {seed: julia[seed] for seed in seeds},
                    partition=partition,
                )
                self.assertEqual(result["partition"], partition)
                self.assertEqual(set(result["partitions"]), {partition})
                self.assertTrue(result["partitions"][partition]["accepted"])
                self.assertFalse(result["global_acceptance_evaluated"])
                self.assertIsNone(result["accepted"])

    def test_partial_failure_and_missing_or_extra_seeds_remain_explicit(self):
        legacy = {seed: legacy_summary(seed, 100) for seed in (1, 2)}
        julia = {seed: julia_manifest(seed, 110) for seed in (1, 2)}
        result = compare_ensembles.compare_ensembles(
            criterion(), legacy, julia, partition="calibration"
        )
        self.assertFalse(result["partitions"]["calibration"]["accepted"])
        self.assertIsNone(result["accepted"])

        del julia[2]
        with self.assertRaisesRegex(compare_ensembles.EnsembleError, r"missing=\[2\]"):
            compare_ensembles.compare_ensembles(
                criterion(), legacy, julia, partition="calibration"
            )
        julia[2] = julia_manifest(2, 100)
        julia[3] = julia_manifest(3, 100)
        with self.assertRaisesRegex(compare_ensembles.EnsembleError, r"unexpected=\[3\]"):
            compare_ensembles.compare_ensembles(
                criterion(), legacy, julia, partition="calibration"
            )
        with self.assertRaisesRegex(compare_ensembles.EnsembleError, "partition must be"):
            compare_ensembles.compare_ensembles(
                criterion(), legacy, julia, partition="calibraton"
            )

    def test_calibration_file_comparison_does_not_read_holdout(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            paths, input_paths = write_file_inputs(root, seeds=(1, 2))
            # Holdout is unopened: one invalid file and three absent files.
            holdout = root / "legacy" / "seed-3.json"
            holdout.write_text("not valid JSON", encoding="utf-8")
            original_open = Path.open
            opened = set()

            def selected_only(path, *args, **kwargs):
                opened.add(path.resolve())
                if path.name in ("seed-3.json", "seed-4.json", "seed-3.toml", "seed-4.toml"):
                    raise AssertionError(f"holdout file accessed: {path}")
                return original_open(path, *args, **kwargs)

            with patch.object(Path, "open", selected_only):
                result, resolved_inputs = compare_ensembles.compare_ensemble_files(
                    *paths, partition="calibration"
                )

            self.assertTrue(result["partitions"]["calibration"]["accepted"])
            self.assertIsNone(result["accepted"])
            self.assertFalse(result["global_acceptance_evaluated"])
            self.assertEqual(
                {path.resolve() for path in resolved_inputs},
                {path.resolve() for path in input_paths},
            )
            self.assertNotIn(holdout.resolve(), opened)
            for kind in ("legacy", "julia"):
                self.assertEqual(
                    [item["seed"] for item in result["inputs"][f"{kind}_index"]["samples"]],
                    [1, 2],
                )
            # The default remains a complete comparison, with explicit missing seeds.
            with self.assertRaisesRegex(compare_ensembles.EnsembleError, r"missing=\[3, 4\]"):
                compare_ensembles.compare_ensemble_files(*paths)
            (root / "julia" / "seed-2.toml").unlink()
            with self.assertRaises(FileNotFoundError):
                compare_ensembles.compare_ensemble_files(*paths, partition="calibration")

    def test_partial_index_rejects_mixed_sample_list_before_reading_samples(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            paths, input_paths = write_file_inputs(root)
            # Even missing sample paths must not be resolved or opened when the
            # index is visibly a full-cohort index rather than a partial index.
            for path in input_paths[3:]:
                path.unlink()
            with patch.object(
                compare_ensembles, "sha256_file", side_effect=AssertionError("sample hash read")
            ):
                with self.assertRaisesRegex(
                    compare_ensembles.EnsembleError, "exactly 2 files.*got 4"
                ):
                    compare_ensembles.compare_ensemble_files(*paths, partition="calibration")

    def test_partial_cli_exit_status_reports_selected_thresholds(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            paths, _ = write_file_inputs(root, seeds=(1, 2))
            output = root / "calibration.json"
            arguments = ["compare_ensembles", *(str(path) for path in paths), str(output),
                         "--partition", "calibration"]
            with patch.object(sys, "argv", arguments):
                self.assertEqual(compare_ensembles.main(), 0)
            report = json.loads(output.read_text(encoding="utf-8"))
            self.assertIsNone(report["accepted"])
            self.assertTrue(report["partitions"]["calibration"]["accepted"])

            legacy_path = root / "legacy" / "seed-1.json"
            legacy_path.write_text(json.dumps(legacy_summary(1, 200)), encoding="utf-8")
            arguments[4] = str(root / "calibration-failed.json")
            with patch.object(sys, "argv", arguments):
                self.assertEqual(compare_ensembles.main(), 1)
            failed = json.loads(Path(arguments[4]).read_text(encoding="utf-8"))
            self.assertFalse(failed["partitions"]["calibration"]["accepted"])
            self.assertIsNone(failed["accepted"])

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

    def test_raw_only_criteria_reject_all_semantic_states_before_sample_access(self):
        for name in compare_ensembles.AXIS_STATE_METRICS:
            for metric_name in (name, f"branching_order.0.{name}", f"branching_order.999.{name}"):
                with self.subTest(metric=metric_name):
                    invalid = criterion()
                    invalid["axis_state_contract"] = "raw_only"
                    invalid["metrics"] = [{"name": metric_name, "max_absolute_mean_difference": 0}]
                    with self.assertRaisesRegex(compare_ensembles.EnsembleError, "unavailable.*raw_only"):
                        compare_ensembles.compare_ensembles(invalid, {}, {})
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            paths, _ = write_file_inputs(root, seeds=(1, 2))
            text = paths[0].read_text(encoding="utf-8").replace(
                'name = "axis_count"', 'name = "branching_order.999.dead_axis_count"',
            )
            paths[0].write_text('axis_state_contract = "raw_only"\n' + text, encoding="utf-8")
            with patch.object(compare_ensembles, "load_index", side_effect=AssertionError("index accessed")):
                with self.assertRaisesRegex(compare_ensembles.EnsembleError, "unavailable.*raw_only"):
                    compare_ensembles.compare_ensemble_files(*paths, partition="calibration")

    def test_raw_only_ensemble_retains_reference_codes_and_structural_strata(self):
        legacy, julia = sample_maps([100, 110, 105, 95], [100, 110, 105, 95])
        add_branch_order_summaries(legacy, julia)
        add_bearer_rank_summaries(legacy, julia)
        for seed in legacy:
            axes = legacy[seed]["structure"]["symbol_counts"]["B"]
            legacy[seed]["structure"]["axis_death_counts"] = {"1": axes}
            for row in legacy[seed]["structure"]["branching_orders"]:
                row["axis_death_counts"] = {"1": row["symbol_counts"]["B"]}
            plant = julia[seed]["plants"][0]
            for row in (plant["summary"], *plant["legacy_mtg_branch_orders"]):
                for name in (*compare_ensembles.AXIS_STATE_METRICS,
                             "pruned_axis_count", "other_axis_state_count"):
                    row.pop(name, None)
        raw_criterion = criterion()
        raw_criterion["axis_state_contract"] = "raw_only"
        raw_criterion["metrics"] = [
            {"name": name, "max_absolute_mean_difference": 0}
            for name in ("axis_count", "growth_unit_count", "zone_count", "element_count",
                         "branching_order.1.axis_count", "bearer_rank.2.axis_count")
        ]
        result = compare_ensembles.compare_ensembles(raw_criterion, legacy, julia)
        self.assertTrue(result["accepted"])
        self.assertEqual(result["criterion"]["axis_state_contract"], "raw_only")
        self.assertEqual(result["axis_state_comparison"], "not available")
        self.assertIsNone(result["axis_state_assumption"])
        self.assertEqual(result["legacy_axis_state_references"][0], {
            "seed": 1, "axis_death_counts": {"1": 100},
            "branching_order_axis_death_counts": [
                {"branching_order": 0, "axis_death_counts": {"1": 1}},
                {"branching_order": 1, "axis_death_counts": {"1": 99}},
            ],
        })
        julia[4]["plants"][0]["summary"]["internode_count"] = 12
        julia[4]["plants"][0]["legacy_mtg_branch_orders"][1]["element_count"] = 8
        failed = compare_ensembles.compare_ensembles(raw_criterion, legacy, julia)
        self.assertFalse(failed["partitions"]["holdout"]["accepted"])
        self.assertFalse(failed["accepted"])

    def test_projected_ensemble_accepts_realization_specific_export_masks(self):
        legacy, julia = sample_maps([3] * 4, [3] * 4)
        add_branch_order_summaries(legacy, julia)
        for seed in legacy:
            add_export_projection(legacy, julia, seed, exported=(seed % 2 == 0))
        reviewed = criterion()
        reviewed["axis_state_contract"] = "raw_only"
        reviewed["metrics"] = [
            {"name": name, "max_absolute_mean_difference": 0, "max_ecdf_distance": 0}
            for name in ("growth_unit_count", "zone_count", "branching_order.1.growth_unit_count")
        ]
        result = compare_ensembles.compare_ensembles(reviewed, legacy, julia)
        self.assertTrue(result["accepted"])
        self.assertEqual(result["legacy_mtg_export_projection"], {
            "export_level_projection": "global_max_children_before_visibility_filter",
            "export_projection_scope": "unsimplified_topology",
        })
        self.assertNotEqual(julia[1]["plants"][0]["legacy_mtg_export_levels"],
                            julia[2]["plants"][0]["legacy_mtg_export_levels"])
        partial = compare_ensembles.compare_ensembles(
            reviewed, {seed: legacy[seed] for seed in (1, 2)},
            {seed: julia[seed] for seed in (1, 2)}, partition="calibration",
        )
        self.assertIsNone(partial["accepted"])
        self.assertTrue(partial["partitions"]["calibration"]["accepted"])

    def test_ensemble_rejects_mixing_candidate_and_projected_count_contracts(self):
        legacy, julia = sample_maps([3] * 4, [3] * 4)
        add_branch_order_summaries(legacy, julia)
        # The actual observed counts match, so only the incompatible contract
        # catches this mixture; it cannot hide behind a numerical threshold.
        add_export_projection(legacy, julia, 1, exported=True)
        reviewed = criterion()
        reviewed["axis_state_contract"] = "raw_only"
        with self.assertRaisesRegex(compare_ensembles.EnsembleError, "mixes candidate and projected"):
            compare_ensembles.compare_ensembles(reviewed, legacy, julia)

    def test_projected_ensemble_rejects_inconsistent_scope_or_rule(self):
        for field, invalid in (("export_projection_scope", "simplified_topology"),
                               ("export_level_projection", "visible_children_only")):
            with self.subTest(field=field):
                legacy, julia = sample_maps([3] * 4, [3] * 4)
                add_branch_order_summaries(legacy, julia)
                for seed in legacy:
                    add_export_projection(legacy, julia, seed, exported=True)
                julia[2]["plants"][0]["legacy_mtg_observation_contract"][field] = invalid
                reviewed = criterion()
                reviewed["axis_state_contract"] = "raw_only"
                with self.assertRaisesRegex(compare_ensembles.StructureComparisonError, "explicit unsimplified"):
                    compare_ensembles.compare_ensembles(reviewed, legacy, julia)

    def test_axis_state_criterion_default_is_explicit_and_unknown_contract_rejected(self):
        normalized = compare_ensembles.validate_criterion(criterion())
        self.assertEqual(normalized["axis_state_contract"], "historical_012")
        invalid = criterion()
        invalid["axis_state_contract"] = "raw_onyl"
        with self.assertRaisesRegex(compare_ensembles.EnsembleError, "axis_state_contract"):
            compare_ensembles.compare_ensembles(invalid, {}, {})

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
            paths, input_paths = write_file_inputs(root)
            criterion_path, legacy_index_path, julia_index_path = paths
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
