"""Independent read-only evidence audit; no Julia execution or package edits.

Run after every controlled child is closed and candidate sources are committed:
  python3 audit-pipeline.py --run session-final --candidate-revision COMMIT
"""
from pathlib import Path
import argparse
import hashlib
import json
import math
import re
import statistics
import struct
import subprocess
import tomllib

ARC = Path(__file__).resolve().parent
ROOT = Path("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl")
BASELINE_REVISION = "f5d2b0d"
FROZEN = ARC.parent / "perf3-geometry-2026-10-22/inputs/frozen-inputs.bin"
COMPARISON = ARC.parent / "perf3-view-2026-10-22/comparison/comparison.toml"
FROZEN_SHA = "37a99ca55f44ce4f0918fa89785d81a6de4922ad8eeee7b05a8536d8f6db4667"
METADATA_SHA = "b2b8ef941cf84ebd65d1be4aaf809ea8169867a7e490fe061cf52c121f7acfca"
COMPARISON_SHA = "cfd54a2177ca1b65e2662f56e9f3ad40d3c3181e3e172515d3162f6983ab7fd7"
PROFILES = ("rauh", "merisier")
HORIZONS = tuple(i / 4 for i in range(13))
CORE = ("simulation", "snapshot_copy", "geometry", "mesh", "cpu_buffers")
EXTRA = ("engine_call_including_nested_core_phases", "publication_call",
         "publisher_reported_phase", "synchronized_render_and_readback")
METRICS = ("seconds", "compile_seconds", "recompile_seconds", "allocated_bytes",
           "allocation_count", "gc_seconds")
CHECKS = []


def check(label, condition):
    CHECKS.append({"name": label, "passed": bool(condition)})
    if not condition:
        raise AssertionError(label)


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def toml(path):
    return tomllib.loads(Path(path).read_text())


def git_blob(revision, relative):
    return subprocess.check_output(["git", "-C", str(ROOT), "show", f"{revision}:{relative}"])


def closed(folder, expected_exit=0):
    envelope = json.loads((folder / "close-result.json").read_text())
    result = envelope.get("result", {})
    check(str(folder) + " RPC succeeded", "error" not in envelope and not result.get("isError", False))
    text = " ".join(block.get("text", "") for block in result.get("content", []))
    fields = {}
    for key, expected in (("running", "false"), ("exitcode", str(expected_exit)),
                          ("termsignal", "0"), ("timed_out", "false")):
        match = re.search(rf"\b{key}\s*=\s*([^,\)]+)", text)
        check(str(folder) + " " + key, bool(match) and match[1].strip() == expected)
    elapsed = re.search(r"\belapsed_seconds\s*=\s*([0-9.eE+-]+)", text)
    check(str(folder) + " parent elapsed present", bool(elapsed))
    fields["elapsed_seconds"] = float(elapsed[1])
    check(str(folder) + " parent elapsed finite positive", math.isfinite(fields["elapsed_seconds"]) and fields["elapsed_seconds"] > 0)
    fields["text"] = text
    return fields


def current_guard(label, hashes):
    check(label + " nonempty", bool(hashes))
    for path, expected in hashes.items():
        check(label + " " + path, Path(path).is_file() and sha(path) == expected)
    return len(hashes)


def historical_guard(label, hashes):
    """Prove preserved bytes without comparing intentional fixes to old sources."""
    witnesses = {sha(path): str(path) for path in ARC.glob("*.jl")}
    resolved = {"current_identical": 0, "preserved_archive_copy": 0, "baseline_git": 0}
    check(label + " nonempty", bool(hashes))
    for path, expected in hashes.items():
        location = Path(path)
        if location.is_file() and sha(location) == expected:
            resolved["current_identical"] += 1
        elif expected in witnesses:
            resolved["preserved_archive_copy"] += 1
        else:
            check(label + " changed path belongs to repo " + path, location.is_relative_to(ROOT))
            actual = hashlib.sha256(git_blob(BASELINE_REVISION, str(location.relative_to(ROOT)))).hexdigest()
            check(label + " baseline git witness " + path, actual == expected)
            resolved["baseline_git"] += 1
    return resolved


def validate_launch(name, folder, historical=False):
    launch = json.loads((folder / "source-before.json").read_text())
    if historical:
        resolution = historical_guard(name, launch["guard_sha256"])
        historical_guard(name + " driver", {launch["driver"]: launch["driver_sha256"]})
    else:
        current_guard(name, launch["guard_sha256"])
        check(name + " driver unchanged", sha(launch["driver"]) == launch["driver_sha256"])
        resolution = None
    return launch, resolution


def percentile95(values):
    return sorted(values)[math.ceil(.95 * len(values)) - 1]


def summary(metrics):
    result = {"samples": len(metrics)}
    for key in METRICS:
        values = [row[key] for row in metrics]
        check(key + " finite nonnegative observations", all(isinstance(x, (float, int)) and math.isfinite(x) and x >= 0 for x in values))
        result[key] = {"median": statistics.median(values), "min": min(values), "max": max(values)}
        if key == "seconds":
            result[key]["p95_nearest_rank"] = percentile95(values)
        if key in ("compile_seconds", "recompile_seconds"):
            result[key]["total"] = sum(values)
    return result


def phase(row, name):
    return row["core_phases"][name] if name in CORE else row[name]


def check_rng(label, encoded, expected_sha):
    decoded = bytes.fromhex(encoded)
    check(label + " complete bytes match SHA", bool(decoded) and hashlib.sha256(decoded).hexdigest() == expected_sha)


def live_guard(label, guard, receipt):
    check(label + " exact status", guard["status"] == "exact_live_match")
    check(label + " canonical runtime matches independent biology reference",
          bool(re.fullmatch("[0-9a-f]{64}", guard["canonical_runtime_sha256"])) and
          guard["canonical_runtime_sha256"] == guard["reference_canonical_runtime_sha256"])
    check(label + " all status properties represented", guard["canonical_runtime_status_property_count"] > 0)
    check(label + " historical repr scope explicit", guard["historical_raw_runtime_repr_sha256"] == receipt["source_sha256"] and
          guard["historical_raw_runtime_repr_matches"] == (guard["source_runtime_sha256"] == receipt["source_sha256"]))
    check(label + " frozen attributes fingerprint present", bool(re.fullmatch("[0-9a-f]{64}", guard["frozen_source_attributes_sha256"])))
    check(label + " full architecture RNG byte equality", guard["architecture_rng_serialized_hex"] == receipt["architecture_rng_serialized_hex"])
    check(label + " architecture RNG SHA equality", guard["architecture_rng_sha256"] == receipt["architecture_rng_sha256"])
    check_rng(label, guard["architecture_rng_serialized_hex"], guard["architecture_rng_sha256"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run", default="session-final")
    parser.add_argument("--candidate-revision", required=True)
    parser.add_argument("--output", type=Path, default=ARC / "pipeline-independent.json")
    args = parser.parse_args()
    run = ARC / args.run
    check("audit output is new", not args.output.exists())

    baseline_closed = closed(ARC / "baseline-close")
    baseline_launch, baseline_resolution = validate_launch("baseline-close", ARC / "baseline-close", historical=True)
    baseline = toml(ARC / "baseline-close/baseline-close.toml")
    check("original close retains an owned screen", baseline["status"] == "confirmed_retained_screen" and
          [baseline[k] for k in ("before", "after_creation", "after_existing_close", "after_destroy")] == [0, 1, 1, 0] and baseline["open_after_close"] is False)
    baseline_audit = json.loads((ARC / "baseline-close-audit.json").read_text())
    check("baseline at-close source audit", baseline_audit["status"] == "passed" and baseline_audit["source_unchanged_at_close"] and
          baseline_audit["guarded_files"] == len(baseline_launch["guard_sha256"]))

    failure_closed = closed(ARC / "pipeline", expected_exit=1)
    failed_launch, failed_resolution = validate_launch("failed-runtime-guard", ARC / "pipeline", historical=True)
    failure = toml(ARC / "pipeline/pipeline.toml")
    check("first pilot stops before first measured frame", failure["status"] == "failed" and failure["frames"] == [] and
          "full live runtime digest differs" in failure["error"])
    check("failed pilot source unchanged at failure", failure["source_files_unchanged"] and failure["source_sha256_before"] == failure["source_sha256_after"])
    historical_guard("failed internal", failure["source_sha256_after"])
    failure_audit = json.loads((ARC / "failed-runtime-guard-audit.json").read_text())
    check("failed pilot at-close source audit", failure_audit["status"] == "confirmed_before_first_frame" and
          failure_audit["source_unchanged_at_close"] and failure_audit["guarded_files"] == len(failed_launch["guard_sha256"]))

    diagnostic_closed = closed(ARC / "runtime-diagnosis")
    diagnostic_launch, diagnostic_resolution = validate_launch("runtime-diagnosis", ARC / "runtime-diagnosis", historical=True)
    diagnostic = toml(ARC / "runtime-diagnosis/runtime-diagnosis.toml")
    check("type-name display context diagnosed without weakening hash", diagnostic["status"] == "confirmed_main_import_repr_qualification" and
          diagnostic["before_sha256"] != diagnostic["expected_sha256"] == diagnostic["after_sha256"])
    check("diagnostic unchanged source RNG and PSE step", diagnostic["same_source_attributes"] and
          diagnostic["same_full_architecture_rng"] and diagnostic["same_pse_step"])
    check("parameter repr itself changes with Main visibility", diagnostic["same_parameters"] is False)
    before_text, after_text = diagnostic["before_status_repr"], diagnostic["after_status_repr"]
    prefix = 0
    while prefix < min(len(before_text), len(after_text)) and before_text[prefix] == after_text[prefix]:
        prefix += 1
    suffix = 0
    while suffix < min(len(before_text), len(after_text)) - prefix and before_text[-suffix - 1] == after_text[-suffix - 1]:
        suffix += 1
    before_changed = before_text[prefix:len(before_text) - suffix]
    after_changed = after_text[prefix:len(after_text) - suffix]
    check("sole status repr change is AMAPSim type qualification", before_changed == ".AMAPSim" and after_changed == "")
    repr_difference = {"common_prefix_characters": prefix, "common_suffix_characters": suffix,
                       "before_changed": before_changed, "after_changed": after_changed}

    second_failure_closed = closed(ARC / "pipeline-final", expected_exit=1)
    second_failure_launch, second_failure_resolution = validate_launch("second-runtime-guard", ARC / "pipeline-final", historical=True)
    second_failure = toml(ARC / "pipeline-final/pipeline.toml")
    check("second strict repr pilot stops after two exact frames", second_failure["status"] == "failed" and
          [(r["profile"], r["horizon"]) for r in second_failure["frames"]] == [("rauh", 0.0), ("rauh", .25)] and
          "full live runtime digest differs" in second_failure["error"])
    check("second pilot source unchanged", second_failure["source_files_unchanged"] and second_failure["source_sha256_before"] == second_failure["source_sha256_after"])
    historical_guard("second failed internal", second_failure["source_sha256_after"])
    second_audit = json.loads((ARC / "second-runtime-guard-audit.json").read_text())
    check("second failed at-close audit", second_audit["status"] == "stopped_first_nonportable_runtime_repr" and
          second_audit["source_unchanged_at_close"] and second_audit["frames_before_stop"] == 2 and
          second_audit["guarded_files"] == len(second_failure_launch["guard_sha256"]))

    watchdog = json.loads((run / "watchdog-result.json").read_text())
    completion = toml(run / "completion.toml")
    check("existing Kaimon job completed within host watchdog", watchdog["status"] == "completed" and
          watchdog["deadline_seconds"] == 249 and watchdog["target_pid"] == 79815)
    check("Kaimon validation task passed and restored LOAD_PATH", completion["status"] == "passed" and
          completion["load_path_restored"] and completion["thread_id"] == 1 and completion["pid"] == watchdog["target_pid"])
    check("watchdog completion content agrees", watchdog["julia_completion"] == completion)
    check("watchdog elapsed covers session job", 0 < completion["elapsed_seconds"] <= watchdog["elapsed_seconds"] < 249)
    launch, _ = validate_launch("final-pipeline", run)
    report = toml(run / "pipeline.toml")
    check("final complete pipeline passes", report["status"] == "passed_complete_pipeline")
    check("final internal source bytes stable", report["source_files_unchanged"] and report["source_sha256_before"] == report["source_sha256_after"])
    internal_count = current_guard("final internal", report["source_sha256_after"])
    overlap = set(report["source_sha256_before"]) & set(launch["guard_sha256"])
    check("overlapping internal external guards agree", bool(overlap) and all(report["source_sha256_before"][p] == launch["guard_sha256"][p] for p in overlap))
    candidate = subprocess.check_output(["git", "-C", str(ROOT), "rev-parse", args.candidate_revision], text=True).strip()
    protected = ("viewer.jl", "measure.jl", "engine.jl", "pipeline-oracle.jl", "pipeline-controls.jl", "validate_pipeline.jl")
    for name in protected:
        relative = "examples/interactive_growth/" + name
        check("committed measured file " + relative, (ROOT / relative).read_bytes() == git_blob(candidate, relative))
        check("external guard covers " + relative, str(ROOT / relative) in launch["guard_sha256"])
    for path in sorted((ROOT / "src").rglob("*.jl")):
        check("scientific core unchanged " + str(path), path.read_bytes() == git_blob(BASELINE_REVISION, str(path.relative_to(ROOT))))
    check("correct loaded AMAP source", report["amapsim_source"] == str(ROOT / "src/AMAPSim.jl"))
    check("original Kaimon test project retained", Path(report["active_project"]) == ROOT / "test/Project.toml")
    check("serial main-thread O2 with fourteen available Julia threads", report["thread_id"] == 1 and report["threads"] == 14 and report["opt_level"] == 2 and report["inline_enabled"] == 1)
    check("example environment scoped on LOAD_PATH", str(ROOT / "examples/interactive_growth") in report["load_path"])
    check("existing warm-session scope reported", "existing Kaimon session" in report["execution_mode"] and report["session_pid"] == 79815)
    check("MCP launches existing session on main thread", launch["session"] == "df741517" and launch["parent_pid"] == 79815 and launch["hard_seconds"] == 249)
    launch_args = json.loads((run / "launch-args.json").read_text())
    check("Kaimon launch mt flag", launch_args["ses"] == "df741517" and launch_args["mt"] is True and "@async" in launch_args["e"])
    elapsed = {
        "baseline_close": baseline_closed["elapsed_seconds"],
        "failed_runtime_guard": failure_closed["elapsed_seconds"],
        "runtime_diagnosis": diagnostic_closed["elapsed_seconds"],
        "second_failed_runtime_guard": second_failure_closed["elapsed_seconds"],
        "successful_existing_session_job": watchdog["elapsed_seconds"],
    }
    prior_spent = sum(v for k, v in elapsed.items() if k != "successful_existing_session_job")
    hard = watchdog["deadline_seconds"]
    check("final watchdog fits remaining aggregate budget", prior_spent + hard <= 600)
    check("four children plus existing-session job aggregate at most600 seconds", sum(elapsed.values()) <= 600)
    budget = json.loads((ARC / "budget-before-session.json").read_text())
    check("remaining-budget ledger agrees with receipts", math.isclose(budget["actual_prior_children_seconds"], prior_spent, abs_tol=1e-9) and budget["remaining_hard_seconds"] == hard)
    check("internal soft budget has watchdog reserve", report["hard_validation_budget_seconds"] == 240 < hard)
    check("module clock within whole-job clock", 0 < report["elapsed_seconds_including_module_load"] <= report["elapsed_seconds_including_session_driver"] <= completion["elapsed_seconds"])
    check("prescribed two-profile trajectory protocol", report["profile_order"] == list(PROFILES) and report["targets"] == list(HORIZONS) and
          report["seed"] == 1 and report["geometry_seed"] == 0 and report["warm_cycles_per_profile"] == 2)

    check("frozen input and metadata pins", sha(FROZEN) == FROZEN_SHA and sha(str(FROZEN) + ".toml") == METADATA_SHA)
    check("preceding104pair comparison pin", sha(COMPARISON) == COMPARISON_SHA)
    metadata, previous = toml(str(FROZEN) + ".toml"), toml(COMPARISON)
    old_pg_root = Path(previous["plantgeom_source"]).parent.parent
    actual_pg_root = Path(report["plantgeom_source"]).parent.parent
    check("loaded PlantGeom version matches preceding qualification",
          toml(actual_pg_root / "Project.toml")["version"] == previous["plantgeom_version"])
    for old_path, expected in previous["source_sha256_after"].items():
        location = Path(old_path)
        if location.is_relative_to(old_pg_root / "src"):
            check("loaded PlantGeom same qualified bytes " + str(location.relative_to(old_pg_root)),
                  sha(actual_pg_root / location.relative_to(old_pg_root)) == expected)
    receipts = {(r["profile"], r["horizon"]): r for r in metadata["snapshots"]}
    scenes = [(p, h) for p in PROFILES for h in HORIZONS]
    check("26 frozen receipts", list(receipts) == scenes)
    check("diagnostic returns exact frozen Rauh0 digest", diagnostic["after_sha256"] == receipts[("rauh", 0.0)]["source_sha256"])
    prior_rng = {}
    for row in previous["pairs"]:
        key = row["profile"], row["horizon"]
        check(str(key) + " previous pair exact", row["status"] == "exact_match")
        a, b = row["reference"], row["candidate"]
        check(str(key) + " previous full geometry RNG equality", a["geometry_rng_serialized_hex"] == b["geometry_rng_serialized_hex"])
        if key in prior_rng:
            check(str(key) + " previous RNG repeatable", prior_rng[key] == a["geometry_rng_serialized_hex"])
        prior_rng[key] = a["geometry_rng_serialized_hex"]
    check("preceding104pair scene coverage", len(previous["pairs"]) == 104 and set(prior_rng) == set(scenes))

    frames = report["frames"]
    expected_grid = [(p, cycle, h) for p in PROFILES for cycle in range(3) for h in HORIZONS]
    check("78 frames in exact order", [(r["profile"], r["trajectory"], r["horizon"]) for r in frames] == expected_grid)
    warm = [r for r in frames if r["trajectory"] > 0]
    positive = [r for r in warm if r["horizon"] > 0]
    check("52 warm and48 positive-horizon warm frames", len(warm) == 52 and len(positive) == 48)
    accepted_meshes = {}
    for row in frames:
        key = row["profile"], row["horizon"]
        label = str((row["profile"], row["trajectory"], row["horizon"]))
        live_guard(label, row["exact_live_state"], receipts[key])
        geometry = row["exact_display_buffers"]
        check(label + " exact display oracle", geometry["status"] == "exact_frame_match")
        check(label + " reference geometry RNG matches prior104pairs", geometry["reference_geometry_rng_serialized_hex"] == prior_rng[key])
        check_rng(label + " reference geometry RNG", geometry["reference_geometry_rng_serialized_hex"], geometry["reference_geometry_rng_sha256"])
        check(label + " actual capture RNG proof scope explicit", geometry["actual_capture_geometry_rng_directly_observed"] is False)
        check(label + " first reference once per horizon", geometry["first_reference_for_horizon"] == (row["trajectory"] == 0))
        signature = tuple(geometry[n] for n in ("mesh_sha256", "node_count", "vertex_count", "triangle_count"))
        check(label + " mesh digest valid", bool(re.fullmatch("[0-9a-f]{64}", signature[0])))
        if key in accepted_meshes:
            check(label + " exact numeric-buffer digest repeated", signature == accepted_meshes[key])
        accepted_meshes[key] = signature
        check(label + " display counts coherent", geometry["node_count"] == row["node_count"] and
              geometry["vertex_count"] == row["mesh_vertices"] and geometry["triangle_count"] == row["mesh_faces"])
        check(label + " bounded frame metric histories", row["retained_frames"] <= 2 and row["retained_metric_records"] <= 16)
        for name in CORE + EXTRA:
            values = phase(row, name)
            check(label + " " + name + " valid metrics", all(k in values and math.isfinite(values[k]) and values[k] >= 0 for k in METRICS))
            if row["trajectory"] > 0:
                check(label + " " + name + " warm compiler zero", values["compile_seconds"] == values["recompile_seconds"] == 0)
        independent_sum = sum(row[n]["seconds"] for n in ("engine_call_including_nested_core_phases", "publication_call", "synchronized_render_and_readback"))
        check(label + " wall timer covers nonoverlapping phase calls", row["frame_pipeline_elapsed_seconds"] + 1e-6 >= independent_sum)
        check(label + " engine contains nested core", row["engine_call_including_nested_core_phases"]["seconds"] + 1e-6 >= sum(row["core_phases"][n]["seconds"] for n in CORE))
        check(label + " publication contains publisher", row["publication_call"]["seconds"] + 1e-6 >= row["publisher_reported_phase"]["seconds"])

    oracle = report["oracle"]
    check("oracle covers all26 independent references", oracle["independent_reference_reconstructions"] == 26 and len(accepted_meshes) == 26)
    check("oracle counts78 frames84 live checks", oracle["frame_check_count"] == 78 and oracle["live_check_count"] == 84)
    check("oracle fixture cache scope explicit", oracle["reference_cache_contains_scenes"] is False and oracle["frozen_input_scenes_retained_as_fixtures"] == 26)
    check("all26 independent biology runtime checkpoints cached", oracle["independent_runtime_checkpoints"] == 26)
    check("independent reference controllers closed", oracle["independent_runtime_controllers"] == 0)
    profiles = []
    for profile in PROFILES:
        values = report["profiles"][profile]
        check(profile + " manual rendering scope", values["worker"] is False and values["renderloop"] is False)
        check(profile + " exact configured retention", values["frame_capacity"] == 2 and values["metric_capacity"] == 16)
        check(profile + " three cycles in order", [r["cycle"] for r in values["cycles"]] == [0, 1, 2])
        check(profile + " plot count constant", len({r["plot_count"] for r in values["cycles"]}) == 1)
        cycle_rows = []
        for cycle in values["cycles"]:
            label = f"{profile} cycle{cycle['cycle']}"
            live_guard(label + " initial", cycle["initial_live_guard"], receipts[(profile, 0.0)])
            check(label + " eleven retired buffer pairs collectible", cycle["evicted_buffer_pairs_collected"] == 11)
            check(label + " previous live scene collectible", cycle["previous_live_scene_collected"])
            memory = cycle["memory_after_cycle"]
            check(label + " two retained frames thirteen metrics", memory["retained_frames"] == 2 and memory["retained_metric_records"] == 13)
            check(label + " memory counters positive", all(memory[n] > 0 for n in ("current_rss_bytes", "julia_gc_live_bytes", "controller_summarysize_bytes")))
            selected = [r for r in frames if r["profile"] == profile and r["trajectory"] == cycle["cycle"]]
            cycle_rows.append({"cycle": cycle["cycle"], "frames": len(selected),
                "frame_pipeline_seconds_sum": sum(r["frame_pipeline_elapsed_seconds"] for r in selected),
                "engine_seconds_sum": sum(r["engine_call_including_nested_core_phases"]["seconds"] for r in selected),
                "publication_seconds_sum": sum(r["publication_call"]["seconds"] for r in selected),
                "synchronized_render_seconds_sum": sum(r["synchronized_render_and_readback"]["seconds"] for r in selected),
                "oracle_seconds_sum_outside_frame_timers": sum(r["validation_outside_frame_timers"]["seconds"] for r in selected),
                "memory_after_cycle": memory})
        cleanup = values["cleanup"]
        check(profile + " owned screen listeners histories destroyed", cleanup["controller_closed"] and cleanup["listeners_disconnected"] and cleanup["screen_destroyed"] and cleanup["screens_after"] == values["screens_before"] == 0)
        check(profile + " closed final controller scene screen collectible", values["closed_controller_scene_screen_collected"])
        image = Path(values["diagnostic_png_outside_timers"])
        data = image.read_bytes()
        check(profile + " PNG diagnostic exists", data[:8] == b"\x89PNG\r\n\x1a\n" and data[12:16] == b"IHDR")
        width, height = struct.unpack(">II", data[16:24])
        last_frame = next(r for r in reversed(frames) if r["profile"] == profile)
        check(profile + " PNG uses actual owned framebuffer dimensions", sorted((width, height)) == sorted(last_frame["image_size"]))
        selected = [r for r in positive if r["profile"] == profile]
        phases = {name: summary([phase(r, name) for r in selected]) for name in CORE + EXTRA}
        total = [r["frame_pipeline_elapsed_seconds"] for r in selected]
        phases["frame_pipeline"] = {"samples": len(total), "median_seconds": statistics.median(total),
            "p95_nearest_rank_seconds": percentile95(total), "min_seconds": min(total), "max_seconds": max(total)}
        # Recalculate summaries rather than trusting the Julia aggregation.
        declared = report["warm_positive_horizon_summaries"][profile]
        for name in CORE + tuple(n for n in EXTRA if n != "publisher_reported_phase"):
            check(profile + " reported median " + name, math.isclose(declared[name]["seconds"]["median"], phases[name]["seconds"]["median"], rel_tol=1e-14, abs_tol=1e-15))
            check(profile + " reported p95 " + name, declared[name]["seconds"]["p95_nearest_rank"] == phases[name]["seconds"]["p95_nearest_rank"])
        profiles.append({"profile": profile, "warm_positive_horizon_phases": phases, "cycles": cycle_rows,
            "memory_after_close_and_release": values["memory_after_close_and_release"],
            "png": {"path": str(image), "sha256": sha(image), "width": width, "height": height},
            "first_create_viewer": values["create_viewer"], "opengl_context": values["opengl_context"]})

    controls = report["controls"]
    check("real worker controls pass", controls["status"] == "passed" and [r["profile"] for r in controls["profiles"]] == list(PROFILES))
    mandatory = {
        "real worker task is active", "Step advances one complete target",
        "history does not rewind live model", "history preserves complete architecture RNG",
        "Pause retains the accepted complete-step boundary", "profile menu rebuilds selected model",
        "ten queued reset requests coalesce to latest", "worker terminates without failure",
        "closed controller clears bounded histories", "every owned callback is disconnected",
        "owned screen removed from global screen registries", "unrelated screen registries preserved exactly",
        "screen scene and render caches cleared", "screen has no render task",
    }
    for row in controls["profiles"]:
        check(row["profile"] + " controls count and coverage", row["status"] == "passed" and row["check_count"] == len(row["checks"]) and mandatory.issubset(row["checks"]))
        check(row["profile"] + " initial evicted owners released", row["evicted_initial_owner_vector_released"])
        check(row["profile"] + " bounded reset records", len(row["reset_memory"]) == 4 and all(r["frames"] <= 2 and r["metrics"] <= 3 for r in row["reset_memory"]))
    check("controls aggregate count", controls["check_count"] == sum(r["check_count"] for r in controls["profiles"]))

    answer = {"kind": "independent_complete_interactive_pipeline_audit", "status": "passed",
        "candidate_revision": candidate, "run": args.run, "check_count": len(CHECKS), "checks": CHECKS,
        "process_elapsed_seconds": elapsed, "aggregate_controlled_child_seconds": sum(elapsed.values()),
        "final_hard_cap_seconds": hard, "remaining_budget_before_final_child": 600 - prior_spent,
        "report_sha256": sha(run / "pipeline.toml"), "driver_sha256": launch["driver_sha256"],
        "internal_guard_count": internal_count, "external_guard_count": len(launch["guard_sha256"]),
        "baseline_historical_guard_resolution": baseline_resolution, "failed_historical_guard_resolution": failed_resolution,
        "diagnostic_historical_guard_resolution": diagnostic_resolution,
        "second_failed_historical_guard_resolution": second_failure_resolution,
        "frames": len(frames), "warm_frames": len(warm), "warm_positive_frames": len(positive),
        "warm_timing_records": len(warm) * 9, "exact_scenes_repeated": len(accepted_meshes), "oracle": oracle,
        "module_loading": report["module_loading"], "profiles": profiles,
        "worker_control_checks": controls["check_count"], "worker_controls": controls,
        "main_visibility_diagnostic": {key: value for key, value in diagnostic.items() if not key.endswith("status_repr")},
        "independently_recomputed_status_repr_difference": repr_difference,
        "limits": [
            "One serial process, two warm repetitions at each horizon. Pooled p95 spans heterogeneous growth horizons; it is descriptive, not a long-term latency percentile or frame-rate guarantee.",
            "Geometry/state exact comparisons run in the guarded Julia oracle; Python checks receipts, all full RNG bytes, recorded digests, repeated numeric-buffer digests and coherent counts without deserializing Julia meshes.",
            "The real capture geometry RNG is internal. New reference RNG bytes match the prior104pair exact qualification, and scientific core sources remain unchanged.",
            "Two strict raw-repr pilots stop after zero and two frames; neither contributes performance samples. The first type-qualification failure is diagnosed exactly. The final scientific runtime oracle checks every status property and complete RNG against independent biology-only controllers, sorting unordered dictionary entries and retaining all struct fields rather than comparing process-dependent printing strings.",
            "Cycle totals sum the existing whole-frame timer once. Core phases are nested within engine time; publisher time is nested within publication. They are never summed together as disjoint costs.",
            "Render-plus-readback is a synchronized GL render and CPU pixel copy; it is neither pure GPU time nor input-to-visible-frame latency. Manual rendering is separate from the real-worker Observable control checks.",
            "RSS/GC live bytes include compiler, GL caches and the retained frozen/numeric oracle fixtures. Weak-reference gates prove specified owned objects collectible, not absence of every possible leak. VRAM and long-duration behavior are not measured.",
            "The successful job reuses a Kaimon process with scientific code already loaded and fourteen Julia threads available; the driver runs serially on thread1. It is not a fresh-process compilation measurement or directly comparable with the earlier one-thread children.",
            "Aggregate budget sums four controlled child lifetimes and the existing-session watchdog lifetime. It excludes chat time and historical idle lifetime of the reused session.",
        ]}
    args.output.write_text(json.dumps(answer, indent=2) + "\n")
    compact_profiles = []
    for profile in profiles:
        timings = profile["warm_positive_horizon_phases"]
        phase_ms = {name: {
            "median_ms": 1000 * timings[name]["seconds"]["median"],
            "p95_ms": 1000 * timings[name]["seconds"]["p95_nearest_rank"]}
            for name in CORE + EXTRA}
        phase_ms["frame_pipeline"] = {
            "median_ms": 1000 * timings["frame_pipeline"]["median_seconds"],
            "p95_ms": 1000 * timings["frame_pipeline"]["p95_nearest_rank_seconds"]}
        cycles = []
        for cycle in profile["cycles"]:
            memory = cycle["memory_after_cycle"]
            cycles.append({"cycle": cycle["cycle"],
                "frame_pipeline_seconds_sum": cycle["frame_pipeline_seconds_sum"],
                "rss_mib": memory["current_rss_bytes"] / 2**20,
                "gc_live_mib": memory["julia_gc_live_bytes"] / 2**20,
                "controller_bytes": memory["controller_summarysize_bytes"]})
        compact_profiles.append({"profile": profile["profile"], "phase_ms": phase_ms, "cycles": cycles})
    print(json.dumps({"status": "passed", "checks": len(CHECKS), "output": str(args.output),
        "aggregate_child_seconds": sum(elapsed.values()), "frames": len(frames),
        "worker_control_checks": controls["check_count"], "profiles": compact_profiles}, indent=2))


if __name__ == "__main__":
    main()
