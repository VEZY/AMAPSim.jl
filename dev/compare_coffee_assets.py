"""Compare a complete coffee generation with the retained scientific/SVG baseline."""

import argparse
import hashlib
import json
from pathlib import Path
import tomllib


SCIENTIFIC_FIELDS = (
    "canonical_seed", "developmental_horizons", "ensemble_seeds", "ensemble_passed",
    "parameter_sha256", "provenance_sha256", "effective_lateral_productions",
    "leaf_reference_mesh", "plantgeom_coffee_opf", "final_architecture",
    "final_geometry", "plantgeom_comparison", "continuation_audit",
)


def compare(baseline_directory, generated_directory):
    baseline = tomllib.loads((baseline_directory / "coffee-example-record.toml").read_text())
    generated = tomllib.loads((generated_directory / "coffee-example-record.toml").read_text())
    differences = []
    for key in SCIENTIFIC_FIELDS:
        if key not in generated or generated[key] != baseline[key]:
            differences.append({"field": key, "expected": baseline[key], "actual": generated.get(key)})
    if generated.get("schema_version") != 3:
        differences.append({"field": "schema_version", "expected": 3, "actual": generated.get("schema_version")})
    if generated.get("ensemble_seeds") != list(range(2026, 2046)):
        differences.append({"field": "complete_ensemble", "reason": "Expected all twenty seeds 2026:2045"})
    svg_names = sorted(name for name in baseline["artifacts"] if name.endswith(".svg"))
    generated_svg_names = sorted(name for name in generated["artifacts"] if name.endswith(".svg"))
    if len(svg_names) != 13 or generated_svg_names != svg_names:
        differences.append({"field": "svg_set", "expected": svg_names, "actual": generated_svg_names})
    hashes = {}
    for name in svg_names:
        baseline_hash = hashlib.sha256((baseline_directory / name).read_bytes()).hexdigest()
        candidate_path = generated_directory / name
        candidate_hash = hashlib.sha256(candidate_path.read_bytes()).hexdigest() if candidate_path.is_file() else None
        baseline_record = baseline["artifacts"][name]["sha256"]
        candidate_record = generated["artifacts"].get(name, {}).get("sha256")
        hashes[name] = {"baseline": baseline_hash, "generated": candidate_hash}
        if not (baseline_hash == baseline_record == candidate_hash == candidate_record):
            differences.append({"field": name, "baseline_file": baseline_hash, "baseline_record": baseline_record,
                                "generated_file": candidate_hash, "generated_record": candidate_record})
    return {"passed": not differences, "scientific_fields": list(SCIENTIFIC_FIELDS),
            "svg_sha256": hashes, "differences": differences}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline_directory", type=Path)
    parser.add_argument("generated_directory", type=Path)
    parser.add_argument("report", type=Path)
    args = parser.parse_args()
    try:
        report = compare(args.baseline_directory, args.generated_directory)
    except (OSError, KeyError, tomllib.TOMLDecodeError) as error:
        report = {"passed": False, "error": str(error)}
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")
    print(f"Coffee scientific/SVG comparison: {'passed' if report['passed'] else 'FAILED'}; report: {args.report}")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
