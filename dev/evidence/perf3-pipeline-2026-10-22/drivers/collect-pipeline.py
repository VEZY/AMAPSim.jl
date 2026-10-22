"""Collect bounded PERF-3 pipeline evidence after explicit parent authorization.

This script never launches Julia, makes RPC calls, stages Git files or publishes.
Run only after all Kaimon children have closed and the session watchdog completed:
    python3 collect-pipeline.py --collect
For the retained interrupted attempt, after independent forced-stop verification:
    python3 collect-pipeline.py --collect --partial-budget-exhausted
Retained copies require explicit --archive and --repo arguments.
"""
from pathlib import Path
import argparse
import hashlib
import json
import re
import shutil
import subprocess
import tomllib


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def load_json(path):
    return json.loads(Path(path).read_text())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--collect", action="store_true", required=True)
    parser.add_argument("--partial-budget-exhausted", action="store_true",
        help="Preserve a timed-out incomplete protocol without qualifying final measurements")
    parser.add_argument("--archive", type=Path, default=Path(__file__).resolve().parent)
    parser.add_argument("--repo", type=Path)
    parser.add_argument("--destination", type=Path)
    args = parser.parse_args()
    arc = args.archive.resolve()
    repo = (args.repo or arc.parents[2] / "AMAPSim.jl").resolve()
    dest = (args.destination or repo / "dev/evidence/perf3-pipeline-2026-10-22").resolve()
    if not (repo / "src/AMAPSim.jl").is_file():
        raise ValueError("AMAPSim checkout not found; provide --repo")

    # Validate completion and immutable source receipts before writing anything.
    summaries = {}
    guards = {}
    required_runs = ("baseline-close", "pipeline", "runtime-diagnosis", "pipeline-final")
    for name in required_runs:
        folder = arc / name
        guard = load_json(folder / "source-before.json")
        closed = load_json(folder / "close-result.json")
        close_text = "\n".join(item.get("text", "")
            for item in closed["result"]["content"])
        expected_code = 1 if name in ("pipeline", "pipeline-final") else 0
        if not all(item in close_text for item in (
                "running = false", f"exitcode = {expected_code}",
                "termsignal = 0", "timed_out = false")):
            raise ValueError(f"run is not closed cleanly: {name}: {close_text}")
        elapsed = re.search(r"elapsed_seconds\s*=\s*([0-9]+(?:\.[0-9]+)?)", close_text)
        if elapsed is None:
            raise ValueError(f"run lacks a final elapsed-time receipt: {name}")
        guards[name] = guard
        summaries[name] = {"close_receipt": close_text,
            "guarded_file_count": len(guard["guard_sha256"]),
            "driver_sha256_at_launch": guard["driver_sha256"],
            "elapsed_seconds": float(elapsed.group(1)),
            "metric_status": "failed_before_frames_excluded_from_metrics"
                if name == "pipeline" else "failed_two_frames_excluded_from_metrics"
                if name == "pipeline-final" else "diagnostic_only"}
        if sha(guard["driver"]) != guard["driver_sha256"]:
            raise ValueError(f"run driver changed after launch: {name}")
    prior_child_seconds = sum(row["elapsed_seconds"] for row in summaries.values())

    main_run = "session-final"
    folder = arc / main_run
    guard = load_json(folder / "source-before.json")
    watchdog = load_json(folder / "watchdog-result.json")
    completion_path = folder / "completion.toml"
    completion = tomllib.loads(completion_path.read_text()) if completion_path.exists() else None
    if args.partial_budget_exhausted:
        forced_stop = load_json(arc / "forced-stop-audit.json")
        if not (watchdog["status"] == "timed_out" and completion is None and
                guard["parent_pid"] == watchdog["target_pid"] and
                0 < watchdog["deadline_seconds"] <= 249 and
                watchdog["deadline_seconds"] <= watchdog["elapsed_seconds"] <=
                    watchdog["deadline_seconds"] + 1):
            raise ValueError("partial mode requires the documented watchdog timeout without completion")
        if not (forced_stop["status"] == "forced_stop_after_interactive_repl_survived_sigterm" and
                forced_stop["target_pid"] == watchdog["target_pid"] and
                forced_stop["observed_alive_after_sigterm"] and
                forced_stop["followup_sigkill_sent"] and
                forced_stop["followup_sigkill_confirmed_process_exiting"] and
                not forced_stop["hard_end_to_end_600_second_limit_certified"] and
                forced_stop["new_julia_runs_after_timeout"] == 0):
            raise ValueError("partial run lacks the required forced-stop and uncertified-limit evidence")
    elif not (watchdog["status"] == "completed" and completion is not None and
              completion["status"] == "passed" and completion["load_path_restored"] and
              completion["thread_id"] == 1 and
              completion["pid"] == guard["parent_pid"] == watchdog["target_pid"] and
              watchdog["julia_completion"] == completion and
              0 < watchdog["elapsed_seconds"] <= watchdog["deadline_seconds"] <= 249):
        raise ValueError("existing-session main-thread evaluation did not complete cleanly")
    if sha(guard["driver"]) != guard["driver_sha256"]:
        raise ValueError("existing-session driver changed after launch")
    guards[main_run] = guard
    summaries[main_run] = {"completion": completion,
        "watchdog_result": watchdog, "metric_status": "incomplete_budget_exhausted_excluded_from_metrics"
            if args.partial_budget_exhausted else "completed",
        "guarded_file_count": len(guard["guard_sha256"]),
        "driver_sha256_at_launch": guard["driver_sha256"],
        "elapsed_seconds": watchdog["elapsed_seconds"],
        "elapsed_seconds_scope": "watchdog trigger only; process termination was delayed"
            if args.partial_budget_exhausted else "completed session task",
        "mode": "existing Kaimon process; main-thread async task; " +
            ("SIGTERM watchdog triggered but process survived; later SIGKILL confirmed; LOAD_PATH finalizer not observed"
                if args.partial_budget_exhausted else "LOAD_PATH restored")}
    aggregate_seconds = prior_child_seconds + watchdog["elapsed_seconds"]
    if not args.partial_budget_exhausted and aggregate_seconds > 600:
        raise ValueError(f"aggregate controlled Julia runtime exceeds 600s: {aggregate_seconds}")
    if args.partial_budget_exhausted and abs(aggregate_seconds -
            forced_stop["cumulative_at_watchdog_trigger_seconds"]) > 1e-6:
        raise ValueError("trigger-clock sum differs from forced-stop audit")
    before_session_budget = load_json(arc / "budget-before-session.json")
    if abs(prior_child_seconds - before_session_budget["actual_prior_children_seconds"]) > 1e-6:
        raise ValueError("prior child timing sum differs from remaining-budget receipt")

    baseline = tomllib.loads((arc / "baseline-close/baseline-close.toml").read_text())
    if not (baseline["status"] == "confirmed_retained_screen" and
            [baseline[key] for key in ("before", "after_creation", "after_existing_close",
                "after_destroy")] == [0, 1, 1, 0] and not baseline["open_after_close"]):
        raise ValueError("baseline no longer proves the documented screen-retention issue")
    baseline_audit = load_json(arc / "baseline-close-audit.json")
    if baseline_audit["status"] != "passed" or not baseline_audit["source_unchanged_at_close"]:
        raise ValueError("baseline source guard at close is unverified")
    old_viewer = arc / "viewer-baseline.jl"
    original_viewer = str(repo / "examples/interactive_growth/viewer.jl")
    if sha(old_viewer) != guards["baseline-close"]["guard_sha256"][original_viewer]:
        raise ValueError("retained old viewer differs from the actual measured baseline")
    if sha(arc / "baseline-close.jl") != guards["baseline-close"]["driver_sha256"]:
        raise ValueError("baseline driver changed after launch")

    failed = tomllib.loads((arc / "pipeline/pipeline.toml").read_text())
    failed_audit = load_json(arc / "failed-runtime-guard-audit.json")
    if not (failed["status"] == "failed" and failed.get("frames") == [] and
            failed["source_files_unchanged"] and
            "full live runtime digest differs" in failed["error"] and
            failed_audit["status"] == "confirmed_before_first_frame" and
            failed_audit["source_unchanged_at_close"]):
        raise ValueError("initial failed run is not the documented pre-frame runtime-guard failure")
    for original, snapshot in (
            ("pipeline-oracle.jl", "pipeline-oracle-before-runtime-fix.jl"),
            ("validate_pipeline.jl", "validate_pipeline-before-runtime-fix.jl")):
        original_path = str(repo / "examples/interactive_growth" / original)
        if sha(arc / snapshot) != guards["pipeline"]["guard_sha256"][original_path]:
            raise ValueError(f"initial failed source snapshot differs from launch: {snapshot}")
    diagnosis = tomllib.loads((arc / "runtime-diagnosis/runtime-diagnosis.toml").read_text())
    if not (diagnosis["status"] == "confirmed_main_import_repr_qualification" and
            diagnosis["same_source_attributes"] and diagnosis["same_full_architecture_rng"] and
            diagnosis["same_pse_step"] and
            diagnosis["before_sha256"] != diagnosis["expected_sha256"] and
            diagnosis["after_sha256"] == diagnosis["expected_sha256"]):
        raise ValueError("runtime diagnosis does not establish the representation-context difference")

    second_failed = tomllib.loads((arc / "pipeline-final/pipeline.toml").read_text())
    second_audit = load_json(arc / "second-runtime-guard-audit.json")
    if not (second_failed["status"] == "failed" and
            len(second_failed["frames"]) == 2 and
            [(row["profile"], row["horizon"]) for row in second_failed["frames"]] ==
                [("rauh", 0.0), ("rauh", 0.25)] and
            second_failed["source_files_unchanged"] and
            second_audit["status"] == "stopped_first_nonportable_runtime_repr" and
            second_audit["source_unchanged_at_close"] and second_audit["frames_before_stop"] == 2):
        raise ValueError("second failed run no longer matches the documented dictionary-repr guard issue")
    for original, snapshot in (
            ("pipeline-oracle.jl", "pipeline-oracle-before-canonical-runtime.jl"),
            ("validate_pipeline.jl", "validate_pipeline-before-warm-session.jl")):
        original_path = str(repo / "examples/interactive_growth" / original)
        if sha(arc / snapshot) != guards["pipeline-final"]["guard_sha256"][original_path]:
            raise ValueError(f"second failed source snapshot differs from launch: {snapshot}")

    pipeline = tomllib.loads((arc / main_run / "pipeline.toml").read_text())
    if args.partial_budget_exhausted:
        if pipeline["status"] not in ("running", "failed") or completion is not None:
            raise ValueError("partial report is inconsistent with an interrupted validation")
        if "source_sha256_after" in pipeline:
            raise ValueError("partial run unexpectedly reached its final internal source guard; inspect")
        hashes = pipeline["source_sha256_before"]
        controls = {"status": "not_completed"}
        qualified_status = "incomplete_budget_exhausted"
    else:
        if pipeline["status"] != "passed_complete_pipeline" or not pipeline["source_files_unchanged"]:
            raise ValueError("complete pipeline has not passed its bounded protocol")
        if pipeline["source_sha256_before"] != pipeline["source_sha256_after"]:
            raise ValueError("pipeline source receipts differ")
        hashes = pipeline["source_sha256_after"]
        controls = tomllib.loads((arc / main_run / "controls.toml").read_text())
        if controls["status"] != "passed":
            raise ValueError("real worker/control validation did not pass")
        qualified_status = "passed_complete_pipeline"
    for path, expected in hashes.items():
        if sha(path) != expected:
            raise ValueError(f"measured source changed before collection: {path}")
    for path, expected in guards[main_run]["guard_sha256"].items():
        if sha(path) != expected:
            raise ValueError(f"parent-guarded pipeline source changed: {path}")
    frozen_candidates = [Path(path) for path in hashes if Path(path).name == "frozen-inputs.bin"]
    reference_candidates = [Path(path) for path in hashes if Path(path).name == "comparison.toml"]
    if len(frozen_candidates) != 1 or len(reference_candidates) != 1:
        raise ValueError("ambiguous frozen inputs or prior comparison reference")
    frozen, reference = frozen_candidates[0], reference_candidates[0]
    frozen_receipt = Path(str(frozen) + ".toml")
    previous_tracked = repo / "dev/evidence/perf3-view-2026-10-22/runs/comparison/comparison.toml"
    if sha(reference) != sha(previous_tracked):
        raise ValueError("prior comparison reference differs from already retained evidence")
    project = repo / "examples/interactive_growth"
    active_project = Path(pipeline["active_project"]).parent
    if not (active_project / "Project.toml").is_file():
        raise ValueError("session active environment is missing")
    if pipeline["thread_id"] != 1:
        raise ValueError("session report is not on the main thread")
    if not args.partial_budget_exhausted and (
            pipeline["session_pid"] != completion["pid"] or
            "existing Kaimon session" not in pipeline["execution_mode"]):
        raise ValueError("final report does not distinguish reused process from fresh startup")

    plan = []
    def select(source, relative):
        source = Path(source).resolve()
        if not source.is_file():
            raise FileNotFoundError(source)
        if source.stat().st_size > 8 * 1024 * 1024:
            raise ValueError(f"unexpected large evidence file: {source}")
        plan.append((source, Path(relative)))

    run_files = {"source-before.json", "launch-args.json", "launch-result.json",
        "status-args.json", "status-result.json", "close-args.json", "close-result.json",
        "process.log", "launch-transport.log", "watchdog-result.json"}
    for name in (*required_runs, main_run):
        for source in sorted((arc / name).iterdir()):
            if source.is_file() and (source.name in run_files or
                    source.suffix in (".toml", ".png")):
                select(source, Path("runs") / name / source.name)
    if not args.partial_budget_exhausted:
        for name in ("rauh-stage3.png", "merisier-stage3.png"):
            if not (arc / main_run / name).is_file():
                raise FileNotFoundError(f"missing required pipeline diagnostic: {name}")

    # Explicit selection excludes RPC transport/config, secrets, tool/schema
    # inventories, the frozen binary and redundant core geometry snapshots.
    for source in sorted(arc.iterdir()):
        if not source.is_file():
            continue
        if source.suffix == ".jl":
            directory = "sources" if source.name in ("viewer-baseline.jl", "measure-baseline.jl") or \
                "-before-" in source.name else "drivers"
            select(source, Path(directory) / source.name)
        elif source.suffix == ".py" and (source.name in ("manage-run.py", "run-session.py",
                "run-session-before-force-stop-fix.py", "collect-pipeline.py") or
                source.name.startswith(("audit-", "audit_", "summarize-", "summarize_"))):
            select(source, Path("drivers") / source.name)
        elif source.suffix == ".json" and ("audit" in source.name or
                "independent" in source.name or source.name in ("validation-receipt.json",
                    "budget-before-final.json", "budget-before-session.json", "runtime-repr-differences.json")):
            select(source, Path("audits") / source.name)
    for name in ("investigate-result.json", "provenance-result.json", "parse-result.json",
            "parent-runtime-result.json", "parent-warm-state-result.json"):
        select(arc / name, Path("context") / name)
    for name in ("Project.toml", "Manifest.toml"):
        select(project / name, Path("environments/interactive_growth") / name)
    if active_project.resolve() != project.resolve():
        for source in sorted(active_project.iterdir()):
            if source.is_file() and (source.name == "Project.toml" or
                    (source.name.startswith("Manifest") and source.suffix == ".toml")):
                select(source, Path("environments/session_active") / source.name)
        # The test project participates in the package workspace; retain the
        # actual workspace manifest, rather than inventing a test Manifest.
        for name in ("Project.toml", "Manifest.toml"):
            if (repo / name).is_file():
                select(repo / name, Path("environments/session_workspace") / name)
    select(frozen_receipt, "audits/frozen-inputs.bin.toml")

    # Candidate example sources are already part of the main change. Record
    # their hashes rather than duplicating another full source snapshot.
    example_names = ("viewer.jl", "measure.jl", "engine.jl", "validate_pipeline.jl",
        "pipeline-controls.jl", "pipeline-oracle.jl", "Project.toml", "Manifest.toml")
    source_inventory = [{"path": str((project / name).relative_to(repo)),
        "bytes": (project / name).stat().st_size, "sha256": sha(project / name)}
        for name in example_names]
    prior_reference = {"original_path": str(reference),
        "retained_repo_path": str(previous_tracked.relative_to(repo)),
        "sha256": sha(reference), "bytes": reference.stat().st_size,
        "note": "Referenced by hash; full comparison already exists in the preceding evidence lot."}
    head = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True).strip()
    manifest_targets = []
    selected = []
    for source, relative in plan:
        target = dest / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        if target.exists():
            if target.read_bytes() != source.read_bytes():
                raise ValueError(f"existing evidence differs; refusing overwrite: {target}")
        else:
            shutil.copy2(source, target)
        selected.append({"source_path": str(source), "path": str(relative),
            "bytes": target.stat().st_size, "sha256": sha(target)})
        if target.name.startswith("Manifest"):
            manifest_targets.append(str(target.relative_to(repo)))
    generated = {
        "source-inventory.json": {"schema_version": 1, "head_at_collection": head,
            "files": source_inventory,
            "note": "File hashes identify candidate example code, including uncommitted changes; core geometry is referenced through existing source guards."},
        "prior-comparison-reference.json": prior_reference,
        "collection-receipt.json": {"schema_version": 1, "runs": summaries,
            "status": qualified_status, "pipeline_status": qualified_status,
            "raw_interrupted_pipeline_status": pipeline["status"],
            "controls_status": controls["status"],
            "qualified_final_frame_measurement_count": 0 if args.partial_budget_exhausted else len(pipeline["frames"]),
            "raw_last_attempt_frame_count": len(pipeline["frames"]),
            "static_source_guard_at_collection_matches_launch": True,
            "internal_final_source_guard_completed": not args.partial_budget_exhausted,
            "aggregate_controlled_julia_runtime_seconds": None if args.partial_budget_exhausted else aggregate_seconds,
            "cumulative_clock_at_watchdog_trigger_seconds": aggregate_seconds,
            "requested_hard_runtime_budget_seconds": 600,
            "deadline_status": "deadline_triggered_termination_not_certified"
                if args.partial_budget_exhausted else "completed_within_budget",
            "hard_end_to_end_600_second_limit_certified": not args.partial_budget_exhausted,
            "watchdog_current_sigkill_change_validated": False,
            "failed_attempts": [
                "Initial pipeline stopped before frame zero on a repr-dependent full-runtime fingerprint. Runtime diagnosis confirms Main import display qualification. Its zero-frame attempt is excluded from timing summaries.",
                "Second pipeline stopped after Rauh horizons zero and 0.25 on nonportable Dict repr at 0.5. Both failed frame records are retained as diagnostics and excluded from final timing summaries.",
            ],
            "final_execution_mode": "Reused Kaimon process already containing AMAPSim; main-thread serial graphics/scientific evaluation. No fresh-startup claim. " +
                ("Watchdog exhausted remaining budget, but SIGTERM failed to stop the interactive process. Later SIGKILL was confirmed. End-to-end 600s limit, task finalizer and LOAD_PATH restoration are not certified."
                    if args.partial_budget_exhausted else "Scoped LOAD_PATH restored."),
            "qualification": "No final pipeline timing, controls, PNG, worker-lifecycle or complete end-guard qualification; PERF-3 remains open."
                if args.partial_budget_exhausted else "Complete bounded pipeline and control validation passed.",
            "baseline_issue": "Original viewer.close! left a closed screen in ALL_SCREENS; baseline confirms explicit destroy removes it. Candidate worker=false cleanup is observed in failed-run finally blocks; broader worker qualification remains incomplete in partial mode.",
            "frozen_input_binary": {"original_path": str(frozen), "sha256": sha(frozen),
                "bytes": frozen.stat().st_size, "retained": False},
            "manifests_require_explicit_force_stage": manifest_targets,
            "omitted": "Frozen binary, RPC/config/secrets/tool inventories, unrelated history, redundant core geometry and prior comparison reports."},
    }
    for name, payload in generated.items():
        target = dest / "audits" / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n")
        selected.append({"source_path": "generated by collect-pipeline.py",
            "path": str(target.relative_to(dest)), "bytes": target.stat().st_size,
            "sha256": sha(target)})
    inventory = {"schema_version": 1, "status": qualified_status, "artifacts": selected,
        "total_artifact_bytes": sum(row["bytes"] for row in selected),
        "manifests_require_explicit_force_stage": manifest_targets,
        "scope": "All selected raw evidence and generated audit receipts; excludes this self-inventory and parent-authored README."}
    (dest / "selected-artifacts.json").write_text(json.dumps(inventory, indent=2, sort_keys=True) + "\n")
    print(json.dumps({"destination": str(dest), "artifacts": len(selected),
        "bytes": inventory["total_artifact_bytes"],
        "manifests_require_explicit_force_stage": manifest_targets}, indent=2))


if __name__ == "__main__":
    main()
