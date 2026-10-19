#!/usr/bin/env python3
"""Compare predeclared legacy and Julia AMAPSim seed ensembles."""

from __future__ import annotations

import argparse
import json
import math
import re
import tomllib
from pathlib import Path
from statistics import NormalDist
from typing import Any

from compare_structures import (
    AXIS_STATE_CONTRACTS,
    AXIS_STATE_METRICS,
    HISTORICAL_AXIS_STATE_ASSUMPTION,
    ComparisonError as StructureComparisonError,
    compare_structures,
    load_julia_manifest,
    load_legacy_summary,
    select_plant,
    sha256_file,
)


SCHEMA_VERSION = 1
COMMON_METRICS = (
    "axis_count",
    "growth_unit_count",
    "zone_count",
    "element_count",
    "active_axis_count",
    "ended_axis_count",
    "dead_axis_count",
    "unclassified_axis_state_count",
)
BRANCH_ORDER_METRIC = re.compile(
    r"branching_order\.(0|[1-9][0-9]*)\."
    + "(" + "|".join(COMMON_METRICS) + ")"
)
PHYSIOLOGICAL_AGE_METRIC = re.compile(
    r"physiological_age\.([1-9][0-9]*(?:\.[0-9]+)?)\.axis_count"
)
BRANCH_TYPE_METRIC = re.compile(
    r"branch_type\.([a-z][a-z0-9_]*)\.axis_count"
)
BEARER_RANK_METRIC = re.compile(
    r"bearer_rank\.([1-9][0-9]*)\.axis_count"
)
THRESHOLD_FIELDS = (
    "max_absolute_mean_difference",
    "max_symmetric_relative_mean_difference",
    "max_ecdf_distance",
    "max_quantile_symmetric_relative_difference",
)
CRITERION_FIELDS = {
    "schema_version",
    "case_name",
    "legacy_parameter_file",
    "legacy_age",
    "julia_parameter_sha256",
    "julia_development_time",
    "calibration_seeds",
    "holdout_seeds",
    "confidence_level",
    "quantiles",
    "metrics",
    "axis_state_contract",
}
INDEX_FIELDS = {"schema_version", "case_name", "kind", "files", "plant_index"}
PARTITIONS = ("calibration", "holdout")


class EnsembleError(RuntimeError):
    pass


def _selected_partitions(partition: str) -> tuple[str, ...]:
    if partition == "all":
        return PARTITIONS
    if partition not in PARTITIONS:
        raise EnsembleError("partition must be calibration, holdout, or all")
    return (partition,)


def _integer(value: Any, context: str) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or value < 0:
        raise EnsembleError(f"{context} must be a non-negative integer")
    return value


def _number(value: Any, context: str) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise EnsembleError(f"{context} must be numeric")
    number = float(value)
    if not math.isfinite(number):
        raise EnsembleError(f"{context} must be finite")
    return number


def _nonempty_string(value: Any, context: str) -> str:
    if not isinstance(value, str) or not value.strip():
        raise EnsembleError(f"{context} must be a non-empty string")
    return value


def _seed(value: Any, context: str) -> int:
    if isinstance(value, str):
        if not value.isascii() or not value.isdecimal():
            raise EnsembleError(f"{context} must be a non-negative integer")
        value = int(value)
    return _integer(value, context)


def _seed_partition(value: Any, context: str) -> list[int]:
    if not isinstance(value, list):
        raise EnsembleError(f"{context} must be an array of seeds")
    seeds = [_seed(item, f"{context} item") for item in value]
    if len(seeds) < 2:
        raise EnsembleError(f"{context} must contain at least two seeds")
    if len(set(seeds)) != len(seeds):
        raise EnsembleError(f"{context} must not contain duplicate seeds")
    return seeds


def _sha256(value: Any, context: str) -> str:
    digest = _nonempty_string(value, context).lower()
    if len(digest) != 64 or any(character not in "0123456789abcdef" for character in digest):
        raise EnsembleError(f"{context} must be a 64-character SHA-256 digest")
    return digest


def _canonical_age_token(value: str) -> str:
    age = float(value)
    if not math.isfinite(age):
        raise EnsembleError("physiological-age metric age must be finite")
    return str(int(age)) if age.is_integer() else format(age, ".12g")


def validate_criterion(value: dict[str, Any]) -> dict[str, Any]:
    if value.get("schema_version") != SCHEMA_VERSION:
        raise EnsembleError("unsupported ensemble criterion schema_version")
    unknown_fields = sorted(set(value) - CRITERION_FIELDS)
    if unknown_fields:
        raise EnsembleError(
            f"unknown ensemble criterion fields: {', '.join(unknown_fields)}"
        )

    axis_state_contract = value.get("axis_state_contract", "historical_012")
    if axis_state_contract not in AXIS_STATE_CONTRACTS:
        raise EnsembleError("axis_state_contract must be historical_012 or raw_only")

    calibration = _seed_partition(value.get("calibration_seeds"), "calibration_seeds")
    holdout = _seed_partition(value.get("holdout_seeds"), "holdout_seeds")
    overlap = sorted(set(calibration) & set(holdout))
    if overlap:
        raise EnsembleError(
            "calibration_seeds and holdout_seeds must be disjoint; "
            f"overlap: {overlap}"
        )

    confidence_level = _number(value.get("confidence_level"), "confidence_level")
    if not 0.0 < confidence_level < 1.0:
        raise EnsembleError("confidence_level must be strictly between zero and one")

    raw_quantiles = value.get("quantiles")
    if not isinstance(raw_quantiles, list) or not raw_quantiles:
        raise EnsembleError("quantiles must be a non-empty array")
    quantiles = [_number(item, "quantiles item") for item in raw_quantiles]
    if any(not 0.0 <= item <= 1.0 for item in quantiles):
        raise EnsembleError("quantiles must lie between zero and one")
    if quantiles != sorted(set(quantiles)):
        raise EnsembleError("quantiles must be strictly increasing and unique")

    raw_metrics = value.get("metrics")
    if not isinstance(raw_metrics, list) or not raw_metrics:
        raise EnsembleError("metrics must contain at least one metric criterion")
    metrics: list[dict[str, Any]] = []
    metric_names: set[str] = set()
    for index, raw_metric in enumerate(raw_metrics, start=1):
        if not isinstance(raw_metric, dict):
            raise EnsembleError(f"metrics item {index} must be a table")
        unknown_metric_fields = sorted(
            set(raw_metric) - ({"name"} | set(THRESHOLD_FIELDS))
        )
        if unknown_metric_fields:
            raise EnsembleError(
                f"unknown fields for metrics item {index}: "
                f"{', '.join(unknown_metric_fields)}"
            )
        name = _nonempty_string(raw_metric.get("name"), f"metrics item {index}.name")
        if (
            name not in COMMON_METRICS
            and BRANCH_ORDER_METRIC.fullmatch(name) is None
            and PHYSIOLOGICAL_AGE_METRIC.fullmatch(name) is None
            and BRANCH_TYPE_METRIC.fullmatch(name) is None
            and BEARER_RANK_METRIC.fullmatch(name) is None
        ):
            raise EnsembleError(
                f"unsupported ensemble metric {name!r}; expected a common metric "
                "or a branching_order, physiological_age, branch_type, or "
                "bearer_rank axis stratum"
            )
        if axis_state_contract == "raw_only" and (
            name in AXIS_STATE_METRICS
            or (
                (order_match := BRANCH_ORDER_METRIC.fullmatch(name)) is not None
                and order_match.group(2) in AXIS_STATE_METRICS
            )
        ):
            raise EnsembleError(
                f"ensemble metric {name!r} is unavailable with axis_state_contract=raw_only; "
                "raw DEATH codes have no verified semantic mapping"
            )
        age_match = PHYSIOLOGICAL_AGE_METRIC.fullmatch(name)
        if (
            age_match is not None
            and age_match.group(1) != _canonical_age_token(age_match.group(1))
        ):
            raise EnsembleError(
                f"physiological-age metric {name!r} must use the canonical numeric age"
            )
        if name in metric_names:
            raise EnsembleError(f"duplicate ensemble metric {name!r}")
        metric_names.add(name)

        normalized = {"name": name}
        for field in THRESHOLD_FIELDS:
            if field in raw_metric:
                threshold = _number(raw_metric[field], f"{name}.{field}")
                if threshold < 0.0:
                    raise EnsembleError(f"{name}.{field} must be non-negative")
                if field == "max_ecdf_distance" and threshold > 1.0:
                    raise EnsembleError(f"{name}.{field} cannot exceed one")
                if "symmetric_relative" in field and threshold > 2.0:
                    raise EnsembleError(f"{name}.{field} cannot exceed two")
                normalized[field] = threshold
        if len(normalized) == 1:
            raise EnsembleError(
                f"metric {name!r} must declare at least one acceptance threshold"
            )
        metrics.append(normalized)

    legacy_parameter_file = Path(
        _nonempty_string(value.get("legacy_parameter_file"), "legacy_parameter_file")
    )
    if legacy_parameter_file.name != str(legacy_parameter_file):
        raise EnsembleError("legacy_parameter_file must be a basename")

    julia_development_time = _number(
        value.get("julia_development_time"),
        "julia_development_time",
    )
    if julia_development_time < 0.0:
        raise EnsembleError("julia_development_time must be non-negative")

    return {
        "schema_version": SCHEMA_VERSION,
        "case_name": _nonempty_string(value.get("case_name"), "case_name"),
        "legacy_parameter_file": str(legacy_parameter_file),
        "legacy_age": _integer(value.get("legacy_age"), "legacy_age"),
        "julia_parameter_sha256": _sha256(
            value.get("julia_parameter_sha256"),
            "julia_parameter_sha256",
        ),
        "julia_development_time": julia_development_time,
        "calibration_seeds": calibration,
        "holdout_seeds": holdout,
        "confidence_level": confidence_level,
        "quantiles": quantiles,
        "metrics": metrics,
        "axis_state_contract": axis_state_contract,
    }


def _load_toml(path: Path, context: str) -> dict[str, Any]:
    try:
        with path.open("rb") as stream:
            value = tomllib.load(stream)
    except tomllib.TOMLDecodeError as error:
        raise EnsembleError(f"invalid {context} TOML: {path}") from error
    return value


def load_criterion(path: Path) -> dict[str, Any]:
    return validate_criterion(_load_toml(path, "ensemble criterion"))


def load_index(
    path: Path,
    expected_kind: str,
    expected_case_name: str,
    *,
    expected_sample_count: int | None = None,
) -> dict[str, Any]:
    value = _load_toml(path, f"{expected_kind} ensemble index")
    if value.get("schema_version") != SCHEMA_VERSION:
        raise EnsembleError(f"unsupported {expected_kind} index schema_version")
    unknown_fields = sorted(set(value) - INDEX_FIELDS)
    if unknown_fields:
        raise EnsembleError(
            f"unknown {expected_kind} index fields: {', '.join(unknown_fields)}"
        )
    if value.get("kind") != expected_kind:
        raise EnsembleError(f"ensemble index kind must be {expected_kind!r}")
    if value.get("case_name") != expected_case_name:
        raise EnsembleError(
            f"{expected_kind} index case_name does not match the criterion"
        )

    raw_files = value.get("files")
    if not isinstance(raw_files, list) or not raw_files:
        raise EnsembleError(f"{expected_kind} index files must be a non-empty array")
    # Index entries have no seed metadata. A partial comparison therefore needs
    # a dedicated index; reject mixed indexes before touching any sample file.
    if expected_sample_count is not None and len(raw_files) != expected_sample_count:
        raise EnsembleError(
            f"{expected_kind} index must contain exactly {expected_sample_count} "
            f"files for the selected partition; got {len(raw_files)}"
        )
    index_directory = path.parent.resolve()
    files: list[dict[str, Any]] = []
    resolved_paths: set[Path] = set()
    for item in raw_files:
        raw_relative = _nonempty_string(item, f"{expected_kind} index file")
        relative = Path(raw_relative)
        if (
            relative.is_absolute()
            or ".." in relative.parts
            or relative.as_posix() != raw_relative
        ):
            raise EnsembleError(
                f"{expected_kind} index paths must be normalized relative paths"
            )
        resolved = (index_directory / relative).resolve(strict=True)
        if not resolved.is_relative_to(index_directory) or not resolved.is_file():
            raise EnsembleError(
                f"{expected_kind} index path must resolve to a regular file below the index"
            )
        if resolved in resolved_paths:
            raise EnsembleError(f"{expected_kind} index contains duplicate files")
        resolved_paths.add(resolved)
        files.append(
            {
                "relative_path": relative.as_posix(),
                "path": resolved,
                "sha256": sha256_file(resolved),
            }
        )

    plant_index = value.get("plant_index")
    if expected_kind == "legacy" and plant_index is not None:
        raise EnsembleError("legacy ensemble index must not declare plant_index")
    if plant_index is not None:
        plant_index = _integer(plant_index, "plant_index")
        if plant_index == 0:
            raise EnsembleError("plant_index must be positive")

    return {
        "kind": expected_kind,
        "case_name": expected_case_name,
        "plant_index": plant_index,
        "path": path,
        "sha256": sha256_file(path),
        "files": files,
    }


def _validate_legacy_sample(
    summary: dict[str, Any],
    criterion: dict[str, Any],
) -> int:
    run = summary.get("legacy_run")
    if not isinstance(run, dict):
        raise EnsembleError("legacy summary has no legacy_run provenance")
    if run.get("parameter_file") != criterion["legacy_parameter_file"]:
        raise EnsembleError("legacy summary parameter_file does not match the criterion")
    if _integer(run.get("age"), "legacy_run.age") != criterion["legacy_age"]:
        raise EnsembleError("legacy summary age does not match the criterion")
    return _seed(run.get("seed"), "legacy_run.seed")


def _validate_julia_sample(
    manifest: dict[str, Any],
    criterion: dict[str, Any],
    plant_index: int | None,
) -> tuple[int, dict[str, Any]]:
    plant = select_plant(manifest, plant_index)
    development_time = _number(
        plant.get("development_time"),
        "Julia plant development_time",
    )
    if development_time != criterion["julia_development_time"]:
        raise EnsembleError("Julia development_time does not match the criterion")
    parameters = plant.get("parameters")
    if not isinstance(parameters, dict):
        raise EnsembleError("Julia plant has no parameter provenance")
    parameter_sha256 = parameters.get("sha256")
    if not isinstance(parameter_sha256, str):
        raise EnsembleError("Julia plant parameter provenance has no SHA-256")
    if parameter_sha256.lower() != criterion["julia_parameter_sha256"]:
        raise EnsembleError("Julia parameter SHA-256 does not match the criterion")
    return _seed(plant.get("random_seed"), "Julia plant random_seed"), plant


def _check_seed_set(
    samples: dict[int, dict[str, Any]],
    expected: set[int],
    context: str,
) -> None:
    observed = set(samples)
    if observed == expected:
        return
    missing = sorted(expected - observed)
    unexpected = sorted(observed - expected)
    raise EnsembleError(
        f"{context} seed set does not match the criterion; "
        f"missing={missing}, unexpected={unexpected}"
    )


def _quantile(values: list[float], probability: float) -> float:
    ordered = sorted(values)
    position = (len(ordered) - 1) * probability
    lower = math.floor(position)
    upper = math.ceil(position)
    if lower == upper:
        return ordered[lower]
    weight = position - lower
    return ordered[lower] * (1.0 - weight) + ordered[upper] * weight


def _quantile_key(probability: float) -> str:
    return format(probability, ".12g")


def _sample_statistics(
    values: list[float],
    quantiles: list[float],
    confidence_level: float,
) -> dict[str, Any]:
    count = len(values)
    mean = math.fsum(values) / count
    variance = math.fsum((value - mean) ** 2 for value in values) / (count - 1)
    standard_deviation = math.sqrt(variance)
    critical_value = NormalDist().inv_cdf(0.5 + confidence_level / 2.0)
    margin = critical_value * standard_deviation / math.sqrt(count)
    return {
        "count": count,
        "minimum": min(values),
        "maximum": max(values),
        "mean": mean,
        "sample_standard_deviation": standard_deviation,
        "mean_confidence_interval": {
            "confidence_level": confidence_level,
            "method": "normal approximation",
            "lower": mean - margin,
            "upper": mean + margin,
        },
        "quantiles": {
            _quantile_key(probability): _quantile(values, probability)
            for probability in quantiles
        },
    }


def _ecdf_distance(left: list[float], right: list[float]) -> float:
    left_ordered = sorted(left)
    right_ordered = sorted(right)
    left_index = 0
    right_index = 0
    distance = 0.0
    for value in sorted(set(left_ordered + right_ordered)):
        while left_index < len(left_ordered) and left_ordered[left_index] <= value:
            left_index += 1
        while right_index < len(right_ordered) and right_ordered[right_index] <= value:
            right_index += 1
        distance = max(
            distance,
            abs(left_index / len(left_ordered) - right_index / len(right_ordered)),
        )
    return distance


def _symmetric_relative_difference(left: float, right: float) -> float:
    denominator = abs(left) + abs(right)
    return 0.0 if denominator == 0.0 else 2.0 * abs(right - left) / denominator


def _metric_comparison(
    name: str,
    thresholds: dict[str, Any],
    legacy_values: list[float],
    julia_values: list[float],
    quantiles: list[float],
    confidence_level: float,
) -> dict[str, Any]:
    legacy = _sample_statistics(legacy_values, quantiles, confidence_level)
    julia = _sample_statistics(julia_values, quantiles, confidence_level)
    quantile_differences = {
        key: _symmetric_relative_difference(legacy_value, julia["quantiles"][key])
        for key, legacy_value in legacy["quantiles"].items()
    }
    observed = {
        "absolute_mean_difference": abs(julia["mean"] - legacy["mean"]),
        "symmetric_relative_mean_difference": _symmetric_relative_difference(
            legacy["mean"],
            julia["mean"],
        ),
        "ecdf_distance": _ecdf_distance(legacy_values, julia_values),
        "quantile_symmetric_relative_differences": quantile_differences,
        "maximum_quantile_symmetric_relative_difference": max(
            quantile_differences.values()
        ),
    }
    threshold_to_observed = {
        "max_absolute_mean_difference": "absolute_mean_difference",
        "max_symmetric_relative_mean_difference": "symmetric_relative_mean_difference",
        "max_ecdf_distance": "ecdf_distance",
        "max_quantile_symmetric_relative_difference": (
            "maximum_quantile_symmetric_relative_difference"
        ),
    }
    checks = []
    for threshold_name, observed_name in threshold_to_observed.items():
        if threshold_name not in thresholds:
            continue
        maximum = thresholds[threshold_name]
        checks.append(
            {
                "criterion": threshold_name,
                "observed": observed[observed_name],
                "maximum": maximum,
                "passed": observed[observed_name] <= maximum,
            }
        )
    return {
        "metric": name,
        "legacy": legacy,
        "julia": julia,
        "comparison": observed,
        "checks": checks,
        "accepted": all(check["passed"] for check in checks),
    }


def compare_ensembles(
    criterion_value: dict[str, Any],
    legacy_samples: dict[int, dict[str, Any]],
    julia_samples: dict[int, dict[str, Any]],
    plant_index: int | None = None,
    *,
    partition: str = "all",
) -> dict[str, Any]:
    """Evaluate selected seeds; global ``accepted`` is None for partial runs."""
    criterion = validate_criterion(criterion_value)
    selected_partitions = _selected_partitions(partition)
    expected_seeds = {
        seed
        for name in selected_partitions
        for seed in criterion[f"{name}_seeds"]
    }
    _check_seed_set(legacy_samples, expected_seeds, "legacy ensemble")
    _check_seed_set(julia_samples, expected_seeds, "Julia ensemble")

    values = {
        metric["name"]: {"legacy": {}, "julia": {}}
        for metric in criterion["metrics"]
    }
    legacy_axis_state_references = []
    projection_contracts: set[tuple[str, ...]] = set()
    for seed in sorted(expected_seeds):
        embedded_legacy_seed = _validate_legacy_sample(legacy_samples[seed], criterion)
        embedded_julia_seed, _ = _validate_julia_sample(
            julia_samples[seed],
            criterion,
            plant_index,
        )
        if embedded_legacy_seed != seed:
            raise EnsembleError(
                f"legacy sample key {seed} does not match embedded seed {embedded_legacy_seed}"
            )
        if embedded_julia_seed != seed:
            raise EnsembleError(
                f"Julia sample key {seed} does not match embedded seed {embedded_julia_seed}"
            )
        common = compare_structures(
            legacy_samples[seed],
            julia_samples[seed],
            plant_index,
            axis_state_contract=criterion["axis_state_contract"],
        )
        observation_contract = common["julia"]["legacy_mtg_observation_contract"]
        projection_contract = (
            (
                observation_contract["export_level_projection"],
                observation_contract["export_projection_scope"],
            )
            if "legacy_mtg_export_levels" in common["julia"] else ()
        )
        projection_contracts.add(projection_contract)
        if len(projection_contracts) != 1:
            raise EnsembleError(
                "Julia ensemble mixes candidate and projected export observation "
                "contracts or incompatible projection rules/scopes"
            )
        legacy_axis_state_references.append({
            "seed": seed,
            "axis_death_counts": common["legacy"]["axis_death_counts"],
            "branching_order_axis_death_counts": (
                common["legacy"]["branching_order_axis_death_counts"]
            ),
        })
        common_metrics = {item["metric"]: item for item in common["metrics"]}
        for metric_name in values:
            item = common_metrics.get(metric_name)
            if item is None:
                if (
                    BRANCH_ORDER_METRIC.fullmatch(metric_name) is not None
                    and common["branching_order_comparison"] == "included"
                ) or (
                    PHYSIOLOGICAL_AGE_METRIC.fullmatch(metric_name) is not None
                    and common["physiological_age_comparison"] == "complete"
                ) or (
                    BRANCH_TYPE_METRIC.fullmatch(metric_name) is not None
                    and common["branch_type_comparison"] == "included"
                ) or (
                    BEARER_RANK_METRIC.fullmatch(metric_name) is not None
                    and common["bearer_rank_comparison"] == "included"
                ):
                    legacy_value = 0.0
                    julia_value = 0.0
                else:
                    raise EnsembleError(
                        f"ensemble metric {metric_name!r} is unavailable for seed {seed}"
                    )
            else:
                legacy_value = float(item["legacy"])
                julia_value = float(item["julia"])
            values[metric_name]["legacy"][seed] = legacy_value
            values[metric_name]["julia"][seed] = julia_value

    partitions: dict[str, Any] = {}
    for partition_name in selected_partitions:
        seeds = criterion[f"{partition_name}_seeds"]
        metric_results = []
        for thresholds in criterion["metrics"]:
            name = thresholds["name"]
            metric_results.append(
                _metric_comparison(
                    name,
                    thresholds,
                    [values[name]["legacy"][seed] for seed in seeds],
                    [values[name]["julia"][seed] for seed in seeds],
                    criterion["quantiles"],
                    criterion["confidence_level"],
                )
            )
        partitions[partition_name] = {
            "seeds": seeds,
            "metrics": metric_results,
            "accepted": all(metric["accepted"] for metric in metric_results),
        }

    result = {
        "schema_version": SCHEMA_VERSION,
        "criterion": criterion,
        "partition": partition,
        "partitions": partitions,
        "global_acceptance_evaluated": partition == "all",
        "axis_state_contract": criterion["axis_state_contract"],
        "axis_state_comparison": (
            "included" if criterion["axis_state_contract"] == "historical_012"
            else "not available"
        ),
        "axis_state_semantics_verified": False,
        "axis_state_assumption": (
            HISTORICAL_AXIS_STATE_ASSUMPTION
            if criterion["axis_state_contract"] == "historical_012" else None
        ),
        "legacy_axis_state_references": legacy_axis_state_references,
        "accepted": (
            all(result["accepted"] for result in partitions.values())
            if partition == "all"
            else None
        ),
        "excluded": [
            "pairwise same-seed random-draw or event correspondence",
            "structural or stratified metrics not named by the reviewed criterion",
            "branch-type criteria when legacy summaries lack instrumented branch_types",
            "physiological-age categories absent from a partial legacy OPF capture",
            "bearer-rank criteria when either input predates complete local-rank summaries",
            "per-internode geometry and mesh correspondence",
            *(
                ["global and branching-order semantic axis states: raw DEATH codes "
                 "have no verified semantic mapping"]
                if criterion["axis_state_contract"] == "raw_only" else []
            ),
        ],
    }
    # The rule and scope define the cohort's observable. Realized maxima and
    # exported-level masks may legitimately differ between independent plants.
    if projection_contract:
        result["legacy_mtg_export_projection"] = {
            "export_level_projection": projection_contract[0],
            "export_projection_scope": projection_contract[1],
        }
    return result


def _load_legacy_samples(
    index: dict[str, Any],
    criterion: dict[str, Any],
) -> tuple[dict[int, dict[str, Any]], list[dict[str, Any]]]:
    samples: dict[int, dict[str, Any]] = {}
    provenance = []
    for item in index["files"]:
        summary = load_legacy_summary(item["path"])
        seed = _validate_legacy_sample(summary, criterion)
        if seed in samples:
            raise EnsembleError(f"legacy ensemble contains duplicate seed {seed}")
        samples[seed] = summary
        provenance.append(
            {
                "seed": seed,
                "path": item["relative_path"],
                "sha256": item["sha256"],
            }
        )
    provenance.sort(key=lambda item: item["seed"])
    return samples, provenance


def _load_julia_samples(
    index: dict[str, Any],
    criterion: dict[str, Any],
) -> tuple[dict[int, dict[str, Any]], list[dict[str, Any]]]:
    samples: dict[int, dict[str, Any]] = {}
    provenance = []
    for item in index["files"]:
        manifest = load_julia_manifest(item["path"])
        seed, _ = _validate_julia_sample(manifest, criterion, index["plant_index"])
        if seed in samples:
            raise EnsembleError(f"Julia ensemble contains duplicate seed {seed}")
        samples[seed] = manifest
        provenance.append(
            {
                "seed": seed,
                "path": item["relative_path"],
                "sha256": item["sha256"],
            }
        )
    provenance.sort(key=lambda item: item["seed"])
    return samples, provenance


def compare_ensemble_files(
    criterion_path: Path,
    legacy_index_path: Path,
    julia_index_path: Path,
    *,
    partition: str = "all",
) -> tuple[dict[str, Any], tuple[Path, ...]]:
    criterion = load_criterion(criterion_path)
    selected_partitions = _selected_partitions(partition)
    expected_sample_count = (
        sum(len(criterion[f"{name}_seeds"]) for name in selected_partitions)
        if partition != "all"
        else None
    )
    legacy_index = load_index(
        legacy_index_path,
        "legacy",
        criterion["case_name"],
        expected_sample_count=expected_sample_count,
    )
    julia_index = load_index(
        julia_index_path,
        "julia",
        criterion["case_name"],
        expected_sample_count=expected_sample_count,
    )
    legacy_samples, legacy_provenance = _load_legacy_samples(
        legacy_index,
        criterion,
    )
    julia_samples, julia_provenance = _load_julia_samples(
        julia_index,
        criterion,
    )
    result = compare_ensembles(
        criterion,
        legacy_samples,
        julia_samples,
        julia_index["plant_index"],
        partition=partition,
    )
    result["methodology"] = {
        "acceptance": (
            "every declared threshold must pass independently in both the "
            "calibration and holdout partitions"
            if partition == "all"
            else (
                f"only the {partition} partition is evaluated; "
                "global acceptance is not evaluated"
            )
        ),
        "confidence_interval": "normal approximation for each sample mean",
        "distribution_distance": (
            "two-sample empirical-CDF supremum distance reported as an effect size"
        ),
        "relative_difference": (
            "symmetric absolute relative difference: 2*abs(a-b)/(abs(a)+abs(b))"
        ),
    }
    result["inputs"] = {
        "criterion": {
            "path": criterion_path.name,
            "sha256": sha256_file(criterion_path),
        },
        "legacy_index": {
            "path": legacy_index_path.name,
            "sha256": legacy_index["sha256"],
            "samples": legacy_provenance,
        },
        "julia_index": {
            "path": julia_index_path.name,
            "sha256": julia_index["sha256"],
            "plant_index": julia_index["plant_index"],
            "samples": julia_provenance,
        },
    }
    inputs = (
        criterion_path,
        legacy_index_path,
        julia_index_path,
        *(item["path"] for item in legacy_index["files"]),
        *(item["path"] for item in julia_index["files"]),
    )
    return result, inputs


def write_comparison(result: dict[str, Any], output: Path, inputs: tuple[Path, ...]) -> None:
    destination = output.resolve()
    if destination in {path.resolve() for path in inputs}:
        raise EnsembleError("ensemble comparison output must not replace an input")
    if destination.exists():
        raise EnsembleError(f"ensemble comparison output already exists: {destination}")
    if not destination.parent.is_dir():
        raise EnsembleError(
            f"ensemble comparison output directory does not exist: {destination.parent}"
        )
    temporary = destination.with_suffix(destination.suffix + ".tmp")
    temporary.write_text(
        json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    temporary.replace(destination)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("criterion", type=Path)
    parser.add_argument("legacy_index", type=Path)
    parser.add_argument("julia_index", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument(
        "--partition",
        choices=(*PARTITIONS, "all"),
        default="all",
        help=(
            "partition to evaluate (default: all); partial modes require indexes "
            "containing only the selected samples and never declare global "
            "acceptance; exit status reflects the selected partition's thresholds"
        ),
    )
    args = parser.parse_args()

    try:
        criterion_path = args.criterion.resolve(strict=True)
        legacy_index_path = args.legacy_index.resolve(strict=True)
        julia_index_path = args.julia_index.resolve(strict=True)
        result, inputs = compare_ensemble_files(
            criterion_path,
            legacy_index_path,
            julia_index_path,
            partition=args.partition,
        )
        write_comparison(result, args.output, inputs)
    except (OSError, EnsembleError, StructureComparisonError) as error:
        parser.error(str(error))
    return 0 if all(item["accepted"] for item in result["partitions"].values()) else 1


if __name__ == "__main__":
    raise SystemExit(main())
