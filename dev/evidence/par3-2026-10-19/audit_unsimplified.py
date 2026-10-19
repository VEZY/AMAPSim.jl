#!/usr/bin/env python3
"""Authenticate amendment-3 captures and compare existing Julia baselines.

This driver never launches either simulator. Its zero-tolerance raw_only
comparisons are diagnostics, not distribution, geometry or holdout acceptance.
Inputs and default/unsimplified capture cohorts remain separate and read only.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import sys
import tomllib
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[3]
DOCKER = PACKAGE / "reference/legacy/docker"
sys.path.insert(0, str(DOCKER))
import audit_ensemble_provenance as preflight
import compare_structures as comparator


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read_toml(path):
    return tomllib.loads(path.read_text(encoding="utf-8"))


def json_bytes(value):
    return (json.dumps(value, indent=2, sort_keys=True) + "\n").encode("utf-8")


def build_plan(args):
    protocol_path = args.protocol.resolve(strict=True)
    require(sha(protocol_path) == args.protocol_sha256, "protocol differs from explicit pin")
    protocol = read_toml(protocol_path)
    require(protocol.get("amendment_id") == "explicit-unsimplified-archived-controls-v1"
            and protocol.get("frozen_before_execution") is True, "wrong amendment")
    require(protocol.get("topology_simplification") == 0
            and protocol.get("geometry_simplification") == 0
            and protocol.get("simulation_repeats") == 2
            and protocol.get("comparison_axis_state_contract") == "raw_only", "unexpected controls")
    tools = [Path(__file__).resolve(), Path(preflight.__file__).resolve(),
             Path(comparator.__file__).resolve(), DOCKER / "run_case.py", DOCKER / "run_case.sh"]
    require(sha(DOCKER / "run_case.py") == protocol["producer_sha256"], "producer differs from protocol")
    require(sha(DOCKER / "run_case.sh") == protocol["wrapper_sha256"], "wrapper differs from protocol")
    require(sha(Path(comparator.__file__)) == args.comparator_sha256, "comparator differs from explicit pin")
    require(sha(Path(preflight.__file__)) == args.auditor_sha256, "auditor differs from explicit pin")
    baseline_root = args.julia_root.resolve(strict=True)
    receipt_path = baseline_root / "receipt.toml"
    require(sha(receipt_path) == args.julia_receipt_sha256, "Julia receipt differs from explicit pin")
    receipt = read_toml(receipt_path)
    require(receipt.get("completed") is True, "Julia baseline receipt is incomplete")
    source_hashes = {p.relative_to(PACKAGE).as_posix(): sha(p) for p in (PACKAGE / "src").rglob("*.jl")}
    require(source_hashes == receipt["source_sha256"], "current source differs from captured Julia baseline")
    baseline_cases = {case["case_name"]: case for case in receipt["cases"]}
    cases = []
    for case in protocol["cases"]:
        definition_path = protocol_path.parent / case["definition"]
        require(sha(definition_path) == case["definition_sha256"], "case definition differs from protocol")
        definition = read_toml(definition_path)
        name = case["case_name"]
        require(name.endswith("_unsimplified") and definition["case_name"] == name, "wrong case name")
        baseline_name = name.removesuffix("_unsimplified")
        baseline = baseline_cases[baseline_name]
        require(definition["age"] == case["stage"] == baseline["stage"]
                and definition["seed"] == case["seed"] == baseline["seed"]
                and baseline["parameter_sha256"] == case["fpa_sha256"], "baseline identity differs")
        require(definition["topology_simplification"] == definition["geometry_simplification"] == 0
                and definition["output_modes"] == protocol["output_modes"], "case control flags differ")
        julia_path = baseline_root / baseline["manifest"]
        require(sha(julia_path) == baseline["manifest_sha256"], "Julia manifest differs from receipt")
        manifest = comparator.load_julia_manifest(julia_path)
        plant = comparator.select_plant(manifest, None)
        require(plant["parameters"]["sha256"] == case["fpa_sha256"]
                and plant["random_seed"] == str(case["seed"])
                and plant["summary"]["stage"] == case["stage"], "Julia manifest identity differs")
        require(plant["legacy_mtg_observation_contract"]["element_count"] ==
                "own_realized_developed_internodes", "baseline lacks the corrected observation contract")
        cases.append(dict(case=case, definition=definition, baseline_name=baseline_name,
                          julia_path=julia_path, julia=manifest,
                          capture_root=args.capture_root.resolve() / name))
        tools.append(definition_path)
    require(len(cases) == 2 and len({item["baseline_name"] for item in cases}) == 2,
            "expected the two distinct amendment cases")
    guards = {str(path): sha(path) for path in tools + [protocol_path, receipt_path]}
    return protocol, cases, guards


def compare(summary_path, item):
    result = comparator.compare_structures(comparator.load_legacy_summary(summary_path),
                                          item["julia"], axis_state_contract="raw_only")
    result["legacy_summary_sha256"] = sha(summary_path)
    result["julia_manifest_sha256"] = sha(item["julia_path"])
    return result


def run(args):
    protocol, cases, guards = build_plan(args)
    if args.plan_only:
        return {"status": "plan_validated_no_simulation", "cases": [item["case"]["case_name"] for item in cases],
                "guard_sha256": guards}
    destination = args.output_root.resolve()
    require(not destination.exists(), "audit output root already exists")
    evidence = args.evidence_directory.resolve(strict=True)
    protected = [args.capture_root.resolve(), args.input_root.resolve(strict=True), args.julia_root.resolve()]
    require(not any(destination.is_relative_to(path) for path in protected), "audit output overlaps read-only inputs")
    public = {}
    public_previous = {}
    capture_guards = {}
    results = []
    refreshes = []
    destination.mkdir(parents=True, exist_ok=False)
    try:
        for item in cases:
            case, definition = item["case"], item["definition"]
            name = case["case_name"]
            paths = [item["capture_root"] / f"run-{n}" / "manifest.json" for n in (1, 2)]
            summaries = [path.parent / "derived/summary.json" for path in paths]
            require(all(path.is_file() for path in paths + summaries), f"capture pair incomplete: {name}")
            input_directory = destination / "inputs" / name
            input_directory.mkdir(parents=True)
            shutil.copyfile(summaries[0], input_directory / "seed-1.json")
            index = input_directory / "index.toml"
            index.write_text('schema_version = 1\nkind = "legacy"\ncase_name = '
                             + json.dumps(name) + '\nfiles = ["seed-1.json"]\n', encoding="utf-8")
            report, samples = preflight.audit_ensemble(index, paths, args.input_root,
                parameter_file=definition["fpa"], age=case["stage"], fpa_sha256=case["fpa_sha256"],
                bundle_sha256=case["bundle_sha256"], gaspp_sha256=protocol["reference_binary_sha256"],
                image_sha256=protocol["reference_image_id"], runtime_sha256=protocol["reference_runtime_sha256"],
                output_modes=protocol["output_modes"], runs_per_seed=2,
                topology_simplification=0, geometry_simplification=0,
                producer_sha256=protocol["producer_sha256"])
            # Replay the second supplied derived summary as well; no unverified
            # derived output is promoted merely because its paired run passed.
            second = comparator.load_legacy_summary(summaries[1])
            second_manifest = json.loads(paths[1].read_text())
            mtg = [paths[1].parent / row["path"] for row in second_manifest["raw_outputs"] if row["path"].endswith('.mtg')]
            opf = [paths[1].parent / row["path"] for row in second_manifest["raw_outputs"] if row["path"].endswith('.opf')]
            require(len(mtg) == len(opf) == 1, "second raw inventory lacks a unique MTG/OPF")
            rebuilt = preflight.summarize_mtg.summarize_mtg(mtg[0], opf[0])
            require(json.dumps(second, sort_keys=True) == json.dumps(rebuilt, sort_keys=True),
                    "second derived summary differs from raw-only recomputation")
            authenticated = destination / "authenticated" / name
            preflight.export_index(report, samples, authenticated)
            capture_guards.update(report["verified_file_sha256"])
            for tool_path, value in report["tool_sha256"].items():
                require(tool_path not in capture_guards or capture_guards[tool_path] == value,
                        "provenance dependency changed between case audits")
                capture_guards[tool_path] = value
            capture_guards.update({str(path): sha(path) for path in summaries})
            summary_path = authenticated / "seed-1.json"
            comparison = compare(summary_path, item)
            profile = "rauh" if item["baseline_name"].startswith("mod_rauh_") else "merisier"
            public_name = f"unsimplified-{profile}-structure.json"
            require(not (evidence / public_name).exists(), "public unsimplified report already exists")
            public[public_name] = json_bytes(comparison)
            (destination / public_name).write_bytes(public[public_name])
            metrics = comparison["metrics"]
            results.append({"case_name": name, "status": "authenticated_diagnostic_complete",
                "capture_count": 2, "sample_count": 1, "seed": case["seed"],
                "authenticated_index": str(authenticated / "index.toml"),
                "authenticated_index_sha256": sha(authenticated / "index.toml"),
                "provenance_receipt": str(authenticated / "provenance.json"),
                "provenance_receipt_sha256": sha(authenticated / "provenance.json"),
                "capture_manifest_sha256": [sha(path) for path in paths],
                "derived_summary_sha256": [sha(path) for path in summaries],
                "julia_manifest_sha256": sha(item["julia_path"]),
                "comparison": public_name, "comparison_sha256": hashlib.sha256(public[public_name]).hexdigest(),
                "all_compared_counts_equal": comparison["all_equal"], "metric_count": len(metrics),
                "unequal_metric_count": sum(not row["equal"] for row in metrics),
                "global_counts": [row for row in metrics if row["metric"] in comparator.COUNT_FIELDS],
                "pins": report["pins"], "topology_simplification": 0, "geometry_simplification": 0})
            default_summary = args.default_authenticated_root.resolve(strict=True) / item["baseline_name"] / "seed-1.json"
            default_report_path = evidence / f"{profile}-structure.json"
            previous = json.loads(default_report_path.read_text())
            refreshed = compare(default_summary, item)
            previous_sha = sha(default_report_path)
            public_previous[default_report_path.name] = previous_sha
            previous["julia"]["hierarchy_count_basis"] = refreshed["julia"]["hierarchy_count_basis"]
            require(previous == refreshed, "default report refresh would alter more than its explanatory label")
            public[default_report_path.name] = json_bytes(refreshed)
            refreshes.append({"report": default_report_path.name, "previous_sha256": previous_sha,
                              "refreshed_sha256": hashlib.sha256(public[default_report_path.name]).hexdigest(),
                              "only_changed_field": "julia.hierarchy_count_basis", "metrics_unchanged": True})
        require(all(sha(Path(path)) == value for path, value in guards.items()), "guarded tool/protocol changed during audit")
        require(all(sha(Path(path)) == value for path, value in capture_guards.items()),
                "captured logs, raw outputs, derived summaries or source inputs changed during audit")
        require({p.relative_to(PACKAGE).as_posix(): sha(p) for p in (PACKAGE / "src").rglob("*.jl")} ==
                read_toml(args.julia_root / "receipt.toml")["source_sha256"],
                "Julia source changed during offline comparison")
        for item in cases:
            require(sha(item["julia_path"]) == next(case["manifest_sha256"] for case in
                    read_toml(args.julia_root / "receipt.toml")["cases"] if case["case_name"] == item["baseline_name"]),
                    "baseline changed during audit")
        receipt = {"schema_version": 1, "status": "authenticated_diagnostic_complete",
            "scientific_acceptance": "not_claimed", "protocol_sha256": args.protocol_sha256,
            "julia_receipt_sha256": args.julia_receipt_sha256, "guard_sha256": guards,
            "cases": results, "no_simulations_launched": True, "input_parameters_adjusted": False,
            "current_julia_source_matches_existing_baseline": True,
            "raw_logs_outputs_derived_summaries_and_source_inputs_unchanged": True,
            "interpretation_limits": [
                "Already examined diagnostic seed 1 only; two repeats test reproducibility, not an ensemble.",
                "Default and explicit -S0 -s0 cohorts remain separate; cross-engine seed streams are not paired.",
                "GU/Zone candidates precede global writer-level compression; raw row equality is diagnostic.",
                "Raw DEATH codes do not distinguish termination from physiological death.",
                "Initial axis age is not the archived first-own-GU age; branching mechanisms are unavailable.",
                "No fitting, distribution equivalence, holdout, fixture promotion or geometry acceptance.",
                "Archived executable source revision is unknown and differs from the PAR-2 source-built engine."],
            "reproduce_argv": [sys.executable, str(Path(__file__).resolve()), *sys.argv[1:]]}
        for name, value in (("unsimplified-provenance.json", receipt),
                            ("unsimplified-default-report-refresh.json", {"schema_version": 1, "reports": refreshes,
                              "comparator_sha256": args.comparator_sha256, "metrics_unchanged": True})):
            require(not (evidence / name).exists(), "public receipt already exists")
            public[name] = json_bytes(value)
            (destination / name).write_bytes(public[name])
        # Only these declared derived reports are written in the repository.
        for name in public:
            path = evidence / name
            require(sha(path) == public_previous[name] if name in public_previous else not path.exists(),
                    "public report appeared or changed during audit")
        for name, data in public.items():
            (evidence / name).write_bytes(data)
        return {"status": receipt["status"], "cases": results}
    except BaseException:
        shutil.rmtree(destination)
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--protocol", type=Path, default=PACKAGE / "reference/legacy/par3-contract-amendment3.toml")
    for name in ("capture-root", "input-root", "julia-root", "default-authenticated-root", "output-root", "evidence-directory"):
        parser.add_argument("--" + name, type=Path, required=True)
    for name in ("protocol-sha256", "comparator-sha256", "auditor-sha256", "julia-receipt-sha256"):
        parser.add_argument("--" + name, required=True)
    parser.add_argument("--plan-only", action="store_true")
    args = parser.parse_args()
    try:
        result = run(args)
    except (OSError, ValueError, KeyError, preflight.AuditError, comparator.ComparisonError) as error:
        print(f"unsimplified audit failed: {error}", file=sys.stderr)
        return 1
    print(json.dumps(result, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
