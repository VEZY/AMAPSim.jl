"""Audit incomplete evidence honestly, without running Julia or claiming success.

The watchdog trigger is not the actual stop time: SIGTERM failed to terminate
the interactive REPL. A later SIGKILL stops it. The hard600s limit is therefore
explicitly uncertified, even though the recorded cumulative trigger is598.178s.
"""
from pathlib import Path
import hashlib
import importlib.util
import json
import math
import re
import subprocess
import tomllib

ARC = Path(__file__).resolve().parent
CANDIDATE_REVISION = "15ccb8a"
spec = importlib.util.spec_from_file_location("pipeline_evidence_checks", ARC / "audit-pipeline.py")
A = importlib.util.module_from_spec(spec)
spec.loader.exec_module(A)
check = A.check


def frame_checks(row, receipts, prior_rng, canonical):
    key = row["profile"], row["horizon"]
    label = str(key) + (" canonical" if canonical else " original-strict")
    live = row["exact_live_state"]
    if canonical:
        A.live_guard(label, live, receipts[key])
    else:
        check(label + " strict historic runtime digest", live["source_runtime_sha256"] == receipts[key]["source_sha256"])
        check(label + " full architecture RNG bytes", live["architecture_rng_serialized_hex"] == receipts[key]["architecture_rng_serialized_hex"])
        check(label + " architecture RNG SHA", live["architecture_rng_sha256"] == receipts[key]["architecture_rng_sha256"])
        A.check_rng(label, live["architecture_rng_serialized_hex"], live["architecture_rng_sha256"])
    geometry = row["exact_display_buffers"]
    check(label + " exact independently reconstructed display buffers", geometry["status"] == "exact_frame_match")
    check(label + " reference geometry RNG matches preceding104pairs", geometry["reference_geometry_rng_serialized_hex"] == prior_rng[key])
    A.check_rng(label + " reference geometry", geometry["reference_geometry_rng_serialized_hex"], geometry["reference_geometry_rng_sha256"])
    check(label + " real capture geometry RNG scope explicit", geometry["actual_capture_geometry_rng_directly_observed"] is False)
    check(label + " coherent counts", geometry["node_count"] == row["node_count"] and geometry["vertex_count"] == row["mesh_vertices"] and geometry["triangle_count"] == row["mesh_faces"])
    check(label + " numeric buffer digest present", bool(re.fullmatch("[0-9a-f]{64}", geometry["mesh_sha256"])))
    for name in A.CORE + A.EXTRA:
        values = A.phase(row, name)
        check(label + " valid " + name + " metric", all(k in values and math.isfinite(values[k]) and values[k] >= 0 for k in A.METRICS))
    return {"profile": row["profile"], "horizon": row["horizon"],
        "trajectory": row["trajectory"], "canonical_runtime": canonical,
        "mesh_sha256": geometry["mesh_sha256"], "vertices": row["mesh_vertices"],
        "faces": row["mesh_faces"], "architecture_rng_sha256": live["architecture_rng_sha256"],
        "reference_geometry_rng_sha256": geometry["reference_geometry_rng_sha256"]}


def main():
    output = ARC / "partial-audit.json"
    check("new partial audit output", not output.exists())
    check("frozen bytes and receipt pin", A.sha(A.FROZEN) == A.FROZEN_SHA and A.sha(str(A.FROZEN) + ".toml") == A.METADATA_SHA)
    check("preceding exact comparison pin", A.sha(A.COMPARISON) == A.COMPARISON_SHA)
    metadata = A.toml(str(A.FROZEN) + ".toml")
    receipts = {(r["profile"], r["horizon"]): r for r in metadata["snapshots"]}
    previous = A.toml(A.COMPARISON)
    prior_rng = {(r["profile"], r["horizon"]): r["reference"]["geometry_rng_serialized_hex"] for r in previous["pairs"]}

    baseline_close = A.closed(ARC / "baseline-close")
    baseline_launch, baseline_resolution = A.validate_launch("baseline-close", ARC / "baseline-close", historical=True)
    baseline = A.toml(ARC / "baseline-close/baseline-close.toml")
    check("original screen retention reproduced", baseline["status"] == "confirmed_retained_screen" and
        [baseline[k] for k in ("before", "after_creation", "after_existing_close", "after_destroy")] == [0, 1, 1, 0] and baseline["open_after_close"] is False)
    baseline_audit = json.loads((ARC / "baseline-close-audit.json").read_text())
    check("baseline close source witness", baseline_audit["status"] == "passed" and baseline_audit["source_unchanged_at_close"] and baseline_audit["guarded_files"] == len(baseline_launch["guard_sha256"]))

    first_close = A.closed(ARC / "pipeline", expected_exit=1)
    first_launch, first_resolution = A.validate_launch("first strict-runtime failure", ARC / "pipeline", historical=True)
    first = A.toml(ARC / "pipeline/pipeline.toml")
    check("first pipeline fails before measured frames", first["status"] == "failed" and first["frames"] == [] and "full live runtime digest differs" in first["error"])
    first_at_close = json.loads((ARC / "failed-runtime-guard-audit.json").read_text())
    check("first failure at-close witness", first_at_close["source_unchanged_at_close"] and first_at_close["guarded_files"] == len(first_launch["guard_sha256"]))

    diagnosis_close = A.closed(ARC / "runtime-diagnosis")
    diagnosis_launch, diagnosis_resolution = A.validate_launch("Main repr diagnosis", ARC / "runtime-diagnosis", historical=True)
    diagnosis = A.toml(ARC / "runtime-diagnosis/runtime-diagnosis.toml")
    check("Main import restores exact original runtime hash", diagnosis["status"] == "confirmed_main_import_repr_qualification" and diagnosis["before_sha256"] != diagnosis["expected_sha256"] == diagnosis["after_sha256"] == receipts[("rauh", 0.0)]["source_sha256"])
    check("diagnosis leaves source fullRNG and step unchanged", diagnosis["same_source_attributes"] and diagnosis["same_full_architecture_rng"] and diagnosis["same_pse_step"])
    check("parameter repr changes explicitly recorded", diagnosis["same_parameters"] is False)
    before, after = diagnosis["before_status_repr"], diagnosis["after_status_repr"]
    prefix = 0
    while prefix < min(len(before), len(after)) and before[prefix] == after[prefix]:
        prefix += 1
    suffix = 0
    while suffix < min(len(before), len(after)) - prefix and before[-suffix - 1] == after[-suffix - 1]:
        suffix += 1
    check("first status repr difference exactly type qualification", before[prefix:len(before)-suffix] == ".AMAPSim" and after[prefix:len(after)-suffix] == "")

    second_close = A.closed(ARC / "pipeline-final", expected_exit=1)
    second_launch, second_resolution = A.validate_launch("second strict-runtime failure", ARC / "pipeline-final", historical=True)
    second = A.toml(ARC / "pipeline-final/pipeline.toml")
    check("second pipeline fails after two strict accepted frames", second["status"] == "failed" and [(r["profile"], r["horizon"]) for r in second["frames"]] == [("rauh", 0.0), ("rauh", .25)] and "full live runtime digest differs" in second["error"])
    second_at_close = json.loads((ARC / "second-runtime-guard-audit.json").read_text())
    check("second failure at-close source witness", second_at_close["source_unchanged_at_close"] and second_at_close["frames_before_stop"] == 2 and second_at_close["guarded_files"] == len(second_launch["guard_sha256"]))
    old_accepted = [frame_checks(row, receipts, prior_rng, False) for row in second["frames"]]
    for name, report in (("first", first), ("second", second)):
        check(name + " failed report source hashes stable", report["source_files_unchanged"] and report["source_sha256_before"] == report["source_sha256_after"])
        A.historical_guard(name + " failed internal", report["source_sha256_after"])
        profile = report["profiles"]["rauh"]
        cleanup = profile["cleanup"]
        check(name + " manual viewer owned-screen cleanup checked", profile["worker"] is False and cleanup["controller_closed"] and cleanup["listeners_disconnected"] and cleanup["screen_destroyed"] and cleanup["screens_after"] == profile["screens_before"] == 0)

    run = ARC / "session-final"
    watchdog = json.loads((run / "watchdog-result.json").read_text())
    check("existing-session watchdog timeout recorded", watchdog["status"] == "timed_out" and watchdog["deadline_seconds"] == 249 and watchdog["target_pid"] == 79815)
    check("watchdog trigger occurs at deadline", 249 <= watchdog["elapsed_seconds"] < 250)
    check("no successful session completion", not (run / "completion.toml").exists())
    launch, _ = A.validate_launch("post-stop current candidate", run)
    report = A.toml(run / "pipeline.toml")
    check("last report explicitly incomplete", report["status"] == "running" and [(r["profile"], r["trajectory"], r["horizon"]) for r in report["frames"]] == [("rauh", 0, 0.0)])
    check("no in-process final source guard", "source_sha256_after" not in report and "source_files_unchanged" not in report)
    check("no controls or completed cycles recorded", "controls" not in report and report["profiles"]["rauh"]["cycles"] == [] and "merisier" not in report["profiles"])
    check("existing process serial-driver scope retained", report["thread_id"] == 1 and report["threads"] == 14 and report["opt_level"] == 2 and report["inline_enabled"] == 1)
    check("frozen input source and initial recorded hashes match current bytes", A.current_guard("recorded pre-run internal", report["source_sha256_before"]) > 0)
    accepted = frame_checks(report["frames"][0], receipts, prior_rng, True)
    check("only accepted canonical frame is empty initial Rauh", accepted["horizon"] == 0 and accepted["vertices"] == accepted["faces"] == 0)
    check("empty frame display digest agrees with prior strict attempt", accepted["mesh_sha256"] == old_accepted[0]["mesh_sha256"])
    post_stop = json.loads((ARC / "post-timeout-source-audit.json").read_text())
    check("post-stop byte equality witness is not an end guard", post_stop["status"] == "source_files_match_launch_after_timeout" and post_stop["driver_unchanged"] and post_stop["guarded_file_count"] == len(launch["guard_sha256"]) and post_stop["in_process_final_guard_completed"] is False)
    for path in sorted((A.ROOT / "src").rglob("*.jl")):
        check("scientific core unchanged " + str(path), path.read_bytes() == A.git_blob(A.BASELINE_REVISION, str(path.relative_to(A.ROOT))))

    elapsed = {"baseline_close": baseline_close["elapsed_seconds"], "first_failed_pilot": first_close["elapsed_seconds"],
        "repr_diagnosis": diagnosis_close["elapsed_seconds"], "second_failed_pilot": second_close["elapsed_seconds"],
        "session_watchdog_trigger": watchdog["elapsed_seconds"]}
    prior_spent = sum(v for k, v in elapsed.items() if k != "session_watchdog_trigger")
    cumulative_trigger = sum(elapsed.values())
    budget = json.loads((ARC / "budget-before-session.json").read_text())
    check("prior four-child budget agrees with receipts", math.isclose(prior_spent, budget["actual_prior_children_seconds"], abs_tol=1e-9))
    check("planned watchdog fits600s trigger ledger", prior_spent + 249 <= 600)
    check("cumulative watchdog trigger below600s", cumulative_trigger < 600)
    forced = json.loads((ARC / "forced-stop-audit.json").read_text())
    check("SIGTERM survival and forced SIGKILL explicitly recorded", forced["status"] == "forced_stop_after_interactive_repl_survived_sigterm" and forced["target_pid"] == 79815 and forced["observed_alive_after_sigterm"] and forced["followup_sigkill_sent"] and forced["followup_sigkill_confirmed_process_exiting"])
    check("actual hard deadline explicitly uncertified", forced["hard_end_to_end_600_second_limit_certified"] is False and forced["new_julia_runs_after_timeout"] == 0)
    check("forced-stop trigger ledger agrees", math.isclose(forced["cumulative_at_watchdog_trigger_seconds"], cumulative_trigger, abs_tol=1e-9))
    process = subprocess.run(["/bin/ps", "-p", "79815", "-o", "stat="], capture_output=True, text=True)
    state = process.stdout.strip()
    check("target process no longer executing", state.startswith("Z") or (process.returncode == 1 and not state and not process.stderr.strip()))
    original_watchdog = ARC / "run-session-before-force-stop-fix.py"
    check("executed watchdog SIGTERM version preserved", original_watchdog.is_file() and "signal.SIGTERM" in original_watchdog.read_text())
    check("future watchdog fix labeled unvalidated", "signal.SIGKILL" in (ARC / "run-session.py").read_text())

    source_names = ("viewer.jl", "measure.jl", "engine.jl", "pipeline-oracle.jl", "pipeline-controls.jl", "validate_pipeline.jl")
    sources = {name: A.sha(A.ROOT / "examples/interactive_growth" / name) for name in source_names}
    for name in source_names:
        relative = "examples/interactive_growth/" + name
        check("current measured source committed " + name,
            (A.ROOT / relative).read_bytes() == A.git_blob(CANDIDATE_REVISION, relative))
    candidate = subprocess.check_output(["git", "-C", str(A.ROOT), "rev-parse", CANDIDATE_REVISION], text=True).strip()
    answer = {
        "audit_status": "passed_partial_evidence_audit", "qualification_status": "incomplete_not_qualified",
        "check_count": len(A.CHECKS), "checks": A.CHECKS,
        "scientific_core_changed": False, "candidate_source_sha256": sources,
        "candidate_revision": candidate,
        "source_publication_state_at_audit": "measured source bytes independently match candidate git commit; remote publication is verified separately by the parent",
        "executions": elapsed, "prior_completed_child_seconds": prior_spent,
        "cumulative_seconds_at_watchdog_trigger_only": cumulative_trigger,
        "actual_time_to_process_termination_seconds": "not_recorded",
        "hard_end_to_end_600_second_limit_certified": False,
        "termination": {"observed_alive_after_sigterm": True, "later_sigkill_confirmed": True,
            "current_process_state": state or "absent", "ps_exit_code": process.returncode,
            "successful_in_process_cleanup": False, "load_path_restoration_confirmed": False},
        "current_candidate_accepted_frames": [accepted], "earlier_strict_attempt_accepted_frames": old_accepted,
        "requested_complete_frames": 78, "current_complete_frames": 1,
        "current_nonempty_complete_frames": 0, "warm_frames_accepted": 0,
        "real_worker_controls_qualified": False, "repeated_cycle_memory_qualified": False,
        "manual_worker_false_cleanup_verified_on_two_earlier_failures": True,
        "post_timeout_source_guard_count": len(launch["guard_sha256"]),
        "final_in_process_source_guard_completed": False,
        "historical_source_resolutions": {"baseline": baseline_resolution, "first_failure": first_resolution,
            "diagnosis": diagnosis_resolution, "second_failure": second_resolution},
        "initial_repr_diagnosis": {"exact_after_digest_matches_historical": True,
            "status_repr_removed_text": ".AMAPSim", "common_prefix": prefix, "common_suffix": suffix,
            "parameters_repr_unchanged": False, "source_rng_and_step_unchanged": True},
        "limits": [
            "An evidence audit passing does not mean the requested complete pipeline validation passed. Only one empty initial Rauh frame passes the final canonical oracle; no final Merisier, warm-cycle or worker-control qualification was reached.",
            "Two earlier strict accepted Rauh checkpoints (0 and0.25) belong to a failed run and prove only those specific display buffers, architecture RNG and runtime hashes. Their timings are not presented as a successful performance benchmark.",
            "The first raw-repr failure is diagnosed exactly as type qualification. The second combined repr mismatch remains unresolved as an encoding artifact versus deeper runtime differences; the replacement independent canonical-runtime oracle still needs validation beyond horizon0.",
            "The watchdog sent SIGTERM at249.015575s, cumulative598.178420s, but the interactive REPL survived. A later SIGKILL was needed. Trigger time is not stop time; the strict600s end-to-end limit is not certified.",
            "Current source bytes match launch snapshots after the forced stop. This is a post-stop witness, not the in-process final guard or orderly cleanup, neither of which completed.",
            "The later SIGKILL watchdog implementation has not been exercised by a new Julia run. No new Julia process or evaluation is launched by this audit.",
            "No latency gain, FPS, repeated-frame memory bound, VRAM measurement, leak-free behavior, visual parity or completed editor qualification is claimed.",
        ],
    }
    output.write_text(json.dumps(answer, indent=2) + "\n")
    print(json.dumps({"audit_status": answer["audit_status"], "qualification_status": answer["qualification_status"],
        "checks": len(A.CHECKS), "output": str(output), "accepted_final_frames": 1,
        "warm_frames": 0, "cumulative_watchdog_trigger_seconds_only": cumulative_trigger,
        "hard_end_to_end_600_second_limit_certified": False, "target_process_state": state or "absent"}, indent=2))


if __name__ == "__main__":
    main()
