"""Audit Oct23 partial receipts without promoting them to pipeline validation."""
from pathlib import Path
import argparse
import hashlib
import importlib.util
import json
import sys

ARC = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("pipeline_audit", ARC / "audit-pipeline.py")
common = importlib.util.module_from_spec(spec)
spec.loader.exec_module(common)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--archive", type=Path, default=ARC)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--additional-receipt", action="append", default=[])
    parser.add_argument("--lifecycle", type=Path)
    parser.add_argument("--verify-current", action="store_true")
    args = parser.parse_args()
    arc = args.archive.resolve()
    a = common.Audit()
    full_path = arc / "full" / "pipeline.toml"
    preflight_path = arc / "preflight" / "science-preflight.toml"
    full, preflight = common.load(full_path), common.load(preflight_path)
    a.require(full["status"] == "failed", "full pipeline explicitly failed")
    a.require(full["error"] == "pipeline validation: evicted display buffers remain strongly referenced",
              "retention gate is the reported failure")
    a.require(full["source_files_unchanged"] is True
              and full["source_sha256_before"] == full["source_sha256_after"],
              "full in-process final source guard passed")
    a.require(preflight["status"] == "running" and "source_sha256_after" not in preflight,
              "interrupted preflight has no completion or final in-process guard")
    a.require(preflight["opt_level"] == 0 and preflight["inline_enabled"] == 0, "O0 preflight")
    a.require(full["opt_level"] == 2 and full["inline_enabled"] == 1, "O2 full attempt")
    a.require(full["thread_id"] == full["threads"] == 1, "single main-thread graphics child")
    a.require(all(preflight["canonical_smokes"].values())
              and len(preflight["canonical_smokes"]) == 3, "all canonical encoding smokes passed")
    frozen_path = next(p for p in full["source_sha256_before"] if p.endswith("frozen-inputs.bin.toml"))
    frozen_receipt = common.load(frozen_path)
    frozen = {(r["profile"], r["horizon"]): r for r in frozen_receipt["snapshots"]}
    expected_keys = [("rauh", h) for h in common.HORIZONS]
    frames = full["frames"]
    a.require([(r["profile"], r["horizon"]) for r in frames] == expected_keys and len(frames) == 13,
              "one complete Rauh priming trajectory, thirteen checkpoints")
    a.require(all(r["trajectory"] == 0 for r in frames), "no warm frame result")
    full_runtime = {}
    for row in frames:
        key = (row["profile"], row["horizon"])
        common.live(a, row["exact_live_state"], key, frozen)
        full_runtime[key] = row["exact_live_state"]["canonical_runtime_sha256"]
        a.require(row["frame_index"] == common.HORIZONS.index(key[1]), f"{key}: frame index")
        a.require(row["retained_frames"] == min(row["frame_index"] + 1, 2), f"{key}: bounded frame history")
        a.require(row["retained_metric_records"] == row["frame_index"] + 1, f"{key}: bounded metric history")
        for phase in common.CORE_PHASES:
            a.metric(row["core_phases"][phase], f"{key}: {phase}")
        for phase in common.OUTER_PHASES:
            a.metric(row[phase], f"{key}: {phase}")
        a.metric(row["validation_outside_frame_timers"], f"{key}: separate diagnostics")
        mesh = row["exact_display_buffers"]
        a.require(mesh["status"] == "exact_frame_match" and (mesh["profile"], mesh["horizon"]) == key,
                  f"{key}: exact display buffers and ordered ownership")
        a.digest(mesh["mesh_sha256"], f"{key}: mesh digest")
        common.rng(a, mesh, "reference_geometry_rng_", f"{key}: independent reference geometry RNG")
        a.require(mesh["actual_capture_geometry_rng_directly_observed"] is False,
                  f"{key}: geometry RNG evidence scope explicit")
        a.require(mesh["first_reference_for_horizon"] is True, f"{key}: first independent mesh reference")
        a.require((row["node_count"], row["mesh_vertices"], row["mesh_faces"]) ==
                  (mesh["node_count"], mesh["vertex_count"], mesh["triangle_count"]),
                  f"{key}: all mesh counts consistent")
    oracle = full["oracle"]
    a.require(oracle["live_check_count"] == 14 and oracle["frame_check_count"] == 13,
              "fourteen live and thirteen exact frame checks")
    a.require(oracle["independent_runtime_checkpoints"] == oracle["independent_reference_reconstructions"] == 13,
              "thirteen independent runtime/mesh references")
    a.require(oracle["independent_runtime_controllers"] == 0, "reference controllers closed")
    a.require(oracle["reference_cache_contains_scenes"] is False, "numeric reference cache has no live scenes")
    a.require(oracle["frozen_scene_count"] == 26 and oracle["prior_exact_pair_count"] == 104,
              "full frozen grid and previous geometry qualification retained separately")
    a.require(set(full["profiles"]) == {"rauh"}, "Merisier graphics attempt not reached")
    a.require(full["profiles"]["rauh"]["cycles"] == [], "no completed multi-cycle memory record")
    cleanup = full["profiles"]["rauh"]["cleanup"]
    for field in ("controller_closed", "listeners_disconnected", "screen_destroyed"):
        a.require(cleanup[field] is True, "failed full attempt cleanup: " + field)
    a.require(cleanup["screens_after"] == full["profiles"]["rauh"]["screens_before"] == 0,
              "owned graphics screen removed on failure")
    a.require(full["warm_positive_horizon_summaries"] == {}, "no unsupported warm performance summary")
    a.require("controls" not in full, "full real-worker controls not reached")
    expected_preflight = [("rauh", 1, h) for h in common.HORIZONS] + [
        ("rauh", 2, h) for h in common.HORIZONS[:9]]
    rows = preflight["rows"]
    a.require([(r["profile"], r["cycle"], r["horizon"]) for r in rows] == expected_preflight,
              "twenty-two accepted O0 checkpoints through reset horizon2")
    for row in rows:
        key = (row["profile"], row["horizon"])
        common.live(a, row, key, frozen)
        a.require(row["canonical_runtime_sha256"] == full_runtime[key], f"{key}: independent O0/O2 runtime equality")
    lifecycle_summary = None
    snapshot_counts = {}
    guarded_runs = ["preflight", "full"]
    if args.lifecycle:
        lifecycle_path = args.lifecycle.resolve()
        lifecycle = common.load(lifecycle_path)
        a.require(lifecycle["status"] == "completed_with_control_failure",
                  "lifecycle explicitly records its failed real-control gate")
        a.require("evicted payload is collectible" in lifecycle.get("controls_error", ""),
                  "lifecycle real-control retention failure retained")
        a.require(lifecycle["opt_level"] == 0 and lifecycle["threads"] == 1,
                  "lifecycle diagnostic is O0 on one thread, no performance claim")
        buffers = lifecycle["buffers"]
        buffer_path = lifecycle_path.parent / "buffers.toml"
        a.require(buffers == common.load(buffer_path), "embedded and standalone buffer receipts agree")
        a.require(buffers["status"] == "completed_observation" and buffers["inline_enabled"] == 0,
                  "synthetic buffer diagnostic scope/optimization level")
        a.require(buffers["retained_history_frames"] == 2 and buffers["retained_metric_records"] == 3,
                  "synthetic controller histories bounded")
        expected_phases = ["six_published_before_close", "after_reset_with_viewer_retained",
                           "after_close_with_viewer_retained", "after_scope_release"]
        observations = buffers["observations"]
        a.require([r["phase"] for r in observations] == expected_phases,
                  "four synthetic retention observation phases")
        for phase_index, observation in enumerate(observations):
            rows = observation["buffers"]
            a.require([r["index"] for r in rows] == list(range(7)),
                      observation["phase"] + ": initial real empty plus six synthetic meshes")
            for row in rows:
                alive = phase_index == 0 and row["index"] in (5, 6)
                a.require(row["vertices_retained"] is alive and row["owners_retained"] is alive,
                          f"{observation['phase']}: buffer pair{row['index']} retention")
                a.require(row["owners_mutable"] is True and row["vertices_mutable"] is True,
                          observation["phase"] + ": observed arrays are mutable")
            expected_retained = 2 if phase_index == 0 else 0
            a.require(observation["retained_vertex_vectors"] == observation["retained_owner_vectors"]
                      == expected_retained, observation["phase"] + ": retained totals")
            a.require(observation["gc_live_bytes"] > 0 and observation["cumulative_peak_rss_bytes"] > 0,
                      observation["phase"] + ": labeled memory observations")
        closing = buffers["close"]
        for field in ("controller_closed", "listeners_cleared", "screen_closed",
                      "screen_destroyed", "screen_registry_restored"):
            a.require(closing[field] is True, "synthetic close: " + field)
        a.require(closing["retained_history_frames"] == closing["retained_metric_records"] == 0,
                  "synthetic close clears controller histories")
        a.require(buffers["controller_collected_after_scope"] is True,
                  "synthetic controller collectible after scope")
        a.require(buffers["screen_collected_after_scope"] is False
                  and buffers["current_figure_is_closed_viewer_figure"] is True,
                  "retained screen/latest Figure observation explicit, no zero-screen-retention claim")
        lifecycle_summary = {"path": str(lifecycle_path), "sha256": common.sha(lifecycle_path),
            "status": lifecycle["status"], "control_failure": lifecycle["controls_error"].splitlines()[0],
            "synthetic_observation_phases": expected_phases,
            "synthetic_controller_collected": True, "synthetic_screen_collected": False,
            "qualification": "Synthetic publication/reset/close buffer observations passed; real-worker Rauh controls stopped at owner retention assertion. No complete worker lifecycle qualification."}
        if lifecycle_path.parent.parent == arc:
            guarded_runs.append(lifecycle_path.parent.name)
    for name in guarded_runs:
        snapshot = json.loads((arc / name / "source-before.json").read_text())
        a.digest(snapshot["driver_sha256"], name + ": external driver hash")
        if args.verify_current:
            a.require(common.sha(snapshot["driver"]) == snapshot["driver_sha256"], name + ": driver unchanged")
            for path, digest in snapshot["guard_sha256"].items():
                a.require(Path(path).is_file() and common.sha(path) == digest,
                          name + ": external source unchanged " + path)
        after_path = arc / name / "source-after.json"
        if after_path.is_file():
            observed_after = json.loads(after_path.read_text())
            a.require(observed_after["protected_files_unchanged"] is True
                      and observed_after["guard_sha256"] == snapshot["guard_sha256"]
                      and observed_after["protected_file_count"] == len(snapshot["guard_sha256"]),
                      name + ": saved external closure source guard")
        snapshot_counts[name] = len(snapshot["guard_sha256"])
    receipts = [common.process_receipt(arc / name / "close-result.json")
                for name in ("kill-probe", "preflight", "full")]
    receipts.extend(common.process_receipt(p) for p in args.additional_receipt)
    for receipt in receipts:
        a.require(receipt["running"] is False, "ended process: " + receipt["path"])
    probe, interrupted, failed = receipts[:3]
    a.require(probe["timed_out"] is True and probe["termsignal"] == 9
              and probe["elapsed_seconds"] <= 6, "SIGKILL deadline probe terminates below cap6")
    a.require(interrupted["timed_out"] is True and interrupted["termsignal"] == 9
              and interrupted["elapsed_seconds"] <= 110, "preflight process terminated below cap110")
    a.require(failed["timed_out"] is False and failed["termsignal"] == 0
              and failed["exitcode"] == 1, "full process exits on failed retention assertion")
    total = sum(r["elapsed_seconds"] for r in receipts)
    a.require(total <= 600, "cumulative external process elapsed below600")
    result = {"status": "passed_partial_evidence_audit" if not a.failures else "failed_partial_evidence_audit",
              "qualification": "Full pipeline remains unvalidated: retention gate failed; Merisier graphics, warm timing, multi-cycle memory and full controls were not reached in the full attempt.",
              "checks": a.checks, "failures": a.failures,
              "accepted_graphics_frames": 13, "accepted_O0_scientific_checks": len(rows),
              "warm_graphics_frames": 0, "completed_memory_cycles": 0,
              "cumulative_external_child_seconds": total,
              "remaining_authorized_child_seconds": 600 - total,
              "external_process_receipts": receipts, "external_source_guard_file_counts": snapshot_counts,
              "current_external_sources_verified": args.verify_current,
              "lifecycle_diagnostic": lifecycle_summary,
              "artifacts": {str(p): common.sha(p) for p in (full_path, preflight_path,
                  arc / "full" / "source-before.json", arc / "preflight" / "source-before.json")},
              "limits": ["An audit pass confirms partial evidence integrity, not pipeline validation.",
                         "Priming frame times include compilation and cannot establish warmed latency.",
                         "External current-file checks do not replace the preflight's missing final in-process guard.",
                         "Geometry RNG is independently checked via reconstructed reference bytes, not instrumented inside actual capture."]}
    args.output.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    print(json.dumps({"status": result["status"], "checks": a.checks,
                      "failures": a.failures, "output": str(args.output)}))
    return 0 if not a.failures else 1


if __name__ == "__main__":
    sys.exit(main())
