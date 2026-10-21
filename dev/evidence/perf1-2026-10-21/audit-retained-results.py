#!/usr/bin/env python3
"""Read retained PERF-1 evidence only; never imports or launches Julia."""
from pathlib import Path
import collections
import datetime
import hashlib
import json
import math
import os
import re
import stat
import statistics
import tomllib

ARC = Path(__file__).resolve().parent
REPO = ARC.parents[2] / "AMAPSim.jl"
SUMMARY_PATH = REPO / "dev/evidence/perf1-2026-10-21/summary.json"
FILES = {}
CHECKS = collections.Counter()


def check(condition, name):
    if not condition:
        raise AssertionError(name)
    CHECKS[name] += 1


def sha(path):
    path = Path(path)
    value = hashlib.sha256(path.read_bytes()).hexdigest()
    FILES[str(path)] = value
    return value


def read(path):
    path = Path(path)
    sha(path)
    return tomllib.loads(path.read_text()) if path.suffix == ".toml" else json.loads(path.read_text())


def text_result(path):
    obj = read(path)
    return "\n".join(row.get("text", "") for row in obj["result"]["content"])


def git_hash(kind, payload):
    return hashlib.sha1(kind.encode() + b" " + str(len(payload)).encode() + b"\0" + payload).digest()


def tree_hash(root):
    """Git tree object identity from bytes/modes, without an index or repository mutation."""
    entries = []
    for entry in root.iterdir():
        if entry.name == ".git":
            continue
        mode = entry.lstat().st_mode
        name = os.fsencode(entry.name)
        if stat.S_ISLNK(mode):
            payload = os.fsencode(os.readlink(entry))
            entries.append((name, b"120000", git_hash("blob", payload), False))
        elif stat.S_ISDIR(mode):
            child, count = tree_hash(entry)
            if count:
                entries.append((name, b"40000", child, True))
        elif stat.S_ISREG(mode):
            payload = entry.read_bytes()
            entries.append((name, b"100755" if mode & stat.S_IXUSR else b"100644", git_hash("blob", payload), False))
        else:
            raise AssertionError(f"unsupported package file type: {entry}")
    entries.sort(key=lambda row: row[0] + (b"/" if row[3] else b""))
    payload = b"".join(mode + b" " + name + b"\0" + digest for name, mode, digest, _ in entries)
    return git_hash("tree", payload), len(entries)


CORE_PHASES = {"parameter_parsing", "topology_initialization", "model_construction", "simulation", "observation_tables", "manifest"}
GEOMETRY_PHASES = {"geometry_construction", "geometry_table"}
MESH_PHASES = {"mesh_materialization_and_merge", "cpu_buffer_copy"}
METRICS = ("seconds", "allocated_bytes", "allocation_count", "gc_seconds", "compile_seconds", "recompile_seconds")


def metric_rows(rows):
    for row in rows:
        check(row["evals"] == 1, "single_evaluation_per_measurement")
        check(all(isinstance(row[k], (float, int)) and not isinstance(row[k], bool) and math.isfinite(row[k]) and row[k] >= 0 for k in METRICS), "finite_nonnegative_metrics")
        if row["sample_kind"].startswith("warm"):
            check(row["compile_seconds"] == row["recompile_seconds"] == 0, "warm_compile_and_recompile_exactly_zero")


def stats(rows):
    return {key: {"minimum": min(vals), "median": statistics.median(vals), "maximum": max(vals), "values": vals}
            for key in METRICS if (vals := [row[key] for row in rows])}


def main():
    summary = read(SUMMARY_PATH)
    environment = read(ARC / "resolved-environment.toml")
    manifest_path = Path(environment["manifest"])
    manifest = read(manifest_path)
    check(sha(manifest_path) == environment["manifest_sha256"], "workspace_manifest_digest")
    check(sha(environment["active_project"]) == environment["project_sha256"], "active_project_digest")
    amap = environment["packages"]["AMAPSim"]
    manifest_amap = manifest["deps"]["AMAPSim"][0]
    anchored = (manifest_path.parent / manifest_amap["path"]).resolve()
    check(anchored == REPO.resolve() == Path(amap["manifest_relative_source"]).resolve(), "amapsim_manifest_path_anchored_at_workspace")
    check(Path(amap["loaded_source"]).resolve() == anchored / "src/AMAPSim.jl", "amapsim_loaded_source_matches_workspace")
    check(amap["raw_pkg_source_differs_from_loaded"] is True and Path(amap["resolved_source"]).resolve() == REPO / "test", "raw_active_subproject_source_difference_preserved")
    registered = {}
    for name in ("MultiScaleTreeGraph", "PlantGeom", "PlantSimEngine"):
        package = environment["packages"][name]
        actual_tree = tree_hash(Path(package["root"]))[0].hex()
        check(actual_tree == package["expected_tree_sha1"] == package["observed_tree_sha1"], "registered_tree_identity_recomputed")
        check(Path(package["loaded_source"]).resolve() == Path(package["root"]).resolve() / "src" / (name + ".jl"), "registered_loaded_source_path")
        check(package["tracking_registry"] and package["clean_tree"], "registered_provenance_flags")
        check(manifest["deps"][name][0]["git-tree-sha1"] == actual_tree, "registered_tree_matches_workspace_manifest")
        registered[name] = {"version": package["version"], "recomputed_tree_sha1": actual_tree, "root": package["root"]}

    check(len(summary["cases"]) == 6, "six_summary_cases")
    by_case = {(row["profile"], row["stage"]): row for row in summary["cases"]}
    check(set(by_case) == {(p, s) for p in ("rauh", "merisier") for s in (1, 2, 3)}, "unique_profile_stage_matrix")
    case_results, profile_results = [], {}
    for profile in ("rauh", "merisier"):
        folder = ARC / f"{profile}-final"
        close = text_result(folder / "close-result.json")
        check("(running = false, exitcode = 0, termsignal = 0, timed_out = false)" in close, "successful_uninterrupted_process")
        snap = read(folder / "source-before.json")
        source_checks = len(snap["sha256"])
        for path, digest in snap["sha256"].items():
            check(sha(REPO / path) == digest, "runtime_snapshot_file_unchanged")
        check(sha(snap["driver"]) == snap["driver_sha256"], "driver_unchanged")
        flags = snap["flags"]
        check(flags[:5] == ["--startup-file=no", "--threads=1", "--gcthreads=1", "--compile=yes", "-O2"], "production_flags")
        launch = read(folder / "launch-args.json")
        check(all(json.dumps(flag) in launch["e"] for flag in flags), "launch_flags_match_snapshot")
        timers = re.findall(r"Timer\((\d+)\)", launch["e"])
        check(len(timers) == 1 and int(timers[0]) > 0, "hard_process_timeout_retained")
        metadata = read(folder / "driver-metadata.toml")
        accepted = summary["accepted"][profile]
        check(accepted["metadata"] == metadata and accepted["compiler_flags"] == flags, "summary_driver_metadata_exact")
        check(accepted["source_snapshot_sha256"] == sha(folder / "source-before.json"), "summary_snapshot_digest")
        check(metadata["julia"] == "1.13.1" and metadata["threads"] == metadata["blas_threads"] == 1, "julia_thread_contract")
        log_path = folder / "process.log"
        sha(log_path)
        check("PERF1_DRIVER_COMPLETE" in log_path.read_text(), "driver_completion_marker")
        for stage in (1, 2, 3):
            report_path = folder / f"stage{stage}.toml"
            mesh_path = folder / f"mesh-stage{stage}.toml"
            report, mesh = read(report_path), read(mesh_path)
            case = by_case[profile, stage]
            check(report["status"] == mesh["status"] == "complete", "complete_case_and_mesh")
            check(report["profile"] == mesh["profile"] == profile and report["stage"] == mesh["stage"] == stage, "case_identity")
            check(report["seed"] == "1" and mesh["seed"] == 1 and report["warm_samples_requested"] == 5, "seed_and_warm_count")
            check(sha(report["input_path"]) == report["input_sha256"], "authentic_input_digest")
            check(report["provenance"]["source_files"] == {k: v for k, v in snap["sha256"].items() if k == "Project.toml" or k.startswith("src/")}, "report_source_inventory_matches_snapshot")
            check(report["provenance"]["harness_sha256"] == snap["sha256"]["benchmark/perf1_baseline.jl"], "timed_harness_identity")
            check(report["provenance"]["opt_level"] == 2 and report["provenance"]["compile_enabled"] == 1, "optimized_report_flags")
            check(report["provenance"]["package_versions"] == {k: v["version"] for k, v in environment["packages"].items()}, "resolved_package_versions")
            check(report["first_call_label"] == ("process_first_case" if stage == 2 else "priming_after_prior_case"), "case_order_cold_labels")
            check(report["scientific_parity_claim"] is False, "no_scientific_parity_claim")
            reps = report["repetitions"]
            check([r["iteration"] for r in reps] == list(range(6)), "first_plus_five_fresh_pipeline_repetitions")
            for r in reps:
                check(r["equal_to_first"] and r["observation_nonmutation_checked"], "pipeline_nonmutation_assertions")
                check((r["state_sha256"], r["output_sha256"], r["counts"]) == (reps[0]["state_sha256"], reps[0]["output_sha256"], reps[0]["counts"]), "pipeline_state_output_counts_equal")
                check(isinstance(r["retained_state_bytes"], int) and r["retained_state_bytes"] > 0, "retained_size_observed_positive_not_semantic_invariant")
            rows = report["measurements"]
            check(len(rows) == 44, "pipeline_measurement_row_count")
            metric_rows(rows)
            for phase in CORE_PHASES | GEOMETRY_PHASES:
                actual = [row for row in rows if row["phase"] == phase]
                wanted = list(range(4 if phase in GEOMETRY_PHASES else 6))
                check([r["iteration"] for r in actual] == wanted, "phase_exact_iteration_set")
                check([r["sample_kind"] for r in actual] == (["first_geometry_call"] + ["warm_geometry"] * 3 if phase in GEOMETRY_PHASES else ["first_call"] + ["warm"] * 5), "phase_exact_sample_kinds")
            mrep = mesh["repetitions"]
            check([r["iteration"] for r in mrep] == list(range(4)), "first_plus_three_fresh_mesh_repetitions")
            for r in mrep:
                check(r["equal_to_first"] and r["state_sha256"] == reps[0]["state_sha256"], "mesh_state_matches_pipeline")
                check({k: v for k, v in r.items() if k != "iteration"} == {k: v for k, v in mrep[0].items() if k != "iteration"}, "mesh_vertex_face_owner_digest_counts_equal")
                check(r["counts"]["triangle_count"] == r["counts"]["face_map_count"] and r["counts"]["vertex_count"] > 0, "mesh_nonempty_complete_face_owner_map")
            metric_rows(mesh["measurements"])
            check(len(mesh["measurements"]) == 8, "mesh_measurement_row_count")
            for phase in MESH_PHASES:
                actual = [row for row in mesh["measurements"] if row["phase"] == phase]
                check([r["iteration"] for r in actual] == list(range(4)), "mesh_exact_iteration_set")
                check([r["sample_kind"] for r in actual] == ["first_mesh_call"] + ["warm_mesh"] * 3, "mesh_exact_sample_kinds")
            all_phases = {phase: stats([r for r in rows + mesh["measurements"] if r["phase"] == phase and r["sample_kind"].startswith("warm")]) for phase in CORE_PHASES | GEOMETRY_PHASES | MESH_PHASES}
            check(case["warm_phases"] == all_phases, "summary_all_statistics_recomputed_exactly")
            checks = {
                "state_sha256": reps[0]["state_sha256"], "output_sha256": reps[0]["output_sha256"], "counts": reps[0]["counts"],
                "retained_state_bytes": [r["retained_state_bytes"] for r in reps[1:]], "post_geometry_state_sha256": mrep[0]["state_sha256"],
                "mesh_counts": mrep[0]["counts"], "retained_mesh_bytes": [r["retained_mesh_bytes"] for r in mrep[1:]],
                "retained_copy_bytes": [r["retained_copy_bytes"] for r in mrep[1:]], "first_call_label": report["first_call_label"],
                "first_call": [r for r in rows if r["sample_kind"] == "first_call"], "report_sha256": sha(report_path), "mesh_report_sha256": sha(mesh_path),
            }
            check(all(case[k] == value for k, value in checks.items()), "summary_all_case_fields_exact")
            case_results.append({"profile": profile, "stage": stage, "event_count": reps[0]["counts"]["event_count"], "node_count": reps[0]["counts"]["node_count"],
                "state_sha256": reps[0]["state_sha256"], "output_sha256": reps[0]["output_sha256"], "mesh_sha256": mrep[0]["mesh_sha256"],
                "mesh_counts": mrep[0]["counts"], "simulation_median_seconds": all_phases["simulation"]["seconds"]["median"],
                "simulation_median_allocated_bytes": all_phases["simulation"]["allocated_bytes"]["median"],
                "retained_state_bytes_each_repetition": [r["retained_state_bytes"] for r in reps],
                "geometry_median_seconds": all_phases["geometry_construction"]["seconds"]["median"],
                "mesh_merge_median_seconds": all_phases["mesh_materialization_and_merge"]["seconds"]["median"],
                "cpu_copy_median_seconds": all_phases["cpu_buffer_copy"]["seconds"]["median"],
                "geometry_equality_evidence": "successful frozen harness asserts all four table digests equal; per-iteration geometry digest payloads are not separately retained"})
        ppath = folder / "profile/profile.toml"
        pdata = read(ppath)
        base = by_case[profile, 2]
        check(pdata["state_sha256"] == base["state_sha256"] and pdata["state_counts"] == base["counts"], "sampler_state_matches_baseline")
        check(len(pdata["cpu_repetitions"]) == 3 and all(r["state_equal"] and r["compile_seconds"] == 0 for r in pdata["cpu_repetitions"]), "three_warm_cpu_sampler_states_equal")
        check(pdata["allocation_state_equal"] and pdata["allocation_profile_compile_seconds"] == 0 and pdata["allocation_sample_rate"] == .001, "warm_allocation_sampler_state_equal")
        for group in ("allocation_frames", "allocation_types"):
            check(sum(r["sampled_allocations"] for r in pdata[group]) == pdata["allocation_sample_count"] and sum(r["sampled_bytes"] for r in pdata[group]) == pdata["allocation_sampled_bytes"], "sampled_allocation_partitions_reconcile")
        check(accepted["sampled_diagnostics"] == {"report_sha256": sha(ppath), "allocation_sample_count": pdata["allocation_sample_count"], "matching_state_sha256": pdata["state_sha256"]}, "summary_profile_bindings_exact")
        for filename in ("cpu-flat.txt", "cpu-tree.txt"):
            file = folder / "profile" / filename
            sha(file)
            check(file.stat().st_size > 0, "cpu_profile_text_retained")
        profile_results[profile] = {"snapshot_file_count": source_checks, "hard_process_timeout_seconds": int(timers[0]), "allocation_sample_count": pdata["allocation_sample_count"], "allocation_sampled_bytes": pdata["allocation_sampled_bytes"],
            "cpu_sampler_repetitions": 3, "state_matches_untimed_signature": True, "profiled_timings_excluded_from_summary_baseline": True}

    tests_dir = ARC / "harness-tests-compatible"
    check("(running = false, exitcode = 0, termsignal = 0, timed_out = false)" in text_result(tests_dir / "close-result.json"), "compatible_tests_successful_process")
    tests_log = tests_dir / "process.log"
    sha(tests_log)
    check(re.search(r"^AMAPSim\s+\|\s+34\s+34\s", tests_log.read_text(), re.M) is not None, "compatible_harness_34_assertions")
    test_source = REPO / "test/test-perf1-baseline.jl"
    sha(test_source)
    check('@static if VERSION >= v"1.11"' in test_source.read_text() and '@test_skip VERSION >= v"1.11"' in test_source.read_text(), "julia_1_10_timing_test_gated_statically")
    check(summary["global_parity_claim"] is False and summary["regression_or_realtime_budget_defined"] is False, "summary_limits_preserved")

    receipt = {"schema_version": 1, "kind": "independent_read_only_perf1_retained_results_audit", "status": "passed", "created_at_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "method": "CPython stdlib JSON/TOML/SHA256/statistics + direct Git-tree SHA1 from retained package bytes/modes. No Julia, native simulator, benchmark or profiler run.",
        "reproduce": f"python3 {Path(__file__).resolve()}", "auditor_script_sha256": sha(Path(__file__)), "case_count": 6,
        "sampling": {"per_case_pipeline": "one first call + five fresh warm repetitions", "per_case_geometry": "one first call + three fresh warm repetitions", "per_case_mesh": "one first call + three fresh warm repetitions", "warm_measurement_rows_with_exact_zero_compile_and_recompile": CHECKS["warm_compile_and_recompile_exactly_zero"]},
        "checks": dict(CHECKS), "cases": case_results, "sampled_diagnostics": profile_results, "registered_packages": registered,
        "provenance": {"resolved_environment_sha256": sha(ARC / "resolved-environment.toml"), "workspace_manifest_sha256": environment["manifest_sha256"],
            "amapsim_source_resolution": "actual loaded root/src/AMAPSim.jl and root Manifest path '.' agree; raw Pkg.dependencies active-test-subproject source differs and remains explicitly preserved",
            "historical_timed_harness_sha256": "711cca312491bd87315e3395de797121d0523e96fe476aab63abdc6dc2a3b9d4"},
        "limitations": [
            "One Apple M3 arm64 machine, Julia1.13.1, one Julia/GC/BLAS thread, optimized -O2 normal JIT, one seed; no inference to other machines, seeds or thread counts.",
            "Fresh ordinary StandardSampling/Xoshiro runs, no C++ or shared-uniform parity constraint. Botanical counts may differ from replay fixtures.",
            "Selected semantic fingerprints include copied RNG preview, event trace, ledgers and queue, not all caches. Object payloads/scenes/mesh buffers are not retained; Python checks retained digests/counts and successful frozen-harness assertions, without independently rehashing those objects.",
            "Geometry equality and observation/profiler nonmutation are frozen-harness runtime assertions; only final geometry table digest retained, with all measurement rows. Mesh and pipeline digest/count repetitions are retained individually.",
            "Only stage2 is the process-first profile; stages1 and3 are explicitly primed_after_prior_case. Cold load uses existing package caches and does not include full OS process startup or a cache-free installation.",
            "Warm measured compile/recompile fields are exactly zero, not proof of universally zero compilation for all paths. Compilation remains a component of inclusive wall time and is not subtracted.",
            "Profiled timings are separately reported and absent from baseline measurement arrays. CPU inclusive stacks overlap; allocation sampling0.001 is uniform by allocation and cannot establish exact total/disjoint bytes.",
            "Retained summarysize bytes are observations, not a semantic invariant or RSS/peak memory. They vary in Rauh stage1 and Merisier stage2 despite identical selected-state/output hashes; the individual observations remain retained. Mesh materialization/copy is CPU headless work, not GPU transfer or rendering. No large leafy scene or real-time/regression budget is validated.",
            "34 targeted harness assertions pass onJulia1.13.1. Static gating preserves Julia1.10 tests; no Julia1.10 runtime was executed by this audit. No full package test suite is claimed."
        ], "files_sha256": dict(sorted(FILES.items()))}
    destination = ARC / "independent-results-audit.json"
    destination.write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps({"status": receipt["status"], "receipt": str(destination), "receipt_sha256": hashlib.sha256(destination.read_bytes()).hexdigest(), "cases": case_results, "checks": sum(CHECKS.values()), "files": len(FILES)}, indent=2))


if __name__ == "__main__":
    main()
