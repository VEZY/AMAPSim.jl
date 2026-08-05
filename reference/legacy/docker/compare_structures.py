#!/usr/bin/env python3
"""Compare common botanical counts in legacy and Julia AMAPSim summaries."""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import tomllib
from pathlib import Path
from typing import Any


SCHEMA_VERSION = 1
COUNT_FIELDS = {
    "axis_count": "B",
    "growth_unit_count": "U",
    "zone_count": "Z",
    "internode_count": "E",
}
LEGACY_AXIS_STATES = {
    "active_axis_count": "0",
    "ended_axis_count": "1",
    "dead_axis_count": "2",
}
GEOMETRY_FIELDS = ("XX", "YY", "ZZ", "Dia")


class ComparisonError(RuntimeError):
    pass


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def load_legacy_summary(path: Path) -> dict[str, Any]:
    try:
        summary = json.loads(path.read_text(encoding="utf-8"))
    except (json.JSONDecodeError, UnicodeError) as error:
        raise ComparisonError(f"invalid legacy summary JSON: {path}") from error
    if summary.get("schema_version") != 1:
        raise ComparisonError("unsupported legacy summary schema_version")
    structure = summary.get("structure")
    if not isinstance(structure, dict):
        raise ComparisonError("legacy summary has no structure object")
    return summary


def load_julia_manifest(path: Path) -> dict[str, Any]:
    try:
        with path.open("rb") as stream:
            manifest = tomllib.load(stream)
    except tomllib.TOMLDecodeError as error:
        raise ComparisonError(f"invalid Julia run manifest TOML: {path}") from error
    if manifest.get("schema_version") != 1 or manifest.get("generator") != "AMAPSim.jl":
        raise ComparisonError("input is not an AMAPSim.jl schema-version-1 run manifest")
    plants = manifest.get("plants")
    if not isinstance(plants, list) or not plants:
        raise ComparisonError("Julia run manifest has no plants")
    return manifest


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


def compare_structures(
    legacy_summary: dict[str, Any],
    julia_manifest: dict[str, Any],
    plant_index: int | None = None,
    geometry_absolute_tolerance: float | None = None,
) -> dict[str, Any]:
    structure = legacy_summary["structure"]
    symbol_counts = structure.get("symbol_counts")
    death_counts = structure.get("axis_death_counts")
    if not isinstance(symbol_counts, dict) or not isinstance(death_counts, dict):
        raise ComparisonError("legacy summary lacks symbol or axis-state counts")

    plant = select_plant(julia_manifest, plant_index)
    julia_summary = plant.get("summary")
    if not isinstance(julia_summary, dict):
        raise ComparisonError("selected Julia plant has no summary table")

    metrics: list[dict[str, Any]] = []
    legacy_plant_count = integer_field(symbol_counts, "P", "legacy symbol_counts")
    metrics.append(metric("plant_count", legacy_plant_count, 1))
    for julia_name, legacy_symbol in COUNT_FIELDS.items():
        metrics.append(
            metric(
                julia_name,
                integer_field(symbol_counts, legacy_symbol, "legacy symbol_counts"),
                integer_field(julia_summary, julia_name, "Julia summary"),
            )
        )
    for julia_name, legacy_state in LEGACY_AXIS_STATES.items():
        metrics.append(
            metric(
                julia_name,
                integer_field(death_counts, legacy_state, "legacy axis_death_counts")
                if legacy_state in death_counts
                else 0,
                integer_field(julia_summary, julia_name, "Julia summary"),
            )
        )

    known_legacy_states = set(LEGACY_AXIS_STATES.values())
    legacy_unclassified = sum(
        integer_field(death_counts, key, "legacy axis_death_counts")
        for key in death_counts
        if key not in known_legacy_states
    )
    julia_unclassified = integer_field(
        julia_summary,
        "pruned_axis_count",
        "Julia summary",
    ) + integer_field(julia_summary, "other_axis_state_count", "Julia summary")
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

    excluded = [
        "public stage, development time, and STEP interpretation",
        "exact event and random-draw parity",
        "growth cycles, annual shoots, test sites, and buds absent from the legacy MTG scale set",
    ]
    if geometry_absolute_tolerance is None:
        excluded.append("geometry envelopes and mesh or coordinate-level comparison")
    else:
        excluded.append("per-internode coordinate pairing and mesh comparison")

    result = {
        "schema_version": SCHEMA_VERSION,
        "legacy": {
            "source": legacy_summary.get("source"),
            "legacy_run": legacy_summary.get("legacy_run"),
            "structural_sha256": legacy_summary.get("structural_sha256"),
        },
        "julia": {
            "plant_id": plant.get("plant_id"),
            "plant_index": plant.get("plant_index"),
            "random_seed": plant.get("random_seed"),
            "parameters": plant.get("parameters"),
        },
        "metrics": metrics,
        "all_equal": all(item["equal"] for item in metrics),
        "excluded": excluded,
    }
    if geometry_absolute_tolerance is not None:
        result["geometry_absolute_tolerance"] = geometry_absolute_tolerance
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
        "--geometry-absolute-tolerance",
        type=float,
        help=(
            "also compare legacy E-row tip-coordinate and top-diameter ranges "
            "against an include_geometry=true Julia manifest"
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
        )
        result["legacy_summary_sha256"] = sha256_file(legacy_path)
        result["julia_manifest_sha256"] = sha256_file(julia_path)
        write_comparison(result, args.output, (legacy_path, julia_path))
    except (OSError, ComparisonError) as error:
        parser.error(str(error))
    return 0 if result["all_equal"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
