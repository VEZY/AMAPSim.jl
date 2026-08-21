#!/usr/bin/env python3
"""Compare a materialized legacy OPF mesh summary with a Julia run manifest."""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import tomllib
from pathlib import Path
from typing import Any


SCHEMA_VERSION = 1
COUNT_FIELDS = (
    "geometry_count",
    "materialized_vertex_count",
    "materialized_triangle_count",
)
COORDINATE_FIELDS = ("XX", "YY", "ZZ")


class ComparisonError(RuntimeError):
    pass


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def nonnegative_integer(mapping: dict[str, Any], key: str, context: str) -> int:
    value = mapping.get(key)
    if isinstance(value, bool) or not isinstance(value, int) or value < 0:
        raise ComparisonError(f"{context}.{key} must be a non-negative integer")
    return value


def finite_number(mapping: dict[str, Any], key: str, context: str) -> float:
    value = mapping.get(key)
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ComparisonError(f"{context}.{key} must be numeric")
    number = float(value)
    if not math.isfinite(number):
        raise ComparisonError(f"{context}.{key} must be finite")
    return number


def validate_mesh_summary(summary: Any, context: str) -> dict[str, Any]:
    if not isinstance(summary, dict):
        raise ComparisonError(f"{context} mesh summary must be an object")
    if summary.get("schema_version") != 1:
        raise ComparisonError(f"{context} mesh summary has unsupported schema_version")
    coordinate_unit = summary.get("coordinate_unit")
    if not isinstance(coordinate_unit, str) or not coordinate_unit:
        raise ComparisonError(f"{context}.coordinate_unit must be a non-empty string")
    for field in COUNT_FIELDS:
        nonnegative_integer(summary, field, context)
    bounds = summary.get("bounds")
    if not isinstance(bounds, dict):
        raise ComparisonError(f"{context}.bounds must be an object")
    geometry_count = summary["geometry_count"]
    if geometry_count == 0 and bounds:
        raise ComparisonError(f"{context}.bounds must be empty when geometry_count is zero")
    if geometry_count > 0:
        for field in COORDINATE_FIELDS:
            field_bounds = bounds.get(field)
            if not isinstance(field_bounds, dict):
                raise ComparisonError(f"{context}.bounds.{field} must be an object")
            minimum = finite_number(field_bounds, "minimum", f"{context}.bounds.{field}")
            maximum = finite_number(field_bounds, "maximum", f"{context}.bounds.{field}")
            if minimum > maximum:
                raise ComparisonError(
                    f"{context}.bounds.{field} minimum exceeds maximum"
                )
    return summary


def load_legacy_summary(path: Path) -> dict[str, Any]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (json.JSONDecodeError, UnicodeError) as error:
        raise ComparisonError(f"invalid legacy OPF mesh summary JSON: {path}") from error
    if data.get("schema_version") != 1:
        raise ComparisonError("unsupported legacy OPF mesh summary schema_version")
    return validate_mesh_summary(data.get("mesh_summary"), "legacy")


def load_julia_summary(path: Path, plant_index: int | None) -> dict[str, Any]:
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
    if plant_index is None:
        if len(plants) != 1:
            raise ComparisonError(
                "Julia run manifest contains multiple plants; pass --plant-index"
            )
        plant = plants[0]
    else:
        matches = [plant for plant in plants if plant.get("plant_index") == plant_index]
        if len(matches) != 1:
            raise ComparisonError(
                f"expected one Julia plant with plant_index={plant_index}, got {len(matches)}"
            )
        plant = matches[0]
    geometry = plant.get("geometry")
    if not isinstance(geometry, dict) or "mesh_summary" not in geometry:
        raise ComparisonError(
            "selected Julia plant has no mesh summary; generate the manifest with "
            "include_geometry=true and include_mesh_summary=true"
        )
    return validate_mesh_summary(geometry["mesh_summary"], "Julia")


def compare_meshes(
    legacy: dict[str, Any],
    julia: dict[str, Any],
    bounds_absolute_tolerance: float,
    require_exact_discretization: bool = False,
) -> dict[str, Any]:
    legacy = validate_mesh_summary(legacy, "legacy")
    julia = validate_mesh_summary(julia, "Julia")
    if not math.isfinite(bounds_absolute_tolerance) or bounds_absolute_tolerance < 0:
        raise ComparisonError(
            "mesh bounds absolute tolerance must be finite and non-negative"
        )
    if legacy["coordinate_unit"] != julia["coordinate_unit"]:
        raise ComparisonError(
            "legacy and Julia mesh coordinate units differ: "
            f"{legacy['coordinate_unit']!r} versus {julia['coordinate_unit']!r}"
        )
    count_comparison: dict[str, Any] = {}
    for field in COUNT_FIELDS:
        legacy_value = legacy[field]
        julia_value = julia[field]
        required = field == "geometry_count" or require_exact_discretization
        count_comparison[field] = {
            "legacy": legacy_value,
            "julia": julia_value,
            "difference": julia_value - legacy_value,
            "equal": legacy_value == julia_value,
            "required": required,
        }

    bounds_comparison: dict[str, Any] = {}
    if legacy["geometry_count"] > 0 and julia["geometry_count"] > 0:
        for field in COORDINATE_FIELDS:
            field_result: dict[str, Any] = {}
            for endpoint in ("minimum", "maximum"):
                legacy_value = float(legacy["bounds"][field][endpoint])
                julia_value = float(julia["bounds"][field][endpoint])
                difference = julia_value - legacy_value
                field_result[endpoint] = {
                    "legacy": legacy_value,
                    "julia": julia_value,
                    "difference": difference,
                    "absolute_difference": abs(difference),
                    "equal": abs(difference) <= bounds_absolute_tolerance,
                }
            field_result["equal"] = all(
                field_result[endpoint]["equal"]
                for endpoint in ("minimum", "maximum")
            )
            bounds_comparison[field] = field_result
    elif legacy["geometry_count"] != julia["geometry_count"]:
        bounds_comparison = {}

    required_counts_equal = all(
        result["equal"] for result in count_comparison.values() if result["required"]
    )
    bounds_equal = (
        legacy["geometry_count"] == 0
        and julia["geometry_count"] == 0
        or bool(bounds_comparison)
        and all(result["equal"] for result in bounds_comparison.values())
    )
    return {
        "schema_version": SCHEMA_VERSION,
        "bounds_absolute_tolerance": bounds_absolute_tolerance,
        "coordinate_unit": legacy["coordinate_unit"],
        "require_exact_discretization": require_exact_discretization,
        "counts": count_comparison,
        "bounds": bounds_comparison,
        "all_equal": required_counts_equal and bounds_equal,
        "scope": (
            "geometry_count and whole-scene materialized mesh bounds are required. "
            "Materialized vertex and triangle counts are reported but affect all_equal "
            "only when require_exact_discretization is true."
        ),
    }


def write_comparison(
    comparison: dict[str, Any],
    output: Path,
    inputs: tuple[Path, Path],
) -> None:
    destination = output.resolve()
    if destination in inputs:
        raise ComparisonError("mesh comparison output must not replace either input")
    if destination.exists():
        raise ComparisonError(f"mesh comparison output already exists: {destination}")
    destination.parent.mkdir(parents=True, exist_ok=True)
    temporary = destination.with_suffix(destination.suffix + ".tmp")
    temporary.write_text(
        json.dumps(comparison, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    temporary.replace(destination)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("legacy_mesh_summary", type=Path)
    parser.add_argument("julia_manifest", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--plant-index", type=int)
    parser.add_argument(
        "--bounds-absolute-tolerance",
        required=True,
        type=float,
        help="case-specific absolute tolerance in the reported coordinate unit",
    )
    parser.add_argument(
        "--require-exact-discretization",
        action="store_true",
        help="also require exact materialized vertex and triangle counts",
    )
    args = parser.parse_args()
    try:
        legacy_path = args.legacy_mesh_summary.resolve(strict=True)
        julia_path = args.julia_manifest.resolve(strict=True)
        legacy = load_legacy_summary(legacy_path)
        julia = load_julia_summary(julia_path, args.plant_index)
        result = compare_meshes(
            legacy,
            julia,
            args.bounds_absolute_tolerance,
            args.require_exact_discretization,
        )
        result["legacy_mesh_summary_sha256"] = sha256_file(legacy_path)
        result["julia_manifest_sha256"] = sha256_file(julia_path)
        write_comparison(result, args.output, (legacy_path, julia_path))
    except (OSError, ComparisonError) as error:
        parser.error(str(error))
    return 0 if result["all_equal"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
