#!/usr/bin/env python3
"""Read-only independent audit of the final PERF-3 geometry A/B artifacts."""
import collections
import hashlib
import json
import math
import pathlib
import re
import statistics
import subprocess
import tomllib

ARCHIVE = pathlib.Path(__file__).resolve().parent
REPO = ARCHIVE.parents[2] / "AMAPSim.jl"
OUTPUT = ARCHIVE / "geometry-independent.json"
BASELINE = "9c53fb1"
BASELINE_SHA = "707c1d6f5b63c8325bfcd0e3c844317b79e945b45036a6c5a6324a39aa8720e5"
INPUTS = {
    "test/fixtures/rauh_stage2_extended_profile_replay/rauh_stage2/input.fpa":
        "d6579b1543f80fe5be360996e776699c2397776dca85a3a574a3e0d7e903ff56",
    "test/fixtures/categorical_profile_replay/merisier_stage2/input.fpa":
        "cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a",
}
checks = []


def check(condition, label):
    checks.append({"check": label, "passed": bool(condition)})
    if not condition:
        raise AssertionError(label)


def sha(path):
    return hashlib.sha256(pathlib.Path(path).read_bytes()).hexdigest()


def json_file(path):
    return json.loads(pathlib.Path(path).read_text())


def tool_text(path):
    result = json_file(path)["result"]
    return "\n".join(item.get("text", "") for item in result.get("content", []))


def summary(values):
    values = list(values)
    return {"n": len(values), "median": statistics.median(values),
            "min": min(values), "max": max(values)}


def metric_summary(rows, implementation):
    result = {}
    for key in ("seconds", "allocated_bytes", "allocation_count", "gc_seconds",
                "compile_seconds", "recompile_seconds"):
        values = [row[implementation]["geometry"][key] for row in rows]
        result[key] = summary(values)
    result["milliseconds"] = summary(row[implementation]["geometry"]["seconds"] * 1000 for row in rows)
    return result


def main():
    check(not OUTPUT.exists(), "audit output is new")
    report_path = ARCHIVE / "comparison-final/comparison.toml"
    report = tomllib.loads(report_path.read_text())
    preparation = tomllib.loads((ARCHIVE / "inputs/frozen-inputs.bin.toml").read_text())
    check(report["status"] == "passed_exact_comparison", "final comparison reports pass")
    check(report["source_files_unchanged"] is True, "final source guard reports pass")
    check(report["source_sha256_before"] == report["source_sha256_after"], "all final source hashes agree before/after")
    check(report["baseline_revision"] == BASELINE, "baseline revision is fixed")
    check(report["baseline_source_sha256"] == BASELINE_SHA, "baseline source SHA is fixed")
    check(sha(ARCHIVE / "baseline-reconstruction.jl") == BASELINE_SHA, "retained baseline source matches SHA")
    baseline_git = subprocess.check_output(
        ["git", "show", f"{BASELINE}:src/geometry/reconstruction.jl"], cwd=REPO)
    check(hashlib.sha256(baseline_git).hexdigest() == BASELINE_SHA, "retained baseline equals Git source")
    check(report["unchanged_shared_declarations"] == 75, "75 shared declarations passed normalized AST equality")
    for path, expected in report["source_sha256_before"].items():
        check(sha(path) == expected, f"measured source still matches: {path}")
    current_core_sha = sha(REPO / "src/geometry/reconstruction.jl")
    current_harness_sha = sha(REPO / "benchmark/perf3_geometry.jl")
    check(report["source_sha256_before"][str(REPO / "src/geometry/reconstruction.jl")] == current_core_sha,
          "current production geometry equals measured source")
    check(report["source_sha256_before"][str(REPO / "benchmark/perf3_geometry.jl")] == current_harness_sha,
          "current benchmark equals measured source")
    check(report["input_sha256"] == INPUTS, "both FPA inputs are fixed")
    for relative, expected in INPUTS.items():
        check(sha(REPO / relative) == expected, f"fixed input bytes: {relative}")

    check(report["opt_level"] == 2 and report["compile_enabled"] == 1 and report["inline_enabled"] == 1,
          "ordinary O2 compilation with inlining")
    check(report["threads"] == 1 and report["thread_id"] == 1, "one Julia thread, execution on thread 1")
    check(report["seed"] == 1 and report["geometry_seed"] == 0 and report["internode_sides"] == 8
          and report["cap_ends"] is False, "fixed simulation and geometry options")
    check(report["julia_version"] == "1.13.1" and report["plantgeom_version"] == "0.20.0"
          and report["plant_sim_engine_version"] == "0.15.1", "expected Julia and dependency versions")
    check(report["amapsim_source"] == str(REPO / "src/AMAPSim.jl"), "correct loaded AMAPSim source path")
    check(report["profile_order"] == ["rauh", "merisier"], "fixed profile order")
    targets = [index / 4 for index in range(13)]
    check(report["targets"] == targets, "13 exact horizons from 0 to 3")
    check(report["warm_samples_per_horizon"] == 3, "three warm repetitions per horizon")

    check(preparation["status"] == "passed_preparation" and preparation["source_files_unchanged"],
          "frozen input preparation passed its live source/runtime/RNG guard")
    check(preparation["source_sha256_before"] == preparation["source_sha256_after"],
          "preparation source hashes agree before/after")
    check(preparation["opt_level"] == 0 and preparation["inline_enabled"] == 0,
          "preparation was separated into O0 no-inlining process")
    check(preparation["julia_version"] == report["julia_version"], "serialization uses identical Julia version")
    check(preparation["seed"] == 1 and preparation["max_horizon"] == 3 and preparation["step"] == .25,
          "preparation uses identical bounded workload")
    input_path = ARCHIVE / "inputs/frozen-inputs.bin"
    check(sha(input_path) == preparation["serialized_inputs_sha256"] == report["prepared_inputs_sha256"],
          "frozen binary matches preparation and final report")
    check(sha(ARCHIVE / "inputs/frozen-inputs.bin.toml") == report["prepared_inputs_metadata_sha256"],
          "preparation receipt matches final report")
    historic = {
        str(REPO / "src/geometry/reconstruction.jl"): ARCHIVE / "reconstruction-before-strict-euler-guard.jl",
        str(REPO / "benchmark/perf3_geometry.jl"): ARCHIVE / "benchmark-before-source-normalization.jl",
    }
    preparation_source_differences = []
    for path, expected in preparation["source_sha256_before"].items():
        actual = sha(path)
        if actual != expected:
            check(path in historic, f"preparation-only source change is explained: {path}")
            check(sha(historic[path]) == expected, f"exact preparation source copy is retained: {path}")
            preparation_source_differences.append({"path": path, "preparation_sha256": expected,
                "current_sha256": actual, "retained_copy": str(historic[path])})
        else:
            check(True, f"preparation shared source still matches: {path}")
    check(len(preparation_source_differences) == 2, "only two explained preparation-source differences")
    snapshots = preparation["snapshots"]
    expected_states = [(profile, horizon) for profile in ("rauh", "merisier") for horizon in targets]
    check(len(snapshots) == preparation["snapshot_count"] == 26, "26 frozen snapshots")
    check([(item["profile"], item["horizon"]) for item in snapshots] == expected_states,
          "preparation snapshot order and horizons match")
    by_state = {(item["profile"], item["horizon"]): item for item in snapshots}
    for key, item in by_state.items():
        check(item["live_source_runtime_rng_unchanged"] is True, f"preparation nonmutation: {key}")
        check(hashlib.sha256(bytes.fromhex(item["architecture_rng_serialized_hex"])).hexdigest()
              == item["architecture_rng_sha256"], f"full architecture RNG bytes match SHA: {key}")

    pairs = report["pairs"]
    check(len(pairs) == 104, "104 total reference/candidate pairs")
    check([(row["profile"], row["horizon"], row["repetition"]) for row in pairs] == [
        (profile, horizon, repetition) for profile, horizon in expected_states for repetition in range(4)
    ], "pair grid is complete and ordered")
    warm = [row for row in pairs if row["repetition"] > 0]
    check(len(warm) == 78, "78 warm pairs including zero horizon")
    digest_fields = ("semantic_sha256", "geometry_objects_sha256", "persisted_attributes_sha256",
        "geometry_table_sha256", "per_owner_mesh_sha256", "merged_mesh_sha256", "geometry_rng_sha256")
    baseline_fingerprints = {}
    phase_records = 0
    for row in pairs:
        key = (row["profile"], row["horizon"])
        label = f"{key} repetition {row['repetition']}"
        horizon_index = targets.index(row["horizon"]) + 1
        expected_order = ["reference", "candidate"] if (row["repetition"] + horizon_index) % 2 == 0 else ["candidate", "reference"]
        check(row["order"] == expected_order, f"alternating execution order: {label}")
        check(row["status"] == "exact_match" and row["frozen_scene_parameters_unchanged"],
              f"exact match and immutable frozen input: {label}")
        check(row["sample_kind"] == ("first_pair_at_horizon" if row["repetition"] == 0 else "warm_pair"),
              f"priming is separated from warm: {label}")
        check(row["prepared_live_source_sha256"] == by_state[key]["source_sha256"]
              and row["prepared_architecture_rng_sha256"] == by_state[key]["architecture_rng_sha256"],
              f"pair refers to exact prepared architecture and RNG: {label}")
        for field in digest_fields:
            check(row["reference"][field] == row["candidate"][field], f"matching {field}: {label}")
        check(row["reference"]["geometry_rng_serialized_hex"] == row["candidate"]["geometry_rng_serialized_hex"],
              f"matching full geometry RNG bytes: {label}")
        for implementation in ("reference", "candidate"):
            values = row[implementation]
            check(hashlib.sha256(bytes.fromhex(values["geometry_rng_serialized_hex"])).hexdigest()
                  == values["geometry_rng_sha256"], f"geometry RNG SHA resolves: {label} {implementation}")
            for phase in ("snapshot_copy", "geometry", "per_owner_materialization", "merged_mesh"):
                for metric, number in values[phase].items():
                    check(isinstance(number, (float, int)) and math.isfinite(number) and number >= 0,
                          f"finite nonnegative metric: {label} {implementation} {phase} {metric}")
                phase_records += 1
            if row["repetition"] > 0:
                check(values["geometry"]["compile_seconds"] == values["geometry"]["recompile_seconds"] == 0,
                      f"warm geometry has zero compilation/recompilation: {label} {implementation}")
        fingerprint = tuple(row["reference"][field] for field in digest_fields)
        if key in baseline_fingerprints:
            check(fingerprint == baseline_fingerprints[key], f"same exact output on fresh repetitions: {label}")
        else:
            baseline_fingerprints[key] = fingerprint

    derived = {}
    for profile in ("rauh", "merisier"):
        rows = [row for row in warm if row["profile"] == profile and row["horizon"] > 0]
        check(len(rows) == 36, f"36 nonzero warm updates for {profile}")
        profile_summary = {
            "all_36_nonzero_warm_updates": {implementation: metric_summary(rows, implementation)
                for implementation in ("reference", "candidate")},
            "horizon_3_three_warm_observations": {implementation:
                metric_summary([row for row in rows if row["horizon"] == 3], implementation)
                for implementation in ("reference", "candidate")},
            "paired_update_speedup_ratios": summary(row["reference"]["geometry"]["seconds"] /
                row["candidate"]["geometry"]["seconds"] for row in rows),
            "per_repetition_sums_of_12_reconstructions": {},
            "per_horizon": {},
        }
        for horizon in targets[1:]:
            profile_summary["per_horizon"][str(horizon)] = {implementation:
                metric_summary([row for row in rows if row["horizon"] == horizon], implementation)
                for implementation in ("reference", "candidate")}
        for implementation in ("reference", "candidate"):
            repetitions = []
            for repetition in (1, 2, 3):
                selected = [row for row in rows if row["repetition"] == repetition]
                check(len(selected) == 12, f"12 reconstruction sum inputs: {profile} {implementation} {repetition}")
                repetitions.append({"repetition": repetition, **{
                    key: sum(row[implementation]["geometry"][key] for row in selected)
                    for key in ("seconds", "allocated_bytes", "allocation_count", "gc_seconds")
                }})
            profile_summary["per_repetition_sums_of_12_reconstructions"][implementation] = {
                "rows": repetitions,
                "summary": {key: summary(item[key] for item in repetitions)
                            for key in ("seconds", "allocated_bytes", "allocation_count", "gc_seconds")},
            }
        derived[profile] = profile_summary

    closure = tool_text(ARCHIVE / "comparison-final/close-result.json")
    check("running = false" in closure and "exitcode = 0" in closure and "termsignal = 0" in closure
          and "timed_out = false" in closure, "final Kaimon closure is clean")
    launch_args = json_file(ARCHIVE / "comparison-final/launch-args.json")
    check(launch_args["ses"] == "df741517", "child was launched by retained Kaimon session")
    launch = tool_text(ARCHIVE / "comparison-final/launch-result.json")
    check("parent_pid = 79815" in launch and "deadline_seconds = 420" in launch,
          "Kaimon parent and hard deadline are explicit")
    log = (ARCHIVE / "comparison-final/process.log").read_text()
    progress = re.findall(r"PERF3_GEOMETRY profile=(\w+) horizon=([\d.]+) pairs=4 exact=true", log)
    check([(profile, float(horizon)) for profile, horizon in progress] == expected_states,
          "log confirms all 26 exact horizons")
    wrapper_seconds = float(re.search(r"COMPARISON_DRIVER_COMPLETE seconds=([\d.]+)", log)[1])
    check(wrapper_seconds < report["hard_budget_seconds"] == 420, "full wrapper completed within 420 s")
    check(report["elapsed_seconds_since_driver_include"] < wrapper_seconds,
          "driver include and wrapper timers retain distinct scopes")
    for folder in ("comparison-final", "inputs"):
        before = json_file(ARCHIVE / folder / "source-before.json")
        check(sha(before["driver"]) == before["driver_sha256"], f"external launch driver is unchanged: {folder}")
        for relative, expected in before["sha256"].items():
            actual = sha(REPO / relative)
            if actual != expected and folder == "inputs":
                absolute = str(REPO / relative)
                check(absolute in historic and sha(historic[absolute]) == expected,
                      f"historical prelaunch source retained: {folder} {relative}")
            else:
                check(actual == expected, f"prelaunch source still matches: {folder} {relative}")
    prep_closure = tool_text(ARCHIVE / "inputs/close-result.json")
    check("exitcode = 0" in prep_closure and "timed_out = false" in prep_closure,
          "preparation Kaimon closure is clean")
    profile_closure = tool_text(ARCHIVE / "profile/close-result.json")
    check("timed_out = true" in profile_closure and "termsignal = 9" in profile_closure,
          "initial profiling timeout is explicitly retained")
    earlier = tomllib.loads((ARCHIVE / "comparison/comparison.toml").read_text())
    check(earlier["status"] == "failed" and len(earlier["pairs"]) == 0,
          "earlier AST normalization failure has zero pairs and is excluded")

    entries = subprocess.check_output(["git", "ls-tree", "-rz", BASELINE], cwd=REPO).split(b"\0")
    allowed = {"src/geometry/reconstruction.jl", "ROADMAP.md", "benchmark/README.md",
        "examples/interactive_growth/README.md", "docs/src/65-interactive-visualization.md"}
    preserved = 0
    changed = []
    for entry in entries:
        if not entry:
            continue
        header, relative_bytes = entry.split(b"\t", 1)
        mode, kind, object_sha = header.decode().split()
        relative = relative_bytes.decode()
        if kind != "blob":
            continue
        path = REPO / relative
        contents = str(path.readlink()).encode() if mode == "120000" else path.read_bytes()
        actual = hashlib.sha1(f"blob {len(contents)}\0".encode() + contents).hexdigest()
        if actual != object_sha:
            check(relative in allowed, f"baseline change is within allowed scope: {relative}")
            changed.append(relative)
        else:
            check(True, f"baseline original preserved: {relative}")
            preserved += 1
    check([path for path in changed if path.startswith("src/")] == ["src/geometry/reconstruction.jl"],
          "only original production reconstruction source changed")

    artifact_paths = []
    for folder in ("comparison-final", "inputs", "comparison", "profile"):
        artifact_paths.extend(path for path in (ARCHIVE / folder).iterdir() if path.is_file())
    artifact_paths.extend(ARCHIVE / name for name in (
        "baseline-reconstruction.jl", "benchmark-before-source-normalization.jl",
        "reconstruction-before-strict-euler-guard.jl", "compare.jl", "prepare-inputs.jl",
        "profile.jl", "prepare-run.py", "parent-provenance-args.json", "parent-provenance-result.json",
        "audit-geometry.py"))
    result = {
        "status": "passed_independent_geometry_audit", "checks_passed": len(checks),
        "comparison_report_sha256": sha(report_path),
        "baseline_revision": BASELINE, "baseline_source_sha256": BASELINE_SHA,
        "current_measured_core_sha256": current_core_sha,
        "current_measured_harness_sha256": current_harness_sha,
        "fixed_inputs_sha256": INPUTS,
        "source_guard_file_count": len(report["source_sha256_before"]),
        "unchanged_shared_declarations": report["unchanged_shared_declarations"],
        "total_pairs": len(pairs), "warm_pairs": len(warm),
        "warm_geometry_timing_records_with_zero_compile_and_recompile": len(warm) * 2,
        "all_validated_phase_metric_records": phase_records,
        "closure": {"kaimon_session": launch_args["ses"], "receipt": closure,
                    "wrapper_seconds": wrapper_seconds, "hard_budget_seconds": report["hard_budget_seconds"],
                    "driver_include_seconds": report["elapsed_seconds_since_driver_include"]},
        "prepared_inputs_source_differences": preparation_source_differences,
        "baseline_preservation": {"unchanged_original_blobs": preserved, "allowed_changed_originals": changed},
        "derived": derived,
        "scope_limits": [
            "Same-version exact Julia comparisons are reported by the retained Julia driver; Python verifies all digests, complete RNG-byte hashes, provenance and arithmetic, without deserializing Julia objects.",
            "Frozen scenes were prepared under O0 with no inlining; geometry reference/candidate are measured under ordinary O2 in one later process.",
            "Per-repetition sums cover twelve frozen reconstructions, not twelve fresh complete biological simulation trajectories or display latency.",
            "First horizon pairs, the bounded profiling timeout and failed pre-pair normalization attempt are excluded from warm statistics.",
            "No GL display, operating-system interaction latency, long-duration memory or new C++ parity experiment is measured here.",
            "A benign Julia 1.13 world-age warning for loading newly evaluated reference aliases is retained in the log; no production method was replaced.",
        ],
        "artifacts": {str(path.relative_to(ARCHIVE)): {"bytes": path.stat().st_size, "sha256": sha(path)}
                      for path in sorted(set(artifact_paths))},
        "checks": checks,
    }
    OUTPUT.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps({"status": result["status"], "checks_passed": len(checks),
        "output": str(OUTPUT), "sha256": sha(OUTPUT),
        "warm_nonzero_geometry_ms": {profile: {implementation: derived[profile]["all_36_nonzero_warm_updates"][implementation]["milliseconds"]
            for implementation in ("reference", "candidate")} for profile in derived}}, indent=2))


if __name__ == "__main__":
    main()
