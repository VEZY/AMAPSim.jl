#!/usr/bin/env python3
"""Compare common botanical counts in legacy and Julia AMAPSim summaries."""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import re
import tomllib
from pathlib import Path
from typing import Any


SCHEMA_VERSION = 1
SUPPORTED_LEGACY_SUMMARY_VERSIONS = (1, 2, 3, 4, 5)
COUNT_FIELDS = {
    "axis_count": ("B", "legacy_mtg_axis_count", "axis_count", "axis_count"),
    "growth_unit_count": (
        "U",
        "legacy_mtg_developed_growth_unit_count",
        "developed_growth_unit_count",
        "growth_unit_count",
    ),
    "zone_count": (
        "Z",
        "legacy_mtg_developed_zone_count",
        "developed_zone_count",
        "zone_count",
    ),
    "element_count": (
        "E",
        "legacy_mtg_element_count",
        "developed_internode_count",
        "internode_count",
    ),
}
EXPORT_LEVEL_PROJECTION = "global_max_children_before_visibility_filter"
EXPORT_PROJECTION_SCOPE = "unsimplified_topology"
EXPORT_LEVEL_FIELDS = {
    "growth_unit": ("U", "legacy_mtg_export_growth_unit_count", "growth_unit_count"),
    "growth_cycle": ("C", "legacy_mtg_export_growth_cycle_count", "growth_cycle_count"),
    "zone": ("Z", "legacy_mtg_export_zone_count", "zone_count"),
}
LEGACY_AXIS_STATES = {
    "active_axis_count": "0",
    "ended_axis_count": "1",
    "dead_axis_count": "2",
}
AXIS_STATE_CONTRACTS = ("historical_012", "raw_only")
AXIS_STATE_METRICS = (*LEGACY_AXIS_STATES, "unclassified_axis_state_count")
HISTORICAL_AXIS_STATE_ASSUMPTION = (
    "Unverified historical assumption: DEATH 0 is active, 1 is ended, 2 is dead; "
    "other codes are compared with Julia pruned/other states. This mapping is "
    "not established for the archived executable."
)
GEOMETRY_FIELDS = ("XX", "YY", "ZZ", "Dia")
BRANCH_ORDER_COUNT_FIELDS = {
    "axis_count": "B",
    "growth_unit_count": "U",
    "zone_count": "Z",
    "element_count": "E",
}
BRANCH_TYPE_LABEL = re.compile(r"[a-z][a-z0-9_]*")


class ComparisonError(RuntimeError):
    pass


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def validate_legacy_schema_version(summary: Any) -> dict[str, Any]:
    if not isinstance(summary, dict):
        raise ComparisonError("legacy summary must be an object")
    if summary.get("schema_version") not in SUPPORTED_LEGACY_SUMMARY_VERSIONS:
        raise ComparisonError("unsupported legacy summary schema_version")
    return summary


def validate_legacy_summary(summary: Any) -> dict[str, Any]:
    summary = validate_legacy_schema_version(summary)
    structure = summary.get("structure")
    if not isinstance(structure, dict):
        raise ComparisonError("legacy summary has no structure object")
    if summary["schema_version"] >= 2 and not isinstance(
        structure.get("branching_orders"),
        list,
    ):
        raise ComparisonError(
            "legacy summary schema versions 2 and newer require branching_orders"
        )
    if summary["schema_version"] >= 3:
        geometry = structure.get("geometry")
        if not isinstance(geometry, dict) or not isinstance(
            geometry.get("primary_axis_internodes"),
            list,
        ):
            raise ComparisonError(
                "legacy summary schema version 3 requires primary-axis geometry rows"
            )
    if summary["schema_version"] >= 4:
        geometry = structure.get("geometry")
        if not isinstance(geometry, dict) or not isinstance(
            geometry.get("axis_internodes"),
            list,
        ):
            raise ComparisonError(
                "legacy summary schema version 4 requires all-axis geometry rows"
            )
    if summary["schema_version"] >= 5:
        if not isinstance(structure.get("bearer_ranks"), list):
            raise ComparisonError(
                "legacy summary schema version 5 requires bearer_ranks"
            )
        for name in ("physiological_age_capture", "branch_type_capture"):
            capture = structure.get(name)
            if not isinstance(capture, dict) or capture.get("status") not in {
                "complete",
                "partial",
                "not available",
            }:
                raise ComparisonError(
                    f"legacy summary schema version 5 requires a valid {name} object"
                )
        if structure["physiological_age_capture"]["status"] in {
            "complete",
            "partial",
        } and not isinstance(structure.get("physiological_ages"), list):
            raise ComparisonError(
                "available physiological-age capture requires physiological_ages"
            )
        if (
            structure["branch_type_capture"]["status"] == "complete"
            and not isinstance(structure.get("branch_types"), list)
        ):
            raise ComparisonError(
                "complete branch-type capture requires branch_types"
            )
    return summary


def load_legacy_summary(path: Path) -> dict[str, Any]:
    try:
        summary = json.loads(path.read_text(encoding="utf-8"))
    except (json.JSONDecodeError, UnicodeError) as error:
        raise ComparisonError(f"invalid legacy summary JSON: {path}") from error
    return validate_legacy_summary(summary)


def validate_julia_schema_version(manifest: Any) -> dict[str, Any]:
    if not isinstance(manifest, dict):
        raise ComparisonError("Julia run manifest must be an object")
    if manifest.get("schema_version") != 1 or manifest.get("generator") != "AMAPSim.jl":
        raise ComparisonError("input is not an AMAPSim.jl schema-version-1 run manifest")
    return manifest


def validate_julia_manifest(manifest: Any) -> dict[str, Any]:
    manifest = validate_julia_schema_version(manifest)
    plants = manifest.get("plants")
    if not isinstance(plants, list) or not plants:
        raise ComparisonError("Julia run manifest has no plants")
    return manifest


def load_julia_manifest(path: Path) -> dict[str, Any]:
    try:
        with path.open("rb") as stream:
            manifest = tomllib.load(stream)
    except tomllib.TOMLDecodeError as error:
        raise ComparisonError(f"invalid Julia run manifest TOML: {path}") from error
    return validate_julia_manifest(manifest)


def select_plant(manifest: dict[str, Any], plant_index: int | None) -> dict[str, Any]:
    plants = manifest["plants"]
    if plant_index is None:
        if len(plants) != 1:
            raise ComparisonError(
                "Julia run manifest contains multiple plants; pass --plant-index"
            )
        return plants[0]
    matches = [plant for plant in plants if plant.get("plant_index") == plant_index]
    if len(matches) != 1:
        raise ComparisonError(
            f"expected one Julia plant with plant_index={plant_index}, got {len(matches)}"
        )
    return matches[0]


def integer_field(mapping: dict[str, Any], key: str, context: str) -> int:
    value = mapping.get(key)
    if isinstance(value, bool) or not isinstance(value, int) or value < 0:
        raise ComparisonError(f"{context}.{key} must be a non-negative integer")
    return value


def julia_export_projection(
    plant: dict[str, Any],
    summary: dict[str, Any],
) -> dict[str, Any] | None:
    """Validate the complete, explicitly declared unsimplified export view.

    Candidate container counts retain their historical meaning. A projection
    must never silently fall back to those candidates or to their order rows.
    """
    contract = plant.get("legacy_mtg_observation_contract")
    has_contract_marker = isinstance(contract, dict) and any(
        isinstance(key, str) and key.startswith("export_") for key in contract
    )
    has_projected_data = any(
        isinstance(key, str) and key.startswith("legacy_mtg_export_")
        for mapping in (plant, summary)
        for key in mapping
    )
    if not has_contract_marker and not has_projected_data:
        return None
    if not isinstance(contract, dict) or (
        contract.get("export_level_projection") != EXPORT_LEVEL_PROJECTION
        or contract.get("export_projection_scope") != EXPORT_PROJECTION_SCOPE
    ):
        raise ComparisonError(
            "Julia export projection requires the explicit unsimplified global "
            "max-children-before-visibility-filter contract"
        )
    # Require the old candidate view too: B/E retain that view's existing
    # identity, while the new U/C/Z fields describe exported rows only.
    for _, legacy_name, _, _ in COUNT_FIELDS.values():
        integer_field(summary, legacy_name, "Julia summary")

    levels = plant.get("legacy_mtg_export_levels")
    if not isinstance(levels, dict) or set(levels) != set(EXPORT_LEVEL_FIELDS):
        raise ComparisonError("Julia legacy_mtg_export_levels must contain growth_unit, growth_cycle, and zone")
    for name, (symbol, count_field, _) in EXPORT_LEVEL_FIELDS.items():
        level = levels[name]
        context = f"Julia legacy_mtg_export_levels.{name}"
        if not isinstance(level, dict) or set(level) != {"symbol", "maximum_children", "exported"}:
            raise ComparisonError(f"{context} requires symbol, maximum_children, and exported")
        if level["symbol"] != symbol:
            raise ComparisonError(f"{context}.symbol must be {symbol}")
        maximum = integer_field(level, "maximum_children", context)
        if not isinstance(level["exported"], bool) or level["exported"] != (maximum > 1):
            raise ComparisonError(f"{context}.exported must be a boolean equal to maximum_children > 1")
        count = integer_field(summary, count_field, "Julia summary")
        if not level["exported"] and count != 0:
            raise ComparisonError(f"Julia summary.{count_field} must be zero for a suppressed export level")

    rows = _branch_order_map(
        plant.get("legacy_mtg_export_branch_orders"),
        "Julia projected export",
    )
    global_fields = {
        "axis_count": "legacy_mtg_axis_count",
        "element_count": "legacy_mtg_element_count",
        **{row_field: count_field for _, count_field, row_field in EXPORT_LEVEL_FIELDS.values()},
    }
    for row_field, global_field in global_fields.items():
        total = sum(
            integer_field(row, row_field, f"Julia projected export branching order {order}")
            for order, row in rows.items()
        )
        if total != summary[global_field]:
            raise ComparisonError(
                f"Julia projected export branching-order {row_field} total {total} "
                f"does not match global value {summary[global_field]}"
            )
    for name, (_, _, row_field) in EXPORT_LEVEL_FIELDS.items():
        if not levels[name]["exported"] and any(row[row_field] != 0 for row in rows.values()):
            raise ComparisonError(f"Julia projected export {row_field} must be zero in every order for a suppressed level")
    return levels


def raw_axis_death_counts(value: Any, context: str) -> dict[str, int]:
    if not isinstance(value, dict):
        raise ComparisonError(f"{context} must be an object")
    return {key: integer_field(value, key, context) for key in value}


def numeric_field(mapping: dict[str, Any], key: str, context: str) -> float:
    value = mapping.get(key)
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ComparisonError(f"{context}.{key} must be numeric")
    number = float(value)
    if not math.isfinite(number):
        raise ComparisonError(f"{context}.{key} must be finite")
    return number


def metric(name: str, legacy: int, julia: int) -> dict[str, Any]:
    return {
        "metric": name,
        "legacy": legacy,
        "julia": julia,
        "difference": julia - legacy,
        "equal": julia == legacy,
    }


def tolerance_metric(
    name: str,
    legacy: float,
    julia: float,
    absolute_tolerance: float,
) -> dict[str, Any]:
    difference = julia - legacy
    return {
        "metric": name,
        "legacy": legacy,
        "julia": julia,
        "difference": difference,
        "absolute_difference": abs(difference),
        "absolute_tolerance": absolute_tolerance,
        "equal": abs(difference) <= absolute_tolerance,
    }


def geometry_metrics(
    legacy_summary: dict[str, Any],
    julia_plant: dict[str, Any],
    absolute_tolerance: float,
) -> list[dict[str, Any]]:
    if not math.isfinite(absolute_tolerance) or absolute_tolerance < 0:
        raise ComparisonError("geometry absolute tolerance must be finite and non-negative")

    legacy_geometry = legacy_summary["structure"].get("geometry")
    julia_geometry = julia_plant.get("geometry")
    if not isinstance(legacy_geometry, dict):
        raise ComparisonError("legacy summary has no geometry object")
    if not isinstance(julia_geometry, dict):
        raise ComparisonError(
            "selected Julia plant has no geometry summary; generate the manifest "
            "with include_geometry=true"
        )
    # summarize_mtg.py measures only emitted E rows. Native mesh envelopes
    # include organs on hidden axes, and native Internode counts omit other
    # botanical products. A supplied E projection must be complete.
    if "legacy_mtg" in julia_geometry:
        julia_geometry = julia_geometry["legacy_mtg"]
        if not isinstance(julia_geometry, dict):
            raise ComparisonError("Julia geometry.legacy_mtg must be an object")
        observed = sum(
            integer_field(julia_geometry, key, "Julia geometry.legacy_mtg")
            for key in ("complete_internode_rows", "incomplete_internode_rows")
        )
        if observed != integer_field(
            julia_plant["summary"], "legacy_mtg_element_count", "Julia summary"
        ):
            raise ComparisonError("Julia geometry.legacy_mtg row total disagrees with E count")

    metrics = [
        metric(
            "geometry.complete_internode_rows",
            integer_field(
                legacy_geometry,
                "complete_internode_rows",
                "legacy geometry",
            ),
            integer_field(
                julia_geometry,
                "complete_internode_rows",
                "Julia geometry",
            ),
        ),
        metric(
            "geometry.incomplete_internode_rows",
            integer_field(
                legacy_geometry,
                "incomplete_internode_rows",
                "legacy geometry",
            ),
            integer_field(
                julia_geometry,
                "incomplete_internode_rows",
                "Julia geometry",
            ),
        ),
    ]

    legacy_ranges = legacy_geometry.get("ranges")
    julia_ranges = julia_geometry.get("ranges")
    if not isinstance(legacy_ranges, dict) or not isinstance(julia_ranges, dict):
        raise ComparisonError("legacy and Julia geometry summaries require ranges objects")
    for field in GEOMETRY_FIELDS:
        legacy_bounds = legacy_ranges.get(field)
        julia_bounds = julia_ranges.get(field)
        if not isinstance(legacy_bounds, dict) or not isinstance(julia_bounds, dict):
            raise ComparisonError(f"legacy and Julia geometry ranges require {field}")
        for bound in ("minimum", "maximum"):
            metrics.append(
                tolerance_metric(
                    f"geometry.{field}.{bound}",
                    numeric_field(legacy_bounds, bound, f"legacy geometry ranges.{field}"),
                    numeric_field(julia_bounds, bound, f"Julia geometry ranges.{field}"),
                    absolute_tolerance,
                )
            )
    return metrics


def _primary_axis_row_map(rows: Any, context: str) -> dict[int, dict[str, float]]:
    if not isinstance(rows, list):
        raise ComparisonError(f"{context} primary-axis geometry rows must be an array")
    result: dict[int, dict[str, float]] = {}
    for row_number, row in enumerate(rows, start=1):
        if not isinstance(row, dict):
            raise ComparisonError(
                f"{context} primary-axis geometry row {row_number} must be an object"
            )
        axis_index = integer_field(
            row,
            "axis_internode_index",
            f"{context} primary-axis geometry row {row_number}",
        )
        if axis_index < 1:
            raise ComparisonError(
                f"{context} primary-axis axis_internode_index must be positive"
            )
        if axis_index in result:
            raise ComparisonError(
                f"{context} primary-axis geometry contains index {axis_index} twice"
            )
        result[axis_index] = {
            field: numeric_field(
                row,
                field,
                f"{context} primary-axis geometry row {row_number}",
            )
            for field in GEOMETRY_FIELDS
        }
    expected = list(range(1, len(result) + 1))
    if sorted(result) != expected:
        raise ComparisonError(
            f"{context} primary-axis geometry indexes must form a contiguous "
            "one-based sequence"
        )
    return result


def primary_axis_geometry_comparison(
    legacy_summary: dict[str, Any],
    julia_plant: dict[str, Any],
    absolute_tolerance: float,
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    if not math.isfinite(absolute_tolerance) or absolute_tolerance < 0:
        raise ComparisonError(
            "primary-axis geometry absolute tolerance must be finite and non-negative"
        )

    legacy_geometry = legacy_summary["structure"].get("geometry")
    julia_geometry = julia_plant.get("geometry")
    if not isinstance(legacy_geometry, dict):
        raise ComparisonError("legacy summary has no geometry object")
    if not isinstance(julia_geometry, dict):
        raise ComparisonError(
            "selected Julia plant has no geometry summary; generate the manifest "
            "with include_geometry=true"
        )
    legacy_rows = _primary_axis_row_map(
        legacy_geometry.get("primary_axis_internodes"),
        "legacy",
    )
    julia_rows = _primary_axis_row_map(
        julia_geometry.get("primary_axis_internodes"),
        "Julia",
    )
    legacy_indexes = set(legacy_rows)
    julia_indexes = set(julia_rows)
    common_indexes = sorted(legacy_indexes & julia_indexes)
    mismatches: list[dict[str, Any]] = []
    field_summaries: dict[str, Any] = {}
    metrics: list[dict[str, Any]] = [
        metric(
            "primary_axis_geometry.internode_count",
            len(legacy_rows),
            len(julia_rows),
        )
    ]
    for field in GEOMETRY_FIELDS:
        differences = [
            (
                axis_index,
                julia_rows[axis_index][field] - legacy_rows[axis_index][field],
            )
            for axis_index in common_indexes
        ]
        failing = [
            (axis_index, difference)
            for axis_index, difference in differences
            if abs(difference) > absolute_tolerance
        ]
        for axis_index, difference in failing:
            mismatches.append(
                {
                    "axis_internode_index": axis_index,
                    "field": field,
                    "legacy": legacy_rows[axis_index][field],
                    "julia": julia_rows[axis_index][field],
                    "difference": difference,
                    "absolute_difference": abs(difference),
                    "absolute_tolerance": absolute_tolerance,
                }
            )
        maximum = max(differences, key=lambda item: abs(item[1]), default=None)
        field_summary = {
            "compared_internodes": len(differences),
            "mismatch_count": len(failing),
            "maximum_absolute_difference": (
                0.0 if maximum is None else abs(maximum[1])
            ),
            "maximum_difference_axis_internode_index": (
                None if maximum is None else maximum[0]
            ),
            "equal": not failing,
        }
        field_summaries[field] = field_summary
        metrics.append(
            {
                "metric": f"primary_axis_geometry.{field}",
                "compared_internodes": field_summary["compared_internodes"],
                "mismatch_count": field_summary["mismatch_count"],
                "maximum_absolute_difference": field_summary[
                    "maximum_absolute_difference"
                ],
                "absolute_tolerance": absolute_tolerance,
                "equal": field_summary["equal"],
            }
        )

    unmatched_legacy = sorted(legacy_indexes - julia_indexes)
    unmatched_julia = sorted(julia_indexes - legacy_indexes)
    comparison = {
        "identity": (
            "the unique global-branching-order-0 axis; legacy E rows are assigned "
            "one-based indexes in source order and Julia's unindexed initialization "
            "internode is excluded"
        ),
        "absolute_tolerance": absolute_tolerance,
        "legacy_internode_count": len(legacy_rows),
        "julia_internode_count": len(julia_rows),
        "compared_internode_count": len(common_indexes),
        "unmatched_legacy_indexes": unmatched_legacy,
        "unmatched_julia_indexes": unmatched_julia,
        "fields": field_summaries,
        "mismatches": mismatches,
        "all_equal": (
            not unmatched_legacy
            and not unmatched_julia
            and all(summary["equal"] for summary in field_summaries.values())
        ),
    }
    return metrics, comparison


def _axis_path(row: dict[str, Any], context: str) -> tuple[int, ...]:
    raw_path = row.get("axis_path")
    if not isinstance(raw_path, list) or len(raw_path) % 2 != 0:
        raise ComparisonError(
            f"{context}.axis_path must be an even-length array of positive integers"
        )
    path: list[int] = []
    for position, value in enumerate(raw_path, start=1):
        if isinstance(value, bool) or not isinstance(value, int) or value < 1:
            raise ComparisonError(
                f"{context}.axis_path[{position}] must be a positive integer"
            )
        path.append(value)
    branching_order = integer_field(row, "branching_order", context)
    if branching_order != len(path) // 2:
        raise ComparisonError(
            f"{context}.branching_order does not match its botanical axis path"
        )
    if path:
        bearer_index = integer_field(
            row,
            "bearer_axis_internode_index",
            context,
        )
        bearer_child_index = integer_field(row, "bearer_child_index", context)
        if bearer_index != path[-2] or bearer_child_index != path[-1]:
            raise ComparisonError(
                f"{context} bearer fields do not match the final axis-path pair"
            )
    return tuple(path)


def _axis_internode_row_map(
    rows: Any,
    context: str,
) -> dict[int, dict[str, float]]:
    if not isinstance(rows, list):
        raise ComparisonError(f"{context} internodes must be an array")
    result: dict[int, dict[str, float]] = {}
    for row_number, row in enumerate(rows, start=1):
        if not isinstance(row, dict):
            raise ComparisonError(
                f"{context} internode row {row_number} must be an object"
            )
        axis_index = integer_field(
            row,
            "axis_internode_index",
            f"{context} internode row {row_number}",
        )
        if axis_index < 1:
            raise ComparisonError(
                f"{context} axis_internode_index must be positive"
            )
        if axis_index in result:
            raise ComparisonError(
                f"{context} contains axis internode index {axis_index} twice"
            )
        result[axis_index] = {
            field: numeric_field(
                row,
                field,
                f"{context} internode row {row_number}",
            )
            for field in GEOMETRY_FIELDS
        }
    expected = list(range(1, len(result) + 1))
    if sorted(result) != expected:
        raise ComparisonError(
            f"{context} internode indexes must form a contiguous one-based sequence"
        )
    return result


def _axis_geometry_map(
    rows: Any,
    context: str,
) -> dict[tuple[int, ...], dict[int, dict[str, float]]]:
    if not isinstance(rows, list):
        raise ComparisonError(f"{context} all-axis geometry rows must be an array")
    result: dict[tuple[int, ...], dict[int, dict[str, float]]] = {}
    for row_number, row in enumerate(rows, start=1):
        if not isinstance(row, dict):
            raise ComparisonError(
                f"{context} axis geometry row {row_number} must be an object"
            )
        row_context = f"{context} axis geometry row {row_number}"
        path = _axis_path(row, row_context)
        if path in result:
            raise ComparisonError(
                f"{context} all-axis geometry contains botanical path {list(path)} twice"
            )
        internodes = _axis_internode_row_map(row.get("internodes"), row_context)
        result[path] = internodes
    if () not in result:
        raise ComparisonError(f"{context} all-axis geometry has no primary axis")
    for path in result:
        if path and path[:-2] not in result:
            raise ComparisonError(
                f"{context} botanical axis path {list(path)} has no parent path"
            )
    return result


def lateral_axis_geometry_comparison(
    legacy_summary: dict[str, Any],
    julia_plant: dict[str, Any],
    absolute_tolerance: float,
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    if not math.isfinite(absolute_tolerance) or absolute_tolerance < 0:
        raise ComparisonError(
            "lateral-axis geometry absolute tolerance must be finite and non-negative"
        )

    legacy_geometry = legacy_summary["structure"].get("geometry")
    julia_geometry = julia_plant.get("geometry")
    if not isinstance(legacy_geometry, dict):
        raise ComparisonError("legacy summary has no geometry object")
    if not isinstance(julia_geometry, dict):
        raise ComparisonError(
            "selected Julia plant has no geometry summary; generate the manifest "
            "with include_geometry=true"
        )
    legacy_axes = _axis_geometry_map(
        legacy_geometry.get("axis_internodes"),
        "legacy",
    )
    julia_axes = _axis_geometry_map(
        julia_geometry.get("axis_internodes"),
        "Julia; generate the manifest with include_lateral_geometry=true if missing",
    )
    legacy_lateral = {path: rows for path, rows in legacy_axes.items() if path}
    julia_lateral = {path: rows for path, rows in julia_axes.items() if path}
    legacy_paths = set(legacy_lateral)
    julia_paths = set(julia_lateral)
    common_paths = sorted(legacy_paths & julia_paths)
    unmatched_legacy_paths = sorted(legacy_paths - julia_paths)
    unmatched_julia_paths = sorted(julia_paths - legacy_paths)

    unmatched_legacy_internodes: list[dict[str, Any]] = []
    unmatched_julia_internodes: list[dict[str, Any]] = []
    common_rows: list[tuple[tuple[int, ...], int]] = []
    for path in common_paths:
        legacy_indexes = set(legacy_lateral[path])
        julia_indexes = set(julia_lateral[path])
        common_rows.extend(
            (path, axis_index)
            for axis_index in sorted(legacy_indexes & julia_indexes)
        )
        unmatched_legacy_internodes.extend(
            {"axis_path": list(path), "axis_internode_index": axis_index}
            for axis_index in sorted(legacy_indexes - julia_indexes)
        )
        unmatched_julia_internodes.extend(
            {"axis_path": list(path), "axis_internode_index": axis_index}
            for axis_index in sorted(julia_indexes - legacy_indexes)
        )

    legacy_internode_count = sum(len(rows) for rows in legacy_lateral.values())
    julia_internode_count = sum(len(rows) for rows in julia_lateral.values())
    metrics: list[dict[str, Any]] = [
        metric(
            "lateral_axis_geometry.axis_count",
            len(legacy_lateral),
            len(julia_lateral),
        ),
        {
            "metric": "lateral_axis_geometry.axis_path_correspondence",
            "compared_axis_count": len(common_paths),
            "unmatched_legacy_axis_count": len(unmatched_legacy_paths),
            "unmatched_julia_axis_count": len(unmatched_julia_paths),
            "equal": not unmatched_legacy_paths and not unmatched_julia_paths,
        },
        metric(
            "lateral_axis_geometry.internode_count",
            legacy_internode_count,
            julia_internode_count,
        ),
        {
            "metric": "lateral_axis_geometry.internode_correspondence",
            "compared_internode_count": len(common_rows),
            "unmatched_legacy_internode_count": len(unmatched_legacy_internodes),
            "unmatched_julia_internode_count": len(unmatched_julia_internodes),
            "equal": (
                not unmatched_legacy_internodes
                and not unmatched_julia_internodes
            ),
        },
    ]
    mismatches: list[dict[str, Any]] = []
    field_summaries: dict[str, Any] = {}
    for field in GEOMETRY_FIELDS:
        differences = [
            (
                path,
                axis_index,
                julia_lateral[path][axis_index][field]
                - legacy_lateral[path][axis_index][field],
            )
            for path, axis_index in common_rows
        ]
        failing = [
            item for item in differences if abs(item[2]) > absolute_tolerance
        ]
        for path, axis_index, difference in failing:
            mismatches.append(
                {
                    "axis_path": list(path),
                    "axis_internode_index": axis_index,
                    "field": field,
                    "legacy": legacy_lateral[path][axis_index][field],
                    "julia": julia_lateral[path][axis_index][field],
                    "difference": difference,
                    "absolute_difference": abs(difference),
                    "absolute_tolerance": absolute_tolerance,
                }
            )
        maximum = max(differences, key=lambda item: abs(item[2]), default=None)
        field_summary = {
            "compared_internodes": len(differences),
            "mismatch_count": len(failing),
            "maximum_absolute_difference": (
                0.0 if maximum is None else abs(maximum[2])
            ),
            "maximum_difference_axis_path": (
                None if maximum is None else list(maximum[0])
            ),
            "maximum_difference_axis_internode_index": (
                None if maximum is None else maximum[1]
            ),
            "equal": not failing,
        }
        field_summaries[field] = field_summary
        metrics.append(
            {
                "metric": f"lateral_axis_geometry.{field}",
                "compared_internodes": field_summary["compared_internodes"],
                "mismatch_count": field_summary["mismatch_count"],
                "maximum_absolute_difference": field_summary[
                    "maximum_absolute_difference"
                ],
                "absolute_tolerance": absolute_tolerance,
                "equal": field_summary["equal"],
            }
        )

    comparison = {
        "identity": (
            "recursive pairs of bearer-axis E index and source-order child rank "
            "among legacy-visible axes at that bearer; Julia ranks the same siblings "
            "by their MTG child index and excludes nature-2 and undeveloped axes"
        ),
        "absolute_tolerance": absolute_tolerance,
        "legacy_axis_count": len(legacy_lateral),
        "julia_axis_count": len(julia_lateral),
        "compared_axis_count": len(common_paths),
        "unmatched_legacy_axis_paths": [list(path) for path in unmatched_legacy_paths],
        "unmatched_julia_axis_paths": [list(path) for path in unmatched_julia_paths],
        "legacy_internode_count": legacy_internode_count,
        "julia_internode_count": julia_internode_count,
        "compared_internode_count": len(common_rows),
        "unmatched_legacy_internodes": unmatched_legacy_internodes,
        "unmatched_julia_internodes": unmatched_julia_internodes,
        "fields": field_summaries,
        "mismatches": mismatches,
        "all_equal": (
            not unmatched_legacy_paths
            and not unmatched_julia_paths
            and not unmatched_legacy_internodes
            and not unmatched_julia_internodes
            and all(summary["equal"] for summary in field_summaries.values())
        ),
    }
    return metrics, comparison


def _branch_order_map(rows: Any, context: str) -> dict[int, dict[str, Any]]:
    if not isinstance(rows, list):
        raise ComparisonError(f"{context} branching-order summary must be an array")
    result: dict[int, dict[str, Any]] = {}
    for row_index, row in enumerate(rows, start=1):
        if not isinstance(row, dict):
            raise ComparisonError(f"{context} branching-order row {row_index} must be an object")
        order = integer_field(row, "branching_order", f"{context} branching-order row")
        if order in result:
            raise ComparisonError(f"{context} branching-order summary contains order {order} twice")
        result[order] = row
    return result


def branch_order_metrics(
    legacy_rows: list[dict[str, Any]],
    julia_rows: list[dict[str, Any]],
    *,
    compare_axis_states: bool = True,
) -> list[dict[str, Any]]:
    legacy_by_order = _branch_order_map(legacy_rows, "legacy")
    julia_by_order = _branch_order_map(julia_rows, "Julia")
    metrics: list[dict[str, Any]] = []
    for order in sorted(set(legacy_by_order) | set(julia_by_order)):
        legacy_row = legacy_by_order.get(order)
        julia_row = julia_by_order.get(order)
        legacy_symbols = {} if legacy_row is None else legacy_row.get("symbol_counts")
        legacy_states = {} if legacy_row is None else legacy_row.get("axis_death_counts")
        if not isinstance(legacy_symbols, dict) or not isinstance(legacy_states, dict):
            raise ComparisonError(
                f"legacy branching-order row {order} requires symbol and axis-state counts"
            )

        for metric_name, legacy_symbol in BRANCH_ORDER_COUNT_FIELDS.items():
            legacy_value = (
                0
                if legacy_row is None or legacy_symbol not in legacy_symbols
                else integer_field(
                    legacy_symbols,
                    legacy_symbol,
                    f"legacy branching order {order} symbol_counts",
                )
            )
            julia_value = (
                0
                if julia_row is None
                else integer_field(
                    julia_row,
                    metric_name,
                    f"Julia branching order {order}",
                )
            )
            metrics.append(
                metric(
                    f"branching_order.{order}.{metric_name}",
                    legacy_value,
                    julia_value,
                )
            )

        if not compare_axis_states:
            continue

        for julia_name, legacy_state in LEGACY_AXIS_STATES.items():
            legacy_value = (
                integer_field(
                    legacy_states,
                    legacy_state,
                    f"legacy branching order {order} axis_death_counts",
                )
                if legacy_state in legacy_states
                else 0
            )
            julia_value = (
                0
                if julia_row is None
                else integer_field(
                    julia_row,
                    julia_name,
                    f"Julia branching order {order}",
                )
            )
            metrics.append(
                metric(
                    f"branching_order.{order}.{julia_name}",
                    legacy_value,
                    julia_value,
                )
            )

        known_legacy_states = set(LEGACY_AXIS_STATES.values())
        legacy_unclassified = sum(
            integer_field(
                legacy_states,
                key,
                f"legacy branching order {order} axis_death_counts",
            )
            for key in legacy_states
            if key not in known_legacy_states
        )
        julia_unclassified = (
            0
            if julia_row is None
            else integer_field(
                julia_row,
                "pruned_axis_count",
                f"Julia branching order {order}",
            )
            + integer_field(
                julia_row,
                "other_axis_state_count",
                f"Julia branching order {order}",
            )
        )
        metrics.append(
            metric(
                f"branching_order.{order}.unclassified_axis_state_count",
                legacy_unclassified,
                julia_unclassified,
            )
        )
    return metrics


def validate_branch_order_totals(
    order_metrics: list[dict[str, Any]],
    global_metrics: list[dict[str, Any]],
    *,
    compare_axis_states: bool = True,
) -> None:
    global_by_name = {item["metric"]: item for item in global_metrics}
    names = tuple(BRANCH_ORDER_COUNT_FIELDS)
    if compare_axis_states:
        names += AXIS_STATE_METRICS
    for name in names:
        global_metric = global_by_name[name]
        rows = [
            item for item in order_metrics
            if item["metric"].endswith(f".{name}")
        ]
        for side in ("legacy", "julia"):
            order_total = sum(item[side] for item in rows)
            if order_total != global_metric[side]:
                raise ComparisonError(
                    f"{side} branching-order {name} total {order_total} does not "
                    f"match global value {global_metric[side]}"
                )


def _physiological_age_map(rows: Any, context: str) -> dict[float, int]:
    if not isinstance(rows, list):
        raise ComparisonError(f"{context} physiological-age summary must be an array")
    result: dict[float, int] = {}
    for row_index, row in enumerate(rows, start=1):
        if not isinstance(row, dict):
            raise ComparisonError(
                f"{context} physiological-age row {row_index} must be an object"
            )
        age = numeric_field(
            row,
            "physiological_age",
            f"{context} physiological-age row {row_index}",
        )
        if age < 1:
            raise ComparisonError(
                f"{context} physiological age must be at least one"
            )
        if age in result:
            raise ComparisonError(
                f"{context} physiological-age summary contains age {age} twice"
            )
        result[age] = integer_field(
            row,
            "axis_count",
            f"{context} physiological-age row {row_index}",
        )
    return result


def _canonical_age(age: float) -> str:
    return str(int(age)) if age.is_integer() else format(age, ".12g")


def physiological_age_metrics(
    legacy_structure: dict[str, Any],
    julia_plant: dict[str, Any],
    global_metrics: list[dict[str, Any]],
) -> tuple[list[dict[str, Any]], str, dict[str, Any] | None]:
    legacy_rows = legacy_structure.get("physiological_ages")
    julia_rows = julia_plant.get("legacy_mtg_physiological_ages")
    capture = legacy_structure.get("physiological_age_capture")
    if not isinstance(julia_rows, list):
        return [], "not available", None
    julia = _physiological_age_map(julia_rows, "Julia")
    global_axis = next(item for item in global_metrics if item["metric"] == "axis_count")
    if sum(julia.values()) != global_axis["julia"]:
        raise ComparisonError(
            "Julia physiological-age rows do not match global axis_count"
        )
    contract = julia_plant.get("legacy_mtg_observation_contract", {})
    if contract.get("physiological_age") == "axis_initial_age_not_archived_first_exported_growth_unit_age":
        return [], "not available", {
            "reason": "axis initial age and the first exported own growth-unit age are different observables",
            "julia_value_definition": contract["physiological_age"],
            "legacy_value_definition": capture.get("value_definition") if isinstance(capture, dict) else None,
        }
    if (
        not isinstance(legacy_rows, list)
        or not isinstance(capture, dict)
        or capture.get("status") not in {"complete", "partial"}
    ):
        return [], "not available", None

    legacy = _physiological_age_map(legacy_rows, "legacy")
    observed = integer_field(
        capture,
        "observed_axis_count",
        "legacy physiological_age_capture",
    )
    unobserved = integer_field(
        capture,
        "unobserved_axis_count",
        "legacy physiological_age_capture",
    )
    if sum(legacy.values()) != observed:
        raise ComparisonError(
            "legacy physiological-age rows do not match observed_axis_count"
        )
    if observed + unobserved != global_axis["legacy"]:
        raise ComparisonError(
            "legacy physiological-age observed and unobserved counts do not match "
            "global axis_count"
        )
    if capture["status"] == "complete" and unobserved != 0:
        raise ComparisonError(
            "complete legacy physiological-age capture cannot have unobserved axes"
        )
    if capture["status"] == "partial" and unobserved == 0:
        raise ComparisonError(
            "partial legacy physiological-age capture must have unobserved axes"
        )

    ages = set(legacy)
    if capture["status"] == "complete":
        ages.update(julia)
    metrics = [
        metric(
            f"physiological_age.{_canonical_age(age)}.axis_count",
            legacy.get(age, 0),
            julia.get(age, 0),
        )
        for age in sorted(ages)
    ]
    details = {
        "status": capture["status"],
        "legacy_observed_axis_count": observed,
        "legacy_unobserved_axis_count": unobserved,
        "julia_observed_axis_count": sum(julia.values()),
        "compared_physiological_ages": [_canonical_age(age) for age in sorted(ages)],
        "julia_ages_not_asserted_from_partial_legacy_capture": (
            []
            if capture["status"] == "complete"
            else [
                _canonical_age(age)
                for age in sorted(set(julia) - set(legacy))
            ]
        ),
    }
    return metrics, capture["status"], details


def _branch_type_map(rows: Any, context: str) -> dict[str, int]:
    if not isinstance(rows, list):
        raise ComparisonError(f"{context} branch-type summary must be an array")
    result: dict[str, int] = {}
    for row_index, row in enumerate(rows, start=1):
        if not isinstance(row, dict):
            raise ComparisonError(
                f"{context} branch-type row {row_index} must be an object"
            )
        branch_type = row.get("branch_type")
        if (
            not isinstance(branch_type, str)
            or BRANCH_TYPE_LABEL.fullmatch(branch_type) is None
        ):
            raise ComparisonError(
                f"{context} branch_type must match [a-z][a-z0-9_]*"
            )
        if branch_type in result:
            raise ComparisonError(
                f"{context} branch-type summary contains {branch_type!r} twice"
            )
        result[branch_type] = integer_field(
            row,
            "axis_count",
            f"{context} branch-type row {row_index}",
        )
    return result


def branch_type_metrics(
    legacy_structure: dict[str, Any],
    julia_plant: dict[str, Any],
    global_metrics: list[dict[str, Any]],
) -> tuple[list[dict[str, Any]], str]:
    legacy_rows = legacy_structure.get("branch_types")
    julia_rows = julia_plant.get("legacy_mtg_branch_types")
    capture = legacy_structure.get("branch_type_capture")
    if not isinstance(julia_rows, list):
        return [], "not available"
    julia = _branch_type_map(julia_rows, "Julia")
    global_axis = next(item for item in global_metrics if item["metric"] == "axis_count")
    if sum(julia.values()) != global_axis["julia"]:
        raise ComparisonError("Julia branch-type rows do not match global axis_count")
    if (
        not isinstance(legacy_rows, list)
        or not isinstance(capture, dict)
        or capture.get("status") != "complete"
    ):
        return [], "not available"
    legacy = _branch_type_map(legacy_rows, "legacy")
    if sum(legacy.values()) != global_axis["legacy"]:
        raise ComparisonError("legacy branch-type rows do not match global axis_count")
    metrics = [
        metric(
            f"branch_type.{branch_type}.axis_count",
            legacy.get(branch_type, 0),
            julia.get(branch_type, 0),
        )
        for branch_type in sorted(set(legacy) | set(julia))
    ]
    return metrics, "included"


def _bearer_rank_map(rows: Any, context: str) -> dict[int, int]:
    if not isinstance(rows, list):
        raise ComparisonError(f"{context} bearer-rank summary must be an array")
    result: dict[int, int] = {}
    for row_index, row in enumerate(rows, start=1):
        if not isinstance(row, dict):
            raise ComparisonError(
                f"{context} bearer-rank row {row_index} must be an object"
            )
        rank = integer_field(
            row,
            "bearer_axis_internode_index",
            f"{context} bearer-rank row {row_index}",
        )
        if rank < 1:
            raise ComparisonError(f"{context} bearer rank must be positive")
        if rank in result:
            raise ComparisonError(
                f"{context} bearer-rank summary contains rank {rank} twice"
            )
        result[rank] = integer_field(
            row,
            "axis_count",
            f"{context} bearer-rank row {row_index}",
        )
    return result


def bearer_rank_metrics(
    legacy_structure: dict[str, Any],
    julia_plant: dict[str, Any],
    global_metrics: list[dict[str, Any]],
) -> tuple[list[dict[str, Any]], str]:
    legacy_rows = legacy_structure.get("bearer_ranks")
    julia_rows = julia_plant.get("legacy_mtg_bearer_ranks")
    if not isinstance(legacy_rows, list) or not isinstance(julia_rows, list):
        return [], "not available"

    legacy = _bearer_rank_map(legacy_rows, "legacy")
    julia = _bearer_rank_map(julia_rows, "Julia")
    global_axis = next(item for item in global_metrics if item["metric"] == "axis_count")
    for side, rows in (("legacy", legacy), ("julia", julia)):
        axis_count = global_axis[side]
        if axis_count < 1:
            raise ComparisonError(
                f"{side} bearer-rank comparison requires one primary axis"
            )
        if sum(rows.values()) != axis_count - 1:
            raise ComparisonError(
                f"{side} bearer-rank rows do not match global lateral axis_count"
            )
    metrics = [
        metric(
            f"bearer_rank.{rank}.axis_count",
            legacy.get(rank, 0),
            julia.get(rank, 0),
        )
        for rank in sorted(set(legacy) | set(julia))
    ]
    return metrics, "included"


def compare_structures(
    legacy_summary: dict[str, Any],
    julia_manifest: dict[str, Any],
    plant_index: int | None = None,
    geometry_absolute_tolerance: float | None = None,
    primary_axis_geometry_absolute_tolerance: float | None = None,
    lateral_axis_geometry_absolute_tolerance: float | None = None,
    *,
    axis_state_contract: str = "historical_012",
) -> dict[str, Any]:
    if axis_state_contract not in AXIS_STATE_CONTRACTS:
        raise ComparisonError("axis_state_contract must be historical_012 or raw_only")
    compare_axis_states = axis_state_contract == "historical_012"
    legacy_summary = validate_legacy_schema_version(legacy_summary)
    julia_manifest = validate_julia_schema_version(julia_manifest)
    structure = legacy_summary["structure"]
    symbol_counts = structure.get("symbol_counts")
    death_counts = structure.get("axis_death_counts")
    if not isinstance(symbol_counts, dict) or not isinstance(death_counts, dict):
        raise ComparisonError("legacy summary lacks symbol or axis-state counts")

    plant = select_plant(julia_manifest, plant_index)
    julia_summary = plant.get("summary")
    if not isinstance(julia_summary, dict):
        raise ComparisonError("selected Julia plant has no summary table")
    export_levels = julia_export_projection(plant, julia_summary)
    uses_export_projection = export_levels is not None

    metrics: list[dict[str, Any]] = []
    legacy_plant_count = integer_field(symbol_counts, "P", "legacy symbol_counts")
    metrics.append(metric("plant_count", legacy_plant_count, 1))
    legacy_mtg_fields = tuple(
        legacy_mtg_name for _, legacy_mtg_name, _, _ in COUNT_FIELDS.values()
    )
    uses_legacy_mtg_counts = all(
        field in julia_summary for field in legacy_mtg_fields
    )
    developed_fields = tuple(
        developed_name
        for _, _, developed_name, _ in COUNT_FIELDS.values()
        if developed_name != "axis_count"
    )
    uses_developed_counts = all(field in julia_summary for field in developed_fields)
    for metric_name, (
        legacy_symbol,
        legacy_mtg_name,
        developed_name,
        total_name,
    ) in COUNT_FIELDS.items():
        if uses_export_projection:
            julia_field = {
                "growth_unit_count": "legacy_mtg_export_growth_unit_count",
                "zone_count": "legacy_mtg_export_zone_count",
            }.get(metric_name, legacy_mtg_name)
        elif uses_legacy_mtg_counts:
            julia_field = legacy_mtg_name
        elif uses_developed_counts:
            julia_field = developed_name
        else:
            julia_field = total_name
        metrics.append(
            metric(
                metric_name,
                integer_field(symbol_counts, legacy_symbol, "legacy symbol_counts"),
                integer_field(julia_summary, julia_field, "Julia summary"),
            )
        )
    if uses_export_projection:
        # All summary versions count every raw symbol globally. An absent C
        # key means no exported C rows, not absence of logical growth cycles.
        legacy_cycles = integer_field(symbol_counts, "C", "legacy symbol_counts") if "C" in symbol_counts else 0
        metrics.append(metric(
            "growth_cycle_count",
            legacy_cycles,
            integer_field(julia_summary, "legacy_mtg_export_growth_cycle_count", "Julia summary"),
        ))
    if compare_axis_states:
        uses_legacy_mtg_states = uses_legacy_mtg_counts and all(
            f"legacy_mtg_{name}" in julia_summary for name in LEGACY_AXIS_STATES
        )
        for julia_name, legacy_state in LEGACY_AXIS_STATES.items():
            julia_field = f"legacy_mtg_{julia_name}" if uses_legacy_mtg_states else julia_name
            metrics.append(
                metric(
                    julia_name,
                    integer_field(death_counts, legacy_state, "legacy axis_death_counts")
                    if legacy_state in death_counts
                    else 0,
                    integer_field(julia_summary, julia_field, "Julia summary"),
                )
            )

        known_legacy_states = set(LEGACY_AXIS_STATES.values())
        legacy_unclassified = sum(
            integer_field(death_counts, key, "legacy axis_death_counts")
            for key in death_counts
            if key not in known_legacy_states
        )
        state_prefix = "legacy_mtg_" if uses_legacy_mtg_states else ""
        julia_unclassified = integer_field(
            julia_summary,
            f"{state_prefix}pruned_axis_count",
            "Julia summary",
        ) + integer_field(
            julia_summary,
            f"{state_prefix}other_axis_state_count",
            "Julia summary",
        )
        metrics.append(
            metric("unclassified_axis_state_count", legacy_unclassified, julia_unclassified)
        )

    if geometry_absolute_tolerance is not None:
        metrics.extend(
            geometry_metrics(
                legacy_summary,
                plant,
                geometry_absolute_tolerance,
            )
        )

    primary_axis_geometry = None
    if primary_axis_geometry_absolute_tolerance is not None:
        primary_metrics, primary_axis_geometry = primary_axis_geometry_comparison(
            legacy_summary,
            plant,
            primary_axis_geometry_absolute_tolerance,
        )
        metrics.extend(primary_metrics)

    lateral_axis_geometry = None
    if lateral_axis_geometry_absolute_tolerance is not None:
        lateral_metrics, lateral_axis_geometry = lateral_axis_geometry_comparison(
            legacy_summary,
            plant,
            lateral_axis_geometry_absolute_tolerance,
        )
        metrics.extend(lateral_metrics)

    legacy_branch_orders = structure.get("branching_orders")
    julia_branch_orders = plant.get(
        "legacy_mtg_export_branch_orders" if uses_export_projection else "legacy_mtg_branch_orders"
    )
    branching_order_available = (
        isinstance(legacy_branch_orders, list)
        and isinstance(julia_branch_orders, list)
    )
    if branching_order_available:
        order_metrics = branch_order_metrics(
            legacy_branch_orders, julia_branch_orders,
            compare_axis_states=compare_axis_states,
        )
        validate_branch_order_totals(
            order_metrics, metrics, compare_axis_states=compare_axis_states,
        )
        metrics.extend(order_metrics)

    age_metrics, physiological_age_comparison, physiological_age_details = (
        physiological_age_metrics(structure, plant, metrics)
    )
    metrics.extend(age_metrics)
    type_metrics, branch_type_comparison = branch_type_metrics(
        structure,
        plant,
        metrics,
    )
    metrics.extend(type_metrics)
    rank_metrics, bearer_rank_comparison = bearer_rank_metrics(
        structure,
        plant,
        metrics,
    )
    metrics.extend(rank_metrics)

    excluded = [
        "public stage, development time, and STEP interpretation",
        "exact event and random-draw parity",
        (
            "annual shoots, test sites, and buds absent from the legacy MTG scale set"
            if uses_export_projection else
            "growth cycles, annual shoots, test sites, and buds absent from the legacy MTG scale set"
        ),
    ]
    if uses_export_projection:
        excluded.append(
            "growth cycles by branching order: legacy summaries do not capture C strata; "
            "Julia projected cycle counts are validated internally only"
        )
    if not compare_axis_states:
        excluded.append(
            "global and branching-order semantic axis states: raw DEATH codes "
            "have no verified mapping to active, ended, dead, or other states"
        )
    if geometry_absolute_tolerance is None:
        excluded.append("whole-plant geometry-envelope comparison")
    if primary_axis_geometry_absolute_tolerance is None:
        excluded.append("primary-axis per-internode coordinate pairing")
    if lateral_axis_geometry_absolute_tolerance is None:
        excluded.append("lateral-axis per-internode coordinate pairing")
    excluded.append("mesh comparison")
    if not branching_order_available:
        excluded.append(
            "branching-order stratification unavailable in one or both inputs"
        )
    if physiological_age_comparison == "not available":
        excluded.append(
            "physiological-age stratification unavailable in one or both inputs"
        )
    elif physiological_age_comparison == "partial":
        excluded.append(
            "physiological ages of legacy MTG axes whose OPF branch has no own "
            "growth-unit phyAge"
        )
    if branch_type_comparison == "not available":
        excluded.append(
            "branch-type stratification unavailable because the raw legacy MTG/OPF "
            "does not expose ramification mechanism"
        )
    if bearer_rank_comparison == "not available":
        excluded.append(
            "local bearer-rank stratification unavailable in one or both inputs"
        )

    result = {
        "schema_version": SCHEMA_VERSION,
        "legacy": {
            "source": legacy_summary.get("source"),
            "companion_opf": legacy_summary.get("companion_opf"),
            "legacy_run": legacy_summary.get("legacy_run"),
            "structural_sha256": legacy_summary.get("structural_sha256"),
            "axis_death_counts": raw_axis_death_counts(
                death_counts, "legacy axis_death_counts",
            ),
            "branching_order_axis_death_counts": [
                {
                    "branching_order": order,
                    "axis_death_counts": raw_axis_death_counts(
                        row.get("axis_death_counts"),
                        f"legacy branching order {order} axis_death_counts",
                    ),
                }
                for order, row in sorted(
                    _branch_order_map(legacy_branch_orders, "legacy").items()
                    if isinstance(legacy_branch_orders, list) else []
                )
            ],
        },
        "julia": {
            "legacy_mtg_observation_contract": plant.get("legacy_mtg_observation_contract"),
            "plant_id": plant.get("plant_id"),
            "plant_index": plant.get("plant_index"),
            "random_seed": plant.get("random_seed"),
            "parameters": plant.get("parameters"),
            "hierarchy_count_basis": (
                "own realized developed Internodes; nature-2 axis subtrees, "
                "axes without own realized Internodes, and the initialized "
                "scaffold are excluded; GU/Zone counts are own realized "
                "container candidates before global writer-level compression"
                if uses_legacy_mtg_counts
                and isinstance(plant.get("legacy_mtg_observation_contract"), dict)
                and plant["legacy_mtg_observation_contract"].get("element_count")
                == "own_realized_developed_internodes"
                else (
                "nodes visible in legacy OutputMtgAmapsim; nature-2 axes, axes "
                "without a developed test position, their descendants, and "
                "the initialized scaffold are excluded; legacy E elements "
                "represent test positions, including unrealized internodes"
                if uses_legacy_mtg_counts
                else (
                    "developed hierarchy nodes when provided; initialized scaffold excluded"
                    if uses_developed_counts
                    else "total hierarchy nodes; manifest has no complete developed-count set"
                )
                )
            ),
        },
        "metrics": metrics,
        "all_equal": all(item["equal"] for item in metrics),
        "axis_state_contract": axis_state_contract,
        "axis_state_comparison": "included" if compare_axis_states else "not available",
        "axis_state_semantics_verified": False,
        "axis_state_assumption": (
            HISTORICAL_AXIS_STATE_ASSUMPTION if compare_axis_states else None
        ),
        "branching_order_comparison": (
            "included" if branching_order_available else "not available"
        ),
        "physiological_age_comparison": physiological_age_comparison,
        "branch_type_comparison": branch_type_comparison,
        "bearer_rank_comparison": bearer_rank_comparison,
        "excluded": excluded,
    }
    if physiological_age_details is not None:
        result["physiological_age_capture"] = physiological_age_details
    if isinstance(structure.get("branch_type_capture"), dict):
        result["legacy_branch_type_capture"] = structure["branch_type_capture"]
    if geometry_absolute_tolerance is not None:
        result["geometry_absolute_tolerance"] = geometry_absolute_tolerance
        result["julia"]["geometry_basis"] = (
            "geometry.legacy_mtg" if "legacy_mtg" in plant["geometry"] else "geometry"
        )
    if primary_axis_geometry is not None:
        result["primary_axis_geometry"] = primary_axis_geometry
    if lateral_axis_geometry is not None:
        result["lateral_axis_geometry"] = lateral_axis_geometry
    if uses_export_projection:
        result["julia"]["legacy_mtg_export_levels"] = export_levels
        result["julia"]["hierarchy_count_basis"] = (
            "raw exported rows under the explicit unsimplified global maximum "
            "of direct child counts before visibility filtering; suppressed "
            "intermediate levels contribute zero exported rows, not zero logical containers"
        )
        result["growth_cycle_comparison"] = "included"
        result["branching_order_growth_cycle_comparison"] = "not available"
    return result


def write_comparison(result: dict[str, Any], output: Path, inputs: tuple[Path, Path]) -> None:
    destination = output.resolve()
    if destination in {path.resolve() for path in inputs}:
        raise ComparisonError("comparison output must not replace an input")
    if destination.exists():
        raise ComparisonError(f"comparison output already exists: {destination}")
    if not destination.parent.is_dir():
        raise ComparisonError(f"comparison output directory does not exist: {destination.parent}")
    temporary = destination.with_suffix(destination.suffix + ".tmp")
    temporary.write_text(
        json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    temporary.replace(destination)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("legacy_summary", type=Path)
    parser.add_argument("julia_manifest", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--plant-index", type=int)
    parser.add_argument(
        "--axis-state-contract",
        choices=AXIS_STATE_CONTRACTS,
        default="historical_012",
        help=(
            "historical_012 preserves the unverified historical DEATH mapping "
            "(default); raw_only retains codes without comparing semantic axis states"
        ),
    )
    parser.add_argument(
        "--geometry-absolute-tolerance",
        type=float,
        help=(
            "also compare legacy E-row tip-coordinate and top-diameter ranges "
            "against an include_geometry=true Julia manifest"
        ),
    )
    parser.add_argument(
        "--primary-axis-geometry-absolute-tolerance",
        type=float,
        help=(
            "pair developed primary-axis internodes by one-based axis index and "
            "compare every legacy E-row tip coordinate and top diameter against "
            "an include_geometry=true Julia manifest"
        ),
    )
    parser.add_argument(
        "--lateral-axis-geometry-absolute-tolerance",
        type=float,
        help=(
            "pair every legacy-visible lateral axis by its recursive botanical "
            "bearer path, pair its developed internodes by one-based axis index, "
            "and compare every tip coordinate and top diameter against a Julia "
            "manifest written with include_geometry=true and "
            "include_lateral_geometry=true"
        ),
    )
    args = parser.parse_args()

    try:
        legacy_path = args.legacy_summary.resolve(strict=True)
        julia_path = args.julia_manifest.resolve(strict=True)
        legacy = load_legacy_summary(legacy_path)
        julia = load_julia_manifest(julia_path)
        result = compare_structures(
            legacy,
            julia,
            args.plant_index,
            args.geometry_absolute_tolerance,
            args.primary_axis_geometry_absolute_tolerance,
            args.lateral_axis_geometry_absolute_tolerance,
            axis_state_contract=args.axis_state_contract,
        )
        result["legacy_summary_sha256"] = sha256_file(legacy_path)
        result["julia_manifest_sha256"] = sha256_file(julia_path)
        write_comparison(result, args.output, (legacy_path, julia_path))
    except (OSError, ComparisonError) as error:
        parser.error(str(error))
    return 0 if result["all_equal"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
