#!/usr/bin/env python3
"""Gate same-work C++/Julia simulation timings on complete shared outputs.

Axis IDs are local traversal ordinals. Correspondence preserves the rooted
parent graph, bearer test rank, lateral-production index and persisted whorl
slot at each attachment. Every shared axis field is exact. Each analytic organ rank,
endpoint, length and diameter must be present; numeric geometry uses the
declared tolerance in unchanged native model units. Ratios require every gate.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path
import statistics
import tomllib

AXIS_FIELDS = ("bearer_test_index_zero_based", "nature", "lp_index_zero_based",
               "whorl_slot_zero_based",
               "phy_age_initial", "growth_unit_count", "realized_count",
               "test_count", "birth_time")
GEOMETRY_FIELDS = ("base", "tip", "length", "diameter_bottom", "diameter_top")
PHASES = ("parse", "initialize", "model", "growth", "geometry")
JULIA_METRICS = ("seconds", "cpu_seconds", "compile_seconds", "recompile_seconds",
                 "allocated_bytes", "allocation_count", "gc_seconds")
NATIVE_TIMINGS = ("parse_seconds", "initialize_seconds", "growth_seconds", "geometry_seconds",
                  "growth_geometry_seconds", "parse_initialize_growth_geometry_seconds",
                  "growth_cpu_seconds", "geometry_cpu_seconds", "growth_geometry_cpu_seconds")


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def valid_nonnegative(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value) and value >= 0


def canonical_axes(rows: list[dict]) -> tuple[dict, dict]:
    by_id = {row["axis_id"]: row for row in rows}
    if len(by_id) != len(rows) or not rows:
        raise ValueError("axes are absent or IDs repeat")
    roots = [row for row in rows if row["parent_axis_id"] == 0]
    if len(roots) != 1:
        raise ValueError("expected exactly one root axis")
    children = {axis_id: [] for axis_id in by_id}
    for row in rows:
        parent = row["parent_axis_id"]
        if parent:
            if parent not in by_id:
                raise ValueError("axis parent is absent")
            children[parent].append(row)
    canonical, paths, visited = {}, {}, set()

    def visit(row, path):
        axis_id = row["axis_id"]
        if axis_id in visited:
            raise ValueError("axis graph contains a cycle")
        if path in canonical:
            raise ValueError("axes share the same parent attachment and persisted whorl slot")
        whorl_slot = row.get("whorl_slot_zero_based", 0 if row["parent_axis_id"] == 0 else None)
        if not isinstance(whorl_slot, int) or isinstance(whorl_slot, bool) or whorl_slot < 0:
            raise ValueError("branch axes require a nonnegative persisted whorl slot")
        visited.add(axis_id)
        paths[axis_id] = path
        canonical[path] = {key: whorl_slot if key == "whorl_slot_zero_based" else row[key]
                           for key in AXIS_FIELDS}
        for child in children[axis_id]:
            slot = child.get("whorl_slot_zero_based")
            if not isinstance(slot, int) or isinstance(slot, bool) or slot < 0:
                raise ValueError("branch axes require a nonnegative persisted whorl slot")
            key = child["bearer_test_index_zero_based"], child["lp_index_zero_based"], slot
            visit(child, path + (key,))

    visit(roots[0], ())
    if len(visited) != len(rows):
        raise ValueError("axis graph has disconnected components")
    return canonical, paths


def canonical_organs(rows: list[dict], paths: dict) -> dict:
    result = {}
    for row in rows:
        key = paths[row["axis_id"]], row["axis_internode_index_zero_based"]
        if key in result or key[1] < 0:
            raise ValueError("duplicate or negative analytic organ rank")
        result[key] = {name: row[name] for name in GEOMETRY_FIELDS}
    return result


def semantic_comparison(cpp: dict, julia: dict, atol: float, rtol: float) -> dict:
    native_axes, native_paths = canonical_axes(cpp["axes"])
    julia_axes, julia_paths = canonical_axes(julia["axes"])
    axis_coverage = native_axes.keys() == julia_axes.keys()
    differences = []
    for path in sorted(native_axes.keys() & julia_axes.keys()):
        for field in AXIS_FIELDS:
            left, right = native_axes[path][field], julia_axes[path][field]
            if left != right:
                differences.append({"axis_path": path, "field": field, "cpp": left, "julia": right})
    native_organs = canonical_organs(cpp["organs"], native_paths)
    julia_organs = canonical_organs(julia["organs"], julia_paths)
    organ_coverage = native_organs.keys() == julia_organs.keys()
    stats = {key: {"checked_values": 0, "mismatches": 0, "max_absolute_error": 0.,
                   "max_tolerance_fraction": 0.} for key in GEOMETRY_FIELDS}
    geometry_differences = []
    for key in sorted(native_organs.keys() & julia_organs.keys()):
        for field in GEOMETRY_FIELDS:
            left, right = native_organs[key][field], julia_organs[key][field]
            left = left if isinstance(left, list) else [left]
            right = right if isinstance(right, list) else [right]
            if len(left) != len(right) or (field in ("base", "tip") and len(left) != 3):
                raise ValueError("geometry vector shape differs or is not three-dimensional")
            for component, (a, b) in enumerate(zip(left, right)):
                if not math.isfinite(a) or not math.isfinite(b):
                    raise ValueError("geometry contains a non-finite number")
                error, limit = abs(a - b), atol + rtol * abs(a)
                stat = stats[field]
                stat["checked_values"] += 1
                stat["max_absolute_error"] = max(stat["max_absolute_error"], error)
                fraction = error / limit if limit else (0. if error == 0 else None)
                if fraction is not None:
                    stat["max_tolerance_fraction"] = max(stat["max_tolerance_fraction"], fraction)
                if error > limit:
                    stat["mismatches"] += 1
                    if len(geometry_differences) < 20:
                        geometry_differences.append({"axis_path": key[0], "organ_index_zero_based": key[1],
                            "field": field, "component": component, "cpp": a, "julia": b,
                            "absolute_error": error, "allowed_error": limit})
    return {"axis_coverage_equal": axis_coverage, "exact_axis_values_equal": not differences,
            "cpp_axis_count": len(native_axes), "julia_axis_count": len(julia_axes),
            "missing_julia_axis_paths": sorted(native_axes.keys() - julia_axes.keys())[:20],
            "extra_julia_axis_paths": sorted(julia_axes.keys() - native_axes.keys())[:20],
            "axis_difference_count": len(differences), "axis_differences": differences[:20],
            "organ_coverage_equal": organ_coverage,
            "cpp_organ_count": len(native_organs), "julia_organ_count": len(julia_organs),
            "missing_julia_organs": sorted(native_organs.keys() - julia_organs.keys())[:20],
            "extra_julia_organs": sorted(julia_organs.keys() - native_organs.keys())[:20],
            "geometry_values_within_tolerance": not any(row["mismatches"] for row in stats.values()),
            "geometry_statistics": stats, "geometry_differences": geometry_differences}


def compare(cpp_path: Path, julia_path: Path, atol: float, rtol: float,
            minimum_native: int, minimum_warm: int) -> dict:
    cpp = json.loads(cpp_path.read_text())
    with julia_path.open("rb") as handle:
        julia = tomllib.load(handle)
    gates, errors = {}, []

    def gate(name, condition, message):
        gates[name] = bool(condition)
        if not condition:
            errors.append(message)

    gate("same_input_hash", cpp["input_sha256"] == julia["input_sha256"], "input content hashes differ")
    for name, report in (("cpp", cpp), ("julia", julia)):
        source = Path(report["input"])
        gate(name + "_input_unchanged", source.is_file() and sha(source) == report["input_sha256"],
             name + " input is missing or has changed")
    gate("same_stage", cpp["stage"] == julia["stage"], "requested developmental stages differ")
    gate("same_seed", cpp["seed"] == julia["seed"], "requested seeds differ")
    gate("julia_complete", julia.get("status") == "complete", "Julia report is incomplete")
    gate("julia_geometry_enabled", julia.get("geometry") is True, "Julia analytic geometry is disabled")
    gate("cpp_repeat_equality", cpp.get("repeated_semantics_equal") is True, "C++ repeat equality missing")
    snapshot = cpp_path.parent / "semantic_snapshot.json"
    gate("cpp_snapshot_hash", snapshot.is_file() and sha(snapshot) == cpp["semantic_snapshot_sha256"],
         "C++ semantic snapshot is missing or changed")
    binary = Path(cpp["command"][0])
    manifest = binary.parent / "build.json"
    gate("cpp_binary_hash", binary.is_file() and sha(binary) == cpp["binary_sha256"],
         "C++ binary is missing or changed")
    gate("cpp_build_manifest_hash", manifest.is_file() and sha(manifest) == cpp["build_manifest_sha256"],
         "C++ build manifest is missing or changed")
    samples = julia["samples"]
    gate("cpp_observed_horizons", bool(cpp["runs"]) and all(
        row.get("horizon") == cpp["stage"] for row in cpp["runs"]),
        "C++ observed developmental horizon differs from requested stage")
    gate("julia_observed_horizons", bool(samples) and all(
        row.get("observation", {}).get("development_time") == julia["stage"] for row in samples),
        "Julia observed developmental horizon differs from requested stage")
    gate("cpp_valid_phase_timings", bool(cpp["runs"]) and all(
        all(valid_nonnegative(row.get(key)) for key in NATIVE_TIMINGS) for row in cpp["runs"]),
        "C++ phase timings are absent, non-finite or negative")
    gate("julia_valid_phase_metrics", bool(samples) and all(
        set(row.get("phases", {})) == set(PHASES)
        and all(all(valid_nonnegative(phase.get(key)) for key in JULIA_METRICS)
                for phase in row["phases"].values())
        and all(valid_nonnegative(row.get("total", {}).get(key)) for key in JULIA_METRICS)
        for row in samples), "Julia phase metrics are absent, non-finite or negative")
    gate("julia_repeat_equality", bool(samples) and all(row.get("equal_to_first") is True for row in samples)
         and all((row["fingerprints"], row["observation"]) == (samples[0]["fingerprints"], samples[0]["observation"])
                 for row in samples), "Julia repetition fingerprints or observations differ")
    warm = [row for row in samples if row.get("warm") is True]
    gate("julia_warm_counters", bool(warm) and all(
        row["sample"] > 0 and set(row["phases"]) == set(PHASES)
        and all(phase["compile_seconds"] == phase["recompile_seconds"] == 0 for phase in row["phases"].values())
        and row["total"]["compile_seconds"] == row["total"]["recompile_seconds"] == 0
        for row in warm), "warm Julia observations contain compilation or incomplete phases")
    gate("native_sample_count", len(cpp["runs"]) >= minimum_native, "too few native samples")
    gate("warm_sample_count", len(warm) >= minimum_warm, "too few warm Julia samples")
    semantics = semantic_comparison(json.loads(snapshot.read_text()), samples[-1]["observation"], atol, rtol)
    for key in ("axis_coverage_equal", "exact_axis_values_equal", "organ_coverage_equal",
                "geometry_values_within_tolerance"):
        gate(key, semantics[key], "shared output check failed: " + key)
    result = {"schema_version": 1, "cpp_report": str(cpp_path.resolve()),
              "julia_report": str(julia_path.resolve()), "cpp_report_sha256": sha(cpp_path),
              "julia_report_sha256": sha(julia_path), "input_sha256": cpp["input_sha256"],
              "stage": cpp["stage"], "seed": cpp["seed"],
              "passed": all(gates.values()), "gates": gates, "errors": errors,
              "native_samples": len(cpp["runs"]), "warm_julia_samples": len(warm),
              "minimum_native_samples": minimum_native, "minimum_warm_samples": minimum_warm,
              "tolerance": {"absolute": atol, "relative": rtol,
                            "formula": "abs(julia - cpp) <= absolute + relative * abs(cpp)",
                            "units": "unchanged native model length units; no alignment or rescaling"},
              "topology_contract": "all shared axis fields exact; rooted graph correspondence preserves bearer rank, LP and persisted whorl slot at each attachment; branch slots are mandatory and raw traversal order is not used; no birth-time or physiological-age exclusion",
              "semantics": semantics,
              "timing_contract": "process CPU includes process threads; warm Julia phases and fresh native processes; setup, growth+geometry and cold compilation kept distinct; ratios are implementation comparisons including internal representation costs"}
    if result["passed"]:
        native = cpp["runs"]
        native_medians = {"growth_seconds": statistics.median(row["growth_seconds"] for row in native),
                          "geometry_seconds": statistics.median(row["geometry_seconds"] for row in native),
                          "growth_geometry_seconds": statistics.median(row["growth_geometry_seconds"] for row in native),
                          "growth_cpu_seconds": statistics.median(row["growth_cpu_seconds"] for row in native),
                          "geometry_cpu_seconds": statistics.median(row["geometry_cpu_seconds"] for row in native),
                          "growth_geometry_cpu_seconds": statistics.median(row["growth_geometry_cpu_seconds"] for row in native),
                          "total_seconds": statistics.median(row["parse_initialize_growth_geometry_seconds"] for row in native)}
        julia_medians = {"growth_seconds": statistics.median(row["phases"]["growth"]["seconds"] for row in warm),
                         "geometry_seconds": statistics.median(row["phases"]["geometry"]["seconds"] for row in warm),
                         "growth_geometry_seconds": statistics.median(sum(row["phases"][phase]["seconds"] for phase in ("growth", "geometry")) for row in warm),
                         "growth_cpu_seconds": statistics.median(row["phases"]["growth"]["cpu_seconds"] for row in warm),
                         "geometry_cpu_seconds": statistics.median(row["phases"]["geometry"]["cpu_seconds"] for row in warm),
                         "growth_geometry_cpu_seconds": statistics.median(sum(row["phases"][phase]["cpu_seconds"] for phase in ("growth", "geometry")) for row in warm),
                         "total_seconds": statistics.median(row["total"]["seconds"] for row in warm)}
        if any(value <= 0 or not math.isfinite(value) for value in (*native_medians.values(), *julia_medians.values())):
            result["passed"] = False
            result["errors"].append("timing medians must be finite and positive to compute ratios")
        else:
            result["medians"] = {"cpp": native_medians, "julia": julia_medians}
            result["julia_over_cpp"] = {key: julia_medians[key] / native_medians[key] for key in native_medians}
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cpp", type=Path, required=True)
    parser.add_argument("--julia", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--absolute-tolerance", type=float, default=1e-6)
    parser.add_argument("--relative-tolerance", type=float, default=1e-6)
    parser.add_argument("--minimum-native-samples", type=int, default=3)
    parser.add_argument("--minimum-warm-samples", type=int, default=3)
    args = parser.parse_args()
    if args.output.exists():
        parser.error("output exists; choose a new file")
    if any(not math.isfinite(value) or value < 0 for value in (args.absolute_tolerance, args.relative_tolerance)):
        parser.error("tolerances must be finite and nonnegative")
    if args.minimum_native_samples < 1 or args.minimum_warm_samples < 1:
        parser.error("sample minima must be positive")
    result = compare(args.cpp, args.julia, args.absolute_tolerance, args.relative_tolerance,
                     args.minimum_native_samples, args.minimum_warm_samples)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, sort_keys=True, indent=2, allow_nan=False) + "\n")
    print(json.dumps({key: result[key] for key in ("passed", "errors", "native_samples", "warm_julia_samples")}))
    raise SystemExit(0 if result["passed"] else 1)


if __name__ == "__main__":
    main()
