"""Independent audit of the bounded O0 two-profile short pipeline diagnostic.

This does not qualify O2 performance or complete horizon-three memory cycles.
Old partial audit artifacts remain untouched after intentional observer fixes.
"""
from pathlib import Path
import argparse
import importlib.util
import json
import math
import statistics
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
    path = arc / "short" / "short.toml"
    short = C.load(path)
    old = C.load(arc / "full" / "pipeline.toml")
    control_failure = (short["status"] == "failed" and
        "pipeline control check failed: rauh: evicted payload is collectible" in short.get("error", ""))
    a.require(short["status"] == "passed_short_diagnostic" or control_failure,
              "short success or explicitly retained real-control failure")
    a.require(short["opt_level"] == short["inline_enabled"] == 0 and short["threads"] == 1,
              "O0/noinline main-thread diagnostic scope")
    a.require("not optimized timing or horizon-3 memory qualification" in short["scope"],
              "bounded qualification explicit")
    a.require(short.get("source_files_unchanged") is True
              and short.get("source_sha256_before") == short.get("source_sha256_after"),
              "short final in-process source guard")
    old_snapshot = json.loads((arc / "full" / "source-before.json").read_text())
    new_snapshot = json.loads((arc / "short" / "source-before.json").read_text())
    old_sources, new_sources = old_snapshot["guard_sha256"], new_snapshot["guard_sha256"]
    a.require(set(old_sources) == set(new_sources) and len(new_sources) == 287,
              "same complete protected source set across observer fixes")
    changed = sorted(p for p in old_sources if old_sources[p] != new_sources[p])
    expected_changed = sorted(str(Path(short["active_project"]).parent / name)
                              for name in ("pipeline-controls.jl", "validate_pipeline.jl"))
    a.require(changed == expected_changed, "only the two diagnostic observer files changed")
    for source, digest in new_sources.items():
        a.digest(digest, "short protected source digest " + source)
        if args.verify_current:
            a.require(Path(source).is_file() and C.sha(source) == digest,
                      "short current source unchanged " + source)
    if args.verify_current:
        a.require(C.sha(new_snapshot["driver"]) == new_snapshot["driver_sha256"],
                  "short driver unchanged since launch")
    saved_after = arc / "short" / "source-after.json"
    if saved_after.is_file():
        after = json.loads(saved_after.read_text())
        a.require(after["protected_files_unchanged"] is True and after["guard_sha256"] == new_sources,
                  "short saved external closure guard")
    frozen_path = next(p for p in old["source_sha256_before"] if p.endswith("frozen-inputs.bin.toml"))
    frozen = {(r["profile"], r["horizon"]): r for r in C.load(frozen_path)["snapshots"]}
    horizons = (0.0, 0.25, 0.5)
    expected = [(p, c, h) for p in C.PROFILES for c in range(3) for h in horizons]
    frames = short["frames"]
    a.require([(r["profile"], r["trajectory"], r["horizon"]) for r in frames] == expected,
              "eighteen ordered frames over two profiles, three cycles, three horizons")
    warm = [r for r in frames if r["trajectory"] > 0]
    positive = [r for r in warm if r["horizon"] > 0]
    a.require(len(frames) == 18 and len(warm) == 12 and len(positive) == 8,
              "18total/12warm/8positive frame counts")
    runtime_seen, mesh_seen = {}, {}
    warm_compilation = []
    for row in frames:
        key = (row["profile"], row["horizon"])
        label = f"{key} cycle{row['trajectory']}"
        a.require(row["frame_index"] == horizons.index(key[1]), label + ": frame index")
        a.require(row["retained_frames"] == min(2, row["frame_index"] + 1), label + ": frame bound")
        a.require(row["retained_metric_records"] == row["frame_index"] + 1, label + ": metric bound")
        live = row["exact_live_state"]
        C.live(a, live, key, frozen)
        state = tuple(live[k] for k in ("canonical_runtime_sha256", "frozen_source_attributes_sha256",
                                      "architecture_rng_serialized_hex", "simulation_step"))
        a.require(key not in runtime_seen or runtime_seen[key] == state, label + ": runtime repeatability")
        runtime_seen[key] = state
        geometry = row["exact_display_buffers"]
        a.require(geometry["status"] == "exact_frame_match"
                  and (geometry["profile"], geometry["horizon"]) == key, label + ": exact mesh/owner gate")
        a.digest(geometry["mesh_sha256"], label + ": mesh digest")
        C.rng(a, geometry, "reference_geometry_rng_", label + ": independent full geometry RNG")
        a.require(geometry["actual_capture_geometry_rng_directly_observed"] is False,
                  label + ": capture RNG scope explicit")
        a.require(geometry["first_reference_for_horizon"] is (row["trajectory"] == 0),
                  label + ": independent reference cache reuse")
        a.require((row["node_count"], row["mesh_vertices"], row["mesh_faces"]) ==
                  (geometry["node_count"], geometry["vertex_count"], geometry["triangle_count"]),
                  label + ": mesh counts")
        mesh_state = tuple(geometry[k] for k in ("mesh_sha256", "node_count", "vertex_count",
            "triangle_count", "reference_geometry_rng_serialized_hex"))
        a.require(key not in mesh_seen or mesh_seen[key] == mesh_state, label + ": mesh/RNG repeatability")
        mesh_seen[key] = mesh_state
        for phase in C.CORE_PHASES:
            a.metric(row["core_phases"][phase], label + ": " + phase)
        for phase in C.OUTER_PHASES:
            a.metric(row[phase], label + ": " + phase)
        a.metric(row["validation_outside_frame_timers"], label + ": separate diagnostics")
        if row["trajectory"] > 0:
            for phase, metric in list(row["core_phases"].items()) + [(p, row[p]) for p in C.OUTER_PHASES]:
                if metric["compile_seconds"] or metric["recompile_seconds"]:
                    warm_compilation.append({"profile": key[0], "horizon": key[1],
                        "cycle": row["trajectory"], "phase": phase,
                        "compile_seconds": metric["compile_seconds"],
                        "recompile_seconds": metric["recompile_seconds"]})
    a.require(len(runtime_seen) == len(mesh_seen) == 6, "six independent short checkpoints")
    oracle = short["oracle"]
    a.require(oracle["live_check_count"] == 24 and oracle["frame_check_count"] == 18,
              "24live/18frame scientific guards")
    a.require(oracle["independent_reference_reconstructions"] == oracle["independent_runtime_checkpoints"] == 6,
              "six independent mesh/runtime references")
    a.require(oracle["independent_runtime_controllers"] == 0, "short reference controllers closed")
    a.require(oracle["reference_cache_contains_scenes"] is False, "reference mesh cache has no scenes")
    memory_summary = {}
    diagnostic_summaries = {}
    for profile in C.PROFILES:
        info = short["profiles"].get(profile, {})
        cycles = info.get("cycles", [])
        a.require([c["cycle"] for c in cycles] == [0, 1, 2], profile + ": three memory cycles")
        memory_summary[profile] = []
        for cycle in cycles:
            label = f"{profile} cycle{cycle['cycle']}"
            C.live(a, cycle["initial_live_guard"], (profile, 0.0), frozen)
            m = cycle["memory_after_cycle"]
            C.memory(a, m, label + ": memory")
            a.require(m["retained_frames"] == 2 and m["retained_metric_records"] == 3,
                      label + ": bounded retained histories")
            a.require(m["controller_summarysize_bytes"] > 0, label + ": controller byte count")
            lifetime = cycle["buffer_lifetimes_after_gc"]
            a.require([r["frame_index"] for r in lifetime] == [0, 1, 2]
                      and [r["horizon"] for r in lifetime] == list(horizons), label + ": lifetime checkpoint grid")
            a.require([r["retired"] for r in lifetime] == [True, False, False], label + ": one evicted frame")
            a.require(lifetime[0]["vertices_retained"] is False
                      and lifetime[0]["owners_retained"] is False, label + ": evicted arrays collected")
            a.require(all(r["vertices_retained"] is True and r["owners_retained"] is True
                          for r in lifetime[1:]), label + ": retained histories remain live")
            a.require(len(cycle["retired_buffers"]) == 1 and all(r["vertices_collected"]
                and r["owners_collected"] for r in cycle["retired_buffers"]), label + ": strict eviction gate passed")
            a.require(cycle["previous_live_scene_collected"] is True, label + ": previous source scene collected")
            memory_summary[profile].append({"cycle": cycle["cycle"], **{k: m[k] for k in
                ("current_rss_bytes", "julia_gc_live_bytes", "controller_summarysize_bytes")}})
        for field, value in info.get("cleanup", {}).items():
            a.require(value is True, profile + ": cleanup " + field)
        a.require(len(info.get("cleanup", {})) == 6, profile + ": complete cleanup field set")
        collection = info.get("post_scope_collection", {})
        a.require(collection.get("controller_collected") is True and collection.get("initial_scene_collected") is True,
                  profile + ": post-scope controller/source collection")
        a.require(isinstance(collection.get("screen_collected"), bool), profile + ": screen weak reference observation")
        C.memory(a, info.get("post_scope_memory", {}), profile + ": post-scope memory")
        selected = [r for r in positive if r["profile"] == profile]
        diagnostic_summaries[profile] = {}
        for phase in (*C.CORE_PHASES, *C.OUTER_PHASES):
            values = [r["core_phases"][phase] if phase in C.CORE_PHASES else r[phase] for r in selected]
            if values:
                diagnostic_summaries[profile][phase] = {"samples": len(values), **{
                    metric: {"median": statistics.median(r[metric] for r in values),
                             "min": min(r[metric] for r in values),
                             "max": max(r[metric] for r in values)} for metric in C.METRICS}}
        summaries = short.get("warm_positive_horizon_summaries", {}).get(profile, {})
        if selected and summaries:
            for phase in C.CORE_PHASES:
                C.compare_summary(a, summaries[phase], [r["core_phases"][phase] for r in selected], profile + ": " + phase)
            for phase in C.OUTER_PHASES:
                C.compare_summary(a, summaries[phase], [r[phase] for r in selected], profile + ": " + phase)
            values = [r["frame_pipeline_elapsed_seconds"] for r in selected]
            expected_summary = {"samples": 4, "median": statistics.median(values), "min": min(values),
                "max": max(values), "p95_nearest_rank": sorted(values)[math.ceil(0.95 * len(values)) - 1]}
            a.require(summaries["frame_pipeline_elapsed_seconds"] == expected_summary,
                      profile + ": independently recomputed diagnostic elapsed summary")
        else:
            a.require(control_failure and "warm_positive_horizon_summaries" not in short,
                      profile + ": summary generation not reached after control failure")
    controls = short.get("controls", {})
    if control_failure:
        a.require("controls" not in short, "failed controls have no fabricated success receipt")
    else:
        a.require(controls.get("status") == "passed", "both real-worker controls pass")
        a.require([r["profile"] for r in controls.get("profiles", [])] == list(C.PROFILES), "two control profiles")
    control_summary = []
    for control in controls.get("profiles", []):
        profile = control["profile"]
        a.require(control["status"] == "passed" and control["check_count"] == len(control["checks"])
                  and control["check_count"] >= 35, profile + ": complete control assertion coverage")
        a.require(control["evicted_initial_owner_vector_released"] is True,
                  profile + ": real-worker evicted owners released")
        a.require(control["original_scene_released_after_reset"] is True,
                  profile + ": real-worker previous source released")
        a.require(len(control["reset_memory"]) == 4, profile + ": four reset memory observations")
        for reset in control["reset_memory"]:
            a.require(reset["frames"] == reset["metrics"] == 1, profile + ": reset histories bounded")
            for field in ("current_process_rss_bytes", "julia_gc_live_bytes", "controller_summarysize_bytes"):
                a.require(reset[field] > 0, profile + ": reset memory " + field)
        control_summary.append({"profile": profile, "check_count": control["check_count"],
            "screen_collectible_after_scope": control["screen_collectible_after_scope"],
            "controller_collectible_after_scope": control["controller_collectible_after_scope"]})
    if not control_failure:
        a.require(controls.get("check_count") == sum(r["check_count"] for r in controls.get("profiles", [])),
                  "total control assertion count")
    receipts = [C.process_receipt(arc / name / "close-result.json")
                for name in ("kill-probe", "preflight", "full", "lifecycle", "short")]
    for receipt in receipts:
        a.require(receipt["running"] is False, "externally ended process " + receipt["path"])
    own = receipts[-1]
    a.require(own["exitcode"] == (1 if control_failure else 0)
              and own["termsignal"] == 0 and own["timed_out"] is False,
              "short diagnostic exits on declared result before watchdog")
    total = sum(r["elapsed_seconds"] for r in receipts)
    a.require(total <= 600, "all retry children cumulatively below authorized600seconds")
    result = {"status": (("passed_partial_short_evidence_audit" if control_failure else "passed_short_diagnostic_audit")
                         if not a.failures else "failed_short_diagnostic_audit"),
        "qualification": "Bounded O0/noinline horizons0:0.25:0.5 frames and six strict manual memory cycles accepted; real-worker controls failed and full optimized horizon-three pipeline remains unvalidated.",
        "recorded_driver_status": short["status"],
        "recorded_control_failure": short.get("error", "").splitlines()[0] if control_failure else None,
        "checks": a.checks, "failures": a.failures, "short_path": str(path), "short_sha256": C.sha(path),
        "protected_source_changes_from_full": changed, "protected_source_file_count": len(new_sources),
        "current_short_sources_verified": args.verify_current, "total_frames": len(frames),
        "warm_frames": len(warm), "warm_positive_frames": len(positive),
        "completed_short_memory_cycles": sum(len(p.get("cycles", [])) for p in short["profiles"].values()),
        "warm_phase_record_count": 8 * len(warm), "warm_nonzero_compile_phase_records": warm_compilation,
        "memory_cycles": memory_summary, "controls": control_summary,
        "independently_recomputed_O0_positive_horizon_summaries": diagnostic_summaries,
        "external_process_receipts": receipts, "cumulative_external_child_seconds": total,
        "remaining_authorized_child_seconds": 600 - total,
        "limits": ["O0 timings remain diagnostic; they do not establish O2 warm latency or FPS.",
                   "Short horizon0.5 memory/reset observations do not establish stage3 or long-duration RAM/VRAM stability.",
                   "Destroyed-screen object collectability is observational; context/resource registry destruction is a strict lifecycle gate.",
                   "The original failed O2 attempt and original partial audit are preserved as separate evidence.",
                   "Actual capture geometry RNG remains internal; independent reference bytes and unchanged reconstruction source are qualified."]}
    args.output.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    print(json.dumps({"status": result["status"], "checks": a.checks, "failures": a.failures,
                      "output": str(args.output)}))
    return 0 if not a.failures else 1


if __name__ == "__main__":
    sys.exit(main())
