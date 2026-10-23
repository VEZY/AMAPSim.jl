"""Audit final two-profile O0 controls after the worker-scope retention fix."""
from pathlib import Path
import argparse
import importlib.util
import json
import sys

ARC = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("pipeline_audit", ARC / "audit-pipeline.py")
C = importlib.util.module_from_spec(spec)
spec.loader.exec_module(C)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--archive", type=Path, default=ARC)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--verify-current", action="store_true")
    args = parser.parse_args()
    arc = args.archive.resolve()
    a = C.Audit()
    run = arc / "final-controls"
    path = run / "controls.toml"
    report = C.load(path)
    short = C.load(arc / "short" / "short.toml")
    a.require(short["status"] == "failed" and "evicted payload is collectible" in short["error"],
              "previous short attempt retains its actual real-control failure")
    a.require(len(short["frames"]) == 18 and sum(len(p["cycles"]) for p in short["profiles"].values()) == 6,
              "previous accepted manual scientific/memory scope preserved separately")
    a.require(report["status"] == "passed", "final controls completion marker")
    a.require([p["profile"] for p in report["profiles"]] == list(C.PROFILES), "Rauh then Merisier control profiles")
    a.require(report["check_count"] == sum(p["check_count"] for p in report["profiles"]),
              "control assertion count matches profiles")
    # The assertion labels establish that the real callbacks, worker, history,
    # full RNG equality and shutdown gates all ran, not a synthetic replacement.
    required = {
        "real worker task is active", "seven viewer-owned callbacks registered",
        "initial capture retained once", "Step advances one complete target",
        "history selects latest frame", "history does not rewind live model",
        "history preserves complete architecture RNG", "playback reuses one plot",
        "history evicts beyond two frames", "evicted payload is collectible",
        "Reset starts a fresh stopped run", "Reset drops prior frame and metric history",
        "Play remains active before terminal target", "Pause callback acknowledges stopped playback",
        "Pause retains the accepted complete-step boundary", "profile menu rebuilds selected model",
        "profile change keeps one plot", "ten queued reset requests coalesce to latest",
        "all reset generations advance monotonically", "worker terminates without failure",
        "controller closed and idle", "closed controller clears bounded histories",
        "owned listener handles cleared", "every owned callback is disconnected",
        "screen is closed", "owned screen removed from global screen registries",
        "unrelated screen registries preserved exactly", "screen scene and render caches cleared",
        "screen has no render task",
    }
    expected_resets = ["reset_button", "profile_menu", "profile_menu_return", "coalesced_reset_requests"]
    required.update(label + suffix for label in expected_resets for suffix in
                    (" preserves frame bound", " preserves metric bound"))
    profile_summary = []
    for profile in report["profiles"]:
        label = profile["profile"]
        a.require(profile["status"] == "passed" and profile["check_count"] == len(profile["checks"]),
                  label + ": profile assertion count/status")
        a.require(set(profile["checks"]) == required and len(profile["checks"]) == len(required),
                  label + ": every real-control/lifecycle gate exactly once")
        a.require(profile["evicted_initial_owner_vector_released"] is True,
                  label + ": initial history owner vector collectible after eviction")
        a.require(profile["original_scene_released_after_reset"] is True,
                  label + ": original scientific scene released after Reset")
        resets = profile["reset_memory"]
        a.require([r["label"] for r in resets] == expected_resets, label + ": four reset memory observations")
        a.require(all(left["generation"] < right["generation"] for left, right in zip(resets, resets[1:])),
                  label + ": reset generations strictly increase")
        for reset in resets:
            a.require(reset["frames"] == reset["metrics"] == 1, label + ": reset clears old histories")
            for field in ("current_process_rss_bytes", "julia_gc_live_bytes", "process_cumulative_peak_rss_bytes",
                          "controller_summarysize_bytes", "retained_frame_summarysize_bytes",
                          "retained_metric_summarysize_bytes"):
                a.require(isinstance(reset[field], int) and reset[field] > 0, label + ": reset " + field)
        a.require(isinstance(profile["screen_collectible_after_scope"], bool)
                  and isinstance(profile["controller_collectible_after_scope"], bool),
                  label + ": weak references explicitly observed")
        a.require(profile["controller_collectible_after_scope"] is True,
                  label + ": closed real-worker controller collectible")
        profile_summary.append({"profile": label, "check_count": profile["check_count"],
            "screen_collectible_after_scope": profile["screen_collectible_after_scope"],
            "controller_collectible_after_scope": profile["controller_collectible_after_scope"],
            "makie_current_figure_retains_owned_closed_figure":
                profile["makie_current_figure_retains_owned_closed_figure"],
            "reset_memory_observation_count": len(resets)})
    old = json.loads((arc / "short" / "source-before.json").read_text())
    new = json.loads((run / "source-before.json").read_text())
    a.require(set(old["guard_sha256"]) == set(new["guard_sha256"]) and len(new["guard_sha256"]) == 287,
              "same287protected source files across worker fix")
    changed = sorted(p for p in old["guard_sha256"] if old["guard_sha256"][p] != new["guard_sha256"][p])
    expected_viewer = str(Path(short["active_project"]).parent / "viewer.jl")
    a.require(changed == [expected_viewer], "short-to-final changes only viewer worker lifetime scope")
    a.require("-O0" in new["flags"] and "--inline=no" in new["flags"]
              and "--threads=1" in new["flags"], "bounded O0/noinline single-thread child flags")
    if args.verify_current:
        a.require(C.sha(new["driver"]) == new["driver_sha256"], "final controls driver unchanged")
        for source, digest in new["guard_sha256"].items():
            a.require(Path(source).is_file() and C.sha(source) == digest, "current final guarded file " + source)
    after_path = run / "source-after.json"
    if after_path.is_file():
        after = json.loads(after_path.read_text())
        a.require(after["protected_files_unchanged"] is True and after["guard_sha256"] == new["guard_sha256"],
                  "saved final external closure guard")
    receipts = [C.process_receipt(arc / name / "close-result.json") for name in
                ("kill-probe", "preflight", "full", "lifecycle", "short", "final-controls")]
    for receipt in receipts:
        a.require(receipt["running"] is False, "ended child " + receipt["path"])
    own = receipts[-1]
    a.require(own["exitcode"] == own["termsignal"] == 0 and own["timed_out"] is False
              and own["elapsed_seconds"] <= 70, "final controls clean exit below70second cap")
    total = sum(r["elapsed_seconds"] for r in receipts)
    a.require(total <= 600, "all retry children cumulatively below600seconds")
    result = {"status": "passed_controls_evidence_audit" if not a.failures else "failed_controls_evidence_audit",
        "qualification": "Both real-worker profile controls and lifecycle gates pass on short horizon0.5 at O0; full optimized horizon-three pipeline remains unvalidated.",
        "checks": a.checks, "failures": a.failures, "report_path": str(path), "report_sha256": C.sha(path),
        "control_assertions": report["check_count"], "profiles": profile_summary,
        "protected_source_changes_from_short": changed,
        "current_final_sources_verified": args.verify_current,
        "external_process_receipts": receipts, "cumulative_external_child_seconds": total,
        "remaining_authorized_child_seconds": 600 - total,
        "limits": ["No additional scientific trajectories or geometry timings run in this control-only child.",
                   "History RNG preservation is the executed full-RNG-object equality gate; 18 prior manual frames retain their serialized-RNG qualification separately.",
                   "Destroyed screen object collectability remains observational; required registry/resource/callback/task cleanup gates passed.",
                   "Short control cycles do not establish long-duration RAM/VRAM stability or O2 performance."]}
    args.output.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    print(json.dumps({"status": result["status"], "checks": a.checks, "failures": a.failures,
                      "output": str(args.output)}))
    return 0 if not a.failures else 1


if __name__ == "__main__":
    sys.exit(main())
