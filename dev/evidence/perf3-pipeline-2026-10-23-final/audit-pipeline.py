"""Independently audit a completed PERF-3 pipeline receipt; never run Julia.

Usage: python3 audit-pipeline.py --pipeline RUN/pipeline.toml --output audit.json
  --budget-receipt PROBE/close-result.json --budget-receipt PREFLIGHT/close-result.json
  --budget-receipt RUN/close-result.json [--preflight PREFLIGHT/science-preflight.toml]
  [--verify-current]

A partial scientific preflight is reported separately. Successful full-pipeline
qualification requires its own complete grid and lifecycle gates regardless.
"""
from pathlib import Path
import argparse
import hashlib
import json
import math
import re
import statistics
import sys
import tomllib

PROFILES = ("rauh", "merisier")
HORIZONS = tuple(i / 4 for i in range(13))
METRICS = ("seconds", "compile_seconds", "recompile_seconds", "allocated_bytes",
           "allocation_count", "gc_seconds")
CORE_PHASES = ("simulation", "snapshot_copy", "geometry", "mesh", "cpu_buffers")
OUTER_PHASES = ("engine_call_including_nested_core_phases", "publication_call",
                "synchronized_render_and_readback")
HEX64 = re.compile(r"^[0-9a-f]{64}$")


class Audit:
    def __init__(self):
        self.checks = 0
        self.failures = []

    def require(self, condition, label):
        self.checks += 1
        if not condition:
            self.failures.append(label)

    def digest(self, value, label):
        self.require(isinstance(value, str) and bool(HEX64.fullmatch(value)), label)

    def metric(self, row, label, warm=False):
        self.require(isinstance(row, dict), label + ": metric table")
        for key in METRICS:
            value = row.get(key)
            self.require(isinstance(value, (int, float)) and not isinstance(value, bool)
                         and math.isfinite(value) and value >= 0, label + ": " + key)
        if warm:
            self.require(row.get("compile_seconds") == row.get("recompile_seconds") == 0,
                         label + ": no warm compilation")


def load(path):
    with Path(path).open("rb") as stream:
        return tomllib.load(stream)


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def process_receipt(path):
    parsed = json.loads(Path(path).read_text())
    text = "\n".join(item.get("text", "") for item in parsed["result"]["content"])
    patterns = {"elapsed_seconds": r"elapsed_seconds\s*=\s*([0-9.eE+-]+)",
                "running": r"running\s*=\s*(true|false)",
                "exitcode": r"exitcode\s*=\s*(-?\d+)",
                "termsignal": r"termsignal\s*=\s*(-?\d+)",
                "timed_out": r"timed_out\s*=\s*(true|false)"}
    result = {"path": str(Path(path).resolve()), "sha256": sha(path)}
    for key, pattern in patterns.items():
        found = re.search(pattern, text)
        if not found:
            raise ValueError(f"missing {key} in process receipt {path}")
        raw = found.group(1)
        result[key] = (raw == "true" if key in ("running", "timed_out") else
                       float(raw) if key == "elapsed_seconds" else int(raw))
    return result


def rng(audit, row, prefix, label):
    raw = row.get(prefix + "serialized_hex")
    digest = row.get(prefix + "sha256")
    audit.digest(digest, label + ": digest")
    try:
        decoded = bytes.fromhex(raw)
        valid = bool(decoded) and hashlib.sha256(decoded).hexdigest() == digest
    except (TypeError, ValueError):
        valid = False
    audit.require(valid, label + ": full serialized bytes/digest")
    return raw


def live(audit, row, key, frozen):
    audit.require(row.get("status") == "exact_live_match", f"live {key}: exact status")
    audit.require((row.get("profile"), row.get("horizon")) == key, f"live {key}: identity")
    for field in ("canonical_runtime_sha256", "reference_canonical_runtime_sha256",
                  "frozen_source_attributes_sha256"):
        audit.digest(row.get(field), f"live {key}: {field}")
    fingerprint = ("source_parameters_rng_step_sha256" if "source_parameters_rng_step_sha256" in row
                   else "source_runtime_sha256")
    audit.digest(row.get(fingerprint), f"live {key}: {fingerprint}")
    if fingerprint == "source_parameters_rng_step_sha256":
        audit.require(row.get("historical_raw_runtime_repr_observed") is False,
                      f"live {key}: redundant raw status print honestly unobserved")
        audit.require("historical_raw_runtime_repr_matches" not in row,
                      f"live {key}: no fabricated raw status equality result")
        audit.digest(row.get("historical_raw_runtime_repr_sha256"), f"live {key}: historic digest provenance")
    audit.require(row.get("canonical_runtime_sha256") == row.get("reference_canonical_runtime_sha256"),
                  f"live {key}: independent structural runtime")
    audit.require(row.get("canonical_runtime_status_property_count", 0) > 0,
                  f"live {key}: status property coverage")
    audit.require(isinstance(row.get("simulation_step"), int) and row["simulation_step"] >= 1,
                  f"live {key}: simulation step")
    raw = rng(audit, row, "architecture_rng_", f"live {key} architecture RNG")
    expected = frozen[key]
    audit.require(raw == expected["architecture_rng_serialized_hex"], f"live {key}: frozen full RNG")
    audit.require(row.get("architecture_rng_sha256") == expected["architecture_rng_sha256"],
                  f"live {key}: frozen RNG digest")


def memory(audit, row, label, controller=False):
    for field in ("current_rss_bytes", "cumulative_peak_rss_bytes", "julia_gc_live_bytes"):
        audit.require(isinstance(row.get(field), int) and row[field] > 0, label + ": " + field)
    audit.require(row.get("current_rss_source") == "macOS ps RSS KiB * 1024", label + ": RSS units")
    audit.metric(row.get("full_gc_observation", {}), label + ": forced GC")
    if controller:
        audit.require(isinstance(row.get("controller_summarysize_bytes"), int)
                      and row["controller_summarysize_bytes"] > 0, label + ": controller size")
        audit.require(row.get("retained_frames") == 2, label + ": two retained frames")
        audit.require(row.get("retained_metric_records") == 13, label + ": thirteen metric records")


def compare_summary(audit, reported, rows, label):
    audit.require(reported.get("samples") == len(rows), label + ": sample count")
    for field in METRICS:
        values = [row[field] for row in rows]
        summary = reported.get(field, {})
        for name, expected in (("median", statistics.median(values)),
                               ("min", min(values)), ("max", max(values))):
            audit.require(summary.get(name) == expected, f"{label}: {field}/{name}")
    expected_p95 = sorted(row["seconds"] for row in rows)[math.ceil(0.95 * len(rows)) - 1]
    audit.require(reported.get("seconds", {}).get("p95_nearest_rank") == expected_p95,
                  label + ": p95 seconds")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--pipeline", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--preflight")
    parser.add_argument("--figure-probe")
    parser.add_argument("--baseline-pipeline")
    parser.add_argument("--budget-receipt", action="append", default=[])
    parser.add_argument("--budget-seconds", type=float, default=600)
    parser.add_argument("--verify-current", action="store_true")
    args = parser.parse_args()
    audit = Audit()
    path = Path(args.pipeline).resolve()
    report = load(path)
    audit.require(report.get("status") == "passed_complete_pipeline", "full pipeline completion marker")
    audit.require(report.get("opt_level") == 2 and report.get("inline_enabled") == 1,
                  "ordinary O2 and inlining")
    audit.require(report.get("thread_id") == report.get("threads") == 1, "serial main-thread child")
    audit.require(report.get("profile_order") == list(PROFILES), "profile order")
    audit.require(report.get("targets") == list(HORIZONS), "thirteen-horizon grid")
    audit.require(report.get("seed") == 1 and report.get("geometry_seed") == 0, "fixed seeds")
    audit.require(report.get("warm_cycles_per_profile") == 2, "two warm cycles per profile")
    before, after = report.get("source_sha256_before", {}), report.get("source_sha256_after", {})
    audit.require(before == after and report.get("source_files_unchanged") is True and len(before) >= 11,
                  "complete in-process source guard")
    for source_path, digest in before.items():
        audit.digest(digest, "guard digest " + source_path)
        if args.verify_current:
            audit.require(Path(source_path).is_file() and sha(source_path) == digest,
                          "current guarded file " + source_path)
    frozen_paths = [p for p in before if p.endswith("frozen-inputs.bin.toml")]
    audit.require(len(frozen_paths) == 1, "one frozen preparation receipt")
    frozen_path = frozen_paths[0]
    frozen_receipt = load(frozen_path)
    frozen = {(r["profile"], r["horizon"]): r for r in frozen_receipt["snapshots"]}
    audit.require(set(frozen) == {(p, h) for p in PROFILES for h in HORIZONS}, "26 frozen checkpoints")
    oracle = report.get("oracle", {})
    audit.require(oracle.get("frozen_metadata_sha256") == before[frozen_path], "frozen receipt bound by oracle")
    audit.require(oracle.get("frozen_scene_count") == 26 and oracle.get("prior_exact_pair_count") == 104,
                  "frozen/prior comparison coverage")
    audit.require(oracle.get("frame_check_count") == 78 and oracle.get("live_check_count") == 84,
                  "78 frame and 84 scientific live checks")
    audit.require(oracle.get("independent_reference_reconstructions") == 26
                  and oracle.get("independent_runtime_checkpoints") == 26, "26 independent mesh/runtime references")
    audit.require(oracle.get("reference_cache_contains_scenes") is False, "reference mesh cache has no scenes")
    audit.require(oracle.get("independent_runtime_controllers") == 0, "reference controllers closed")
    frames = report.get("frames", [])
    expected_grid = [(p, c, h) for p in PROFILES for c in range(3) for h in HORIZONS]
    observed_grid = [(r["profile"], r["trajectory"], r["horizon"]) for r in frames]
    audit.require(observed_grid == expected_grid and len(frames) == 78, "exact ordered 78-frame grid")
    warm = [r for r in frames if r["trajectory"] > 0]
    positive = [r for r in warm if r["horizon"] > 0]
    audit.require(len(warm) == 52 and len(positive) == 48, "52 warm and 48 warm positive-horizon frames")
    seen_live, seen_mesh = {}, {}
    for row in frames:
        key = (row["profile"], row["horizon"])
        label = f"{key} cycle{row['trajectory']}"
        is_warm = row["trajectory"] > 0
        audit.require(row.get("frame_index") == HORIZONS.index(key[1]), label + ": frame index")
        audit.require(row.get("retained_frames") == min(row["frame_index"] + 1, 2), label + ": frame bound")
        audit.require(row.get("retained_metric_records") == row["frame_index"] + 1, label + ": metric bound")
        for phase in CORE_PHASES:
            audit.metric(row["core_phases"][phase], label + ": " + phase, warm=is_warm)
        for phase in OUTER_PHASES:
            audit.metric(row[phase], label + ": " + phase, warm=is_warm)
        audit.metric(row["validation_outside_frame_timers"], label + ": diagnostics excluded")
        audit.require(isinstance(row.get("frame_pipeline_elapsed_seconds"), (int, float))
                      and row["frame_pipeline_elapsed_seconds"] > 0, label + ": elapsed")
        live(audit, row["exact_live_state"], key, frozen)
        state = row["exact_live_state"]
        stable = tuple(state[k] for k in ("canonical_runtime_sha256", "frozen_source_attributes_sha256",
                       "architecture_rng_serialized_hex", "simulation_step"))
        audit.require(key not in seen_live or stable == seen_live[key], label + ": runtime repeatability")
        seen_live[key] = stable
        geometry = row["exact_display_buffers"]
        audit.require(geometry.get("status") == "exact_frame_match"
                      and (geometry.get("profile"), geometry.get("horizon")) == key,
                      label + ": exact mesh/owners status")
        audit.digest(geometry.get("mesh_sha256"), label + ": mesh digest")
        raw_rng = rng(audit, geometry, "reference_geometry_rng_", label + ": reference geometry RNG")
        audit.require(geometry.get("actual_capture_geometry_rng_directly_observed") is False,
                      label + ": internal geometry RNG scope honest")
        audit.require(geometry.get("first_reference_for_horizon") is (row["trajectory"] == 0),
                      label + ": reference cache reuse")
        audit.require(row.get("node_count") == geometry.get("node_count"), label + ": node count")
        audit.require(row.get("mesh_vertices") == geometry.get("vertex_count"), label + ": vertex count")
        audit.require(row.get("mesh_faces") == geometry.get("triangle_count"), label + ": triangle/owner count")
        stable_mesh = (geometry["mesh_sha256"], geometry["node_count"], geometry["vertex_count"],
                       geometry["triangle_count"], raw_rng)
        audit.require(key not in seen_mesh or stable_mesh == seen_mesh[key], label + ": mesh/RNG repeatability")
        seen_mesh[key] = stable_mesh
    audit.require(len(seen_live) == len(seen_mesh) == 26, "complete repeatability key coverage")
    memory_cycles = {}
    for profile in PROFILES:
        info = report["profiles"][profile]
        audit.require(info.get("profile") == profile and info.get("worker") is False
                      and info.get("renderloop") is False, profile + ": serial manual driver")
        audit.metric(info["create_viewer"], profile + ": viewer creation")
        cycles = info["cycles"]
        audit.require([c["cycle"] for c in cycles] == [0, 1, 2], profile + ": memory cycle grid")
        plots = []
        for cycle in cycles:
            label = f"{profile} cycle{cycle['cycle']} memory"
            memory(audit, cycle["memory_after_cycle"], label, controller=True)
            live(audit, cycle["initial_live_guard"], (profile, 0.0), frozen)
            audit.require(cycle["initial_live_guard"]["canonical_runtime_sha256"] == seen_live[(profile, 0.0)][0],
                          label + ": reset runtime equals frame-zero runtime")
            lifetime_rows = cycle.get("buffer_lifetimes_after_gc", [])
            audit.require([(r.get("frame_index"), r.get("horizon")) for r in lifetime_rows] ==
                          list(enumerate(HORIZONS)), label + ": complete per-horizon lifetime grid")
            for index, lifetime in enumerate(lifetime_rows):
                retired = index < 11
                audit.require(lifetime.get("retired") is retired, label + f": retired classification {index}")
                for field in ("vertices_mutable", "owners_mutable"):
                    audit.require(lifetime.get(field) is True, label + f": observable mutable {field} {index}")
                for field in ("vertices_retained", "owners_retained"):
                    audit.require(isinstance(lifetime.get(field), bool), label + f": boolean {field} {index}")
                    if retired:
                        audit.require(lifetime.get(field) is False, label + f": retired {field} {index}")
            audit.require(cycle.get("retained_retired_vertex_vectors") ==
                          cycle.get("retained_retired_owner_vectors") == 0,
                          label + ": no retired vertex or owner vectors")
            audit.require(cycle.get("evicted_buffer_pairs_collected") == 11, label + ": evicted buffers collectible")
            audit.require(cycle.get("previous_live_scene_collected") is True, label + ": previous scene collectible")
            plots.append(cycle["plot_count"])
        audit.require(len(set(plots)) == 1 and plots[0] > 0, profile + ": constant plot count")
        cleanup = info["cleanup"]
        for field in ("controller_closed", "listeners_disconnected", "screen_destroyed",
                      "render_resources_released", "unrelated_screen_registries_preserved"):
            audit.require(cleanup.get(field) is True, profile + ": " + field)
        audit.require(cleanup.get("screens_after") == info.get("screens_before"), profile + ": screen registry baseline")
        closed = info.get("lifetimes_after_close", {})
        released = info.get("lifetimes_after_figure_replacement", {})
        replacement = info.get("figure_replacement", {})
        for field in ("controller_collected", "source_scene_collected", "figure_scene_collected",
                      "screen_collected", "current_figure_is_owned"):
            audit.require(isinstance(closed.get(field), bool), profile + ": after-close observed " + field)
        for field in ("controller_collected", "source_scene_collected"):
            audit.require(closed.get(field) is True, profile + ": closed immediate " + field)
        audit.require(closed.get("screen_collected") is True or closed.get("current_figure_is_owned") is True,
                      profile + ": Screen object retention limited to owned latest Figure")
        audit.require(replacement.get("replaced_owned_current_figure") is closed.get("current_figure_is_owned"),
                      profile + ": replace current Figure only when owned")
        audit.require(replacement.get("unrelated_current_figure_preserved") is (not closed.get("current_figure_is_owned")),
                      profile + ": unrelated current Figure never replaced")
        if closed.get("current_figure_is_owned"):
            audit.require(closed.get("figure_scene_collected") is False,
                          profile + ": latest Figure scene alive before replacement")
        for field in ("controller_collected", "source_scene_collected", "figure_scene_collected", "screen_collected"):
            audit.require(released.get(field) is True, profile + ": strict collection after replacement " + field)
        audit.require(released.get("current_figure_is_owned") is False,
                      profile + ": replaced Figure is no longer current")
        audit.require(info.get("closed_controller_scene_screen_collected") is True and
                      info.get("closed_figure_scene_screen_collected_after_replacement") is True,
                      profile + ": complete Figure/source/controller/Screen release gate")
        memory(audit, info["memory_after_close_before_figure_replacement"], profile + ": memory before Figure replacement")
        memory(audit, info["memory_after_close_and_release"], profile + ": memory after Figure replacement")
        png = Path(info["diagnostic_png_outside_timers"])
        audit.require(png.is_file() and png.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n", profile + ": diagnostic PNG")
        memory_cycles[profile] = [{"cycle": c["cycle"], **{k: c["memory_after_cycle"][k] for k in
            ("current_rss_bytes", "julia_gc_live_bytes", "controller_summarysize_bytes")}} for c in cycles]
        summary = report["warm_positive_horizon_summaries"][profile]
        selected = [r for r in positive if r["profile"] == profile]
        for phase in CORE_PHASES:
            compare_summary(audit, summary[phase], [r["core_phases"][phase] for r in selected], profile + ": " + phase)
        for phase in OUTER_PHASES:
            compare_summary(audit, summary[phase], [r[phase] for r in selected], profile + ": " + phase)
        elapsed = [r["frame_pipeline_elapsed_seconds"] for r in selected]
        audit.require(summary["frame_pipeline_elapsed_seconds"] == {"samples": 24,
            "median": statistics.median(elapsed), "min": min(elapsed), "max": max(elapsed),
            "p95_nearest_rank": sorted(elapsed)[math.ceil(0.95 * len(elapsed)) - 1]},
            profile + ": independently recomputed total elapsed summary")
    controls = report["controls"]
    audit.require(controls.get("status") == "passed", "both real-worker control lifecycles completed")
    audit.require([p["profile"] for p in controls["profiles"]] == list(PROFILES), "control profile order")
    for control in controls["profiles"]:
        profile = control["profile"]
        audit.require(control.get("status") == "passed" and control.get("check_count") == len(control["checks"]),
                      profile + ": controls assertion count")
        audit.require(control.get("check_count") == 37, profile + ": all37 controls assertion coverage")
        audit.require(control.get("evicted_initial_owner_vector_released") is True,
                      profile + ": worker-evicted owner buffer released")
        audit.require(control.get("original_scene_released_after_reset") is True,
                      profile + ": worker-reset source released")
        audit.require(len(control["reset_memory"]) == 4, profile + ": all four reset memory observations")
        for reset in control["reset_memory"]:
            audit.require(reset.get("frames") == reset.get("metrics") == 1, profile + ": reset histories bounded")
            for field in ("current_process_rss_bytes", "julia_gc_live_bytes", "controller_summarysize_bytes"):
                audit.require(reset.get(field, 0) > 0, profile + ": control reset " + field)
        # These weak references are explicitly observational in the protocol;
        # required task/callback/registry and direct lifecycle gates are above.
        for field in ("screen_collectible_after_scope", "controller_collectible_after_scope"):
            audit.require(isinstance(control.get(field), bool), profile + ": observational " + field)
    audit.require(controls.get("check_count") == sum(p["check_count"] for p in controls["profiles"]) == 74,
                  "combined74 control assertion count")
    baseline_pipeline = None
    if args.baseline_pipeline:
        baseline = load(args.baseline_pipeline)
        baseline_rows = baseline.get("frames", [])
        audit.require([(r.get("profile"), r.get("trajectory"), r.get("horizon")) for r in baseline_rows] ==
                      [("rauh", 0, h) for h in HORIZONS], "pre-correction baseline contains all13 Rauh priming frames")
        for row in baseline_rows:
            key = (row["profile"], row["horizon"])
            state, geometry = row["exact_live_state"], row["exact_display_buffers"]
            live(audit, state, key, frozen)
            stable = tuple(state[k] for k in ("canonical_runtime_sha256", "frozen_source_attributes_sha256",
                           "architecture_rng_serialized_hex", "simulation_step"))
            audit.require(stable == seen_live[key], f"pre-correction canonical/source/fullrng/step equality {key}")
            mesh_stable = (geometry["mesh_sha256"], geometry["node_count"], geometry["vertex_count"],
                           geometry["triangle_count"], geometry["reference_geometry_rng_serialized_hex"])
            audit.require(mesh_stable == seen_mesh[key], f"pre-correction exact geometry/reference-rng equality {key}")
        baseline_pipeline = {"path": str(Path(args.baseline_pipeline).resolve()), "sha256": sha(args.baseline_pipeline),
                             "status": baseline.get("status"), "compared_frames": len(baseline_rows),
                             "qualification": "Prior failed memory gate remains failed; only accepted scientific frame records are compared."}
    preflight = None
    if args.preflight:
        raw = load(args.preflight)
        preflight = {"path": str(Path(args.preflight).resolve()), "sha256": sha(args.preflight),
                     "status": raw["status"], "checkpoint_count": len(raw.get("rows", [])),
                     "complete": raw["status"] == "passed_scientific_preflight",
                     "qualification": "Separate preflight; partial status does not qualify its missing checkpoints. Full pipeline has independent complete guards."}
        for row in raw.get("rows", []):
            key = (row["profile"], row["horizon"])
            live(audit, row, key, frozen)
            audit.require(row["canonical_runtime_sha256"] == seen_live[key][0],
                          f"O0/O2 cross-process structural runtime {key}")
    figure_probe = None
    if args.figure_probe:
        raw = load(args.figure_probe)
        audit.require(raw.get("status") == "passed_replacement_collection", "Figure probe completed")
        audit.require(raw.get("threads") == 1 and raw.get("replacement_current_figure_preserved") is True,
                      "Figure probe serial and leaves replacement current Figure intact")
        audit.require([r.get("profile") for r in raw.get("rows", [])] == list(PROFILES),
                      "Figure probe both profiles")
        for index, row in enumerate(raw.get("rows", [])):
            label = f"{row.get('profile')} Figure probe"
            before_replace = row.get("after_close_current", {})
            for field in ("controller_collected", "source_scene_collected", "current_figure_is_closed_figure"):
                audit.require(before_replace.get(field) is True, label + ": current closed " + field)
            for field in ("figure_collected", "screen_collected"):
                audit.require(before_replace.get(field) is False, label + ": latest retained " + field)
            for field, value in row.get("cleanup", {}).items():
                audit.require(value is True, label + ": native cleanup " + field)
            audit.require(len(row.get("cleanup", {})) >= 7, label + ": complete resource cleanup gates")
            after_replace = row.get("after_next_viewer" if index == 0 else "after_next_figure", {})
            for field in ("controller_collected", "source_scene_collected", "figure_collected", "screen_collected"):
                audit.require(after_replace.get(field) is True, label + ": after replacement " + field)
            audit.require(after_replace.get("current_figure_is_closed_figure") is False,
                          label + ": old Figure no longer current")
            audit.require(before_replace.get("screen_registry_count") ==
                          after_replace.get("screen_registry_count") == 0,
                          label + ": no screen registry accumulation")
        figure_probe = {"path": str(Path(args.figure_probe).resolve()), "sha256": sha(args.figure_probe),
                        "status": raw.get("status"), "profiles": len(raw.get("rows", []))}
    receipts = [process_receipt(p) for p in args.budget_receipt]
    audit.require(len(receipts) >= 1, "external termination receipts supplied")
    for receipt in receipts:
        audit.require(receipt["running"] is False, "process ended " + receipt["path"])
    total = sum(r["elapsed_seconds"] for r in receipts)
    audit.require(total <= args.budget_seconds, "cumulative external child runtime within authorized budget")
    own_receipts = [r for r in receipts if Path(r["path"]).parent == path.parent]
    audit.require(len(own_receipts) == 1 and own_receipts[0]["exitcode"] == 0
                  and own_receipts[0]["termsignal"] == 0 and own_receipts[0]["timed_out"] is False,
                  "full pipeline clean exit before external watchdog")
    snapshot_path = path.parent / "source-before.json"
    snapshot = json.loads(snapshot_path.read_text())
    audit.digest(snapshot["driver_sha256"], "external driver guard digest")
    if args.verify_current:
        audit.require(sha(snapshot["driver"]) == snapshot["driver_sha256"], "external driver unchanged")
        for source, digest in snapshot["guard_sha256"].items():
            audit.require(Path(source).is_file() and sha(source) == digest, "external source unchanged " + source)
    result = {"status": "passed_independent_audit" if not audit.failures else "failed_independent_audit",
              "pipeline_path": str(path), "pipeline_sha256": sha(path), "checks": audit.checks,
              "failures": audit.failures, "frames": len(frames), "warm_frames": len(warm),
              "warm_positive_horizon_frames": len(positive), "scientific_checkpoint_count": len(seen_live),
              "external_process_receipts": receipts, "cumulative_child_seconds": total,
              "authorized_budget_seconds": args.budget_seconds,
              "external_source_guard_file_count": len(snapshot["guard_sha256"]),
              "current_external_sources_verified": args.verify_current,
              "memory_cycles": memory_cycles, "scientific_preflight": preflight, "figure_probe": figure_probe,
              "baseline_pipeline": baseline_pipeline,
              "limits": ["The audit validates receipt integrity and deterministic assertions, not visual scientific plausibility.",
                         "Memory values are observations over three cycles; no long-duration RAM or VRAM stability claim.",
                         "Display geometry RNG remains internal; reference bytes and the prior exact-comparison contract qualify its unchanged source.",
                         "Budget sums external child start-to-observed-termination clocks, excluding human/tool orchestration idle time."]}
    Path(args.output).write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    print(json.dumps({"status": result["status"], "checks": audit.checks,
                      "failures": audit.failures, "output": args.output}))
    return 0 if not audit.failures else 1


if __name__ == "__main__":
    sys.exit(main())
