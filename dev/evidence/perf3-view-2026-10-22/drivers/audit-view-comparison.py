"""Independent read-only audit of a completed, closed Kaimon comparison.

This script never starts Julia or deserializes Julia objects. Exact object
comparisons occur inside the SHA-guarded Julia harness; this audit checks its
receipts, all recorded digests, full RNG bytes, repeatability and raw timings.
"""
from pathlib import Path
import hashlib
import json
import math
import re
import statistics
import subprocess
import tomllib

ARC = Path(__file__).resolve().parent
ROOT = Path("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl")
RUN = ARC / "comparison"
BASELINE = "fddd2ac88183ac92d6ad67ed7f989f1e2b2ebe33"
CANDIDATE = "159df72"
BENCHMARK_REVISION = "5b67e05"
BASELINE_SHA = "5292d8b827c5a1c235c737aa42a56054a6ccd5e827825e741cac30b1a5903658"
PROFILES = ("rauh", "merisier")
HORIZONS = tuple(i / 4 for i in range(13))
HASH_FIELDS = (
    "semantic_sha256", "geometry_objects_sha256", "persisted_attributes_sha256",
    "geometry_table_sha256", "per_owner_mesh_sha256", "merged_mesh_sha256",
    "geometry_rng_sha256",
)
REFERENCE_FUNCTIONS = sorted((
    "_geometry_attribute_copy", "_axis_geometry_products", "_build_geometry_view",
    "build_geometry!",
))
CHECKS = []


def check(name, passed):
    CHECKS.append({"name": name, "passed": bool(passed)})
    if not passed:
        raise AssertionError(name)


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def load_toml(path):
    return tomllib.loads(Path(path).read_text())


def git_blob(revision, relative):
    return subprocess.check_output(["git", "-C", str(ROOT), "show", f"{revision}:{relative}"])


def closed_receipt(directory):
    envelope = json.loads((directory / "close-result.json").read_text())
    result = envelope.get("result", {})
    check(str(directory) + " successful RPC", "error" not in envelope and not result.get("isError", False))
    text = " ".join(block.get("text", "") for block in result.get("content", []))
    for key, expected in (("running", "false"), ("exitcode", "0"), ("termsignal", "0"), ("timed_out", "false")):
        match = re.search(rf"\b{key}\s*=\s*([^,\)]+)", text)
        check(str(directory) + " " + key, bool(match) and match[1].strip() == expected)
    elapsed = re.search(r"\belapsed_seconds\s*=\s*([0-9.eE+-]+)", text)
    return {"text": text, "elapsed_seconds": float(elapsed[1]) if elapsed else None}


def current_guard(name, hashes):
    check(name + " nonempty", bool(hashes))
    for path, expected in hashes.items():
        check(name + " " + path, Path(path).is_file() and sha(path) == expected)
    return len(hashes)


def summarize(rows):
    answer = {"pairs": len(rows)}
    for field, multiplier in (("seconds", 1000), ("allocated_bytes", 1), ("allocation_count", 1)):
        old = [row["reference"]["geometry"][field] for row in rows]
        new = [row["candidate"]["geometry"][field] for row in rows]
        check(field + " positive finite samples", all(math.isfinite(value) and value > 0 for value in old + new))
        ratios = [before / after for before, after in zip(old, new)]
        answer["milliseconds" if field == "seconds" else field] = {
            "reference_median": statistics.median(old) * multiplier,
            "candidate_median": statistics.median(new) * multiplier,
            "median_paired_reference_over_candidate": statistics.median(ratios),
            "median_paired_reduction_percent": statistics.median((1 - b / a) * 100 for a, b in zip(old, new)),
            "minimum_paired_reference_over_candidate": min(ratios),
            "maximum_paired_reference_over_candidate": max(ratios),
        }
    return answer


def main():
    closed = closed_receipt(RUN)
    report = load_toml(RUN / "comparison.toml")
    launch = json.loads((RUN / "source-before.json").read_text())
    check("completed exact comparison", report["status"] == "passed_exact_comparison")
    check("baseline revision and source SHA", report["baseline_revision"] == BASELINE and report["baseline_source_sha256"] == BASELINE_SHA)
    check("independent baseline git blob", Path(report["baseline_source"]).read_bytes() == git_blob(BASELINE, "src/geometry/reconstruction.jl"))
    check("baseline bytes match declared digest", sha(report["baseline_source"]) == BASELINE_SHA)
    for relative in ("src/geometry/reconstruction.jl", "test/test-geometry-view-attributes.jl"):
        check("committed candidate " + relative, (ROOT / relative).read_bytes() == git_blob(CANDIDATE, relative))
    check("committed expanded benchmark", (ROOT / "benchmark/perf3_geometry.jl").read_bytes() == git_blob(BENCHMARK_REVISION, "benchmark/perf3_geometry.jl"))
    for path in sorted((ROOT / "src").rglob("*.jl")):
        relative = str(path.relative_to(ROOT))
        if relative != "src/geometry/reconstruction.jl":
            check("other AMAP source identical to baseline " + relative, path.read_bytes() == git_blob(BASELINE, relative))
    check("four independent reference functions", report["reference_functions"] == REFERENCE_FUNCTIONS)
    check("74 shared declarations syntax guarded by Julia", report["unchanged_shared_declarations"] == 74)
    check("internal before/after unchanged", report["source_files_unchanged"] and report["source_sha256_before"] == report["source_sha256_after"])
    internal_count = current_guard("internal", report["source_sha256_after"])
    external_count = current_guard("external", launch["guard_sha256"])
    overlap = set(report["source_sha256_before"]) & set(launch["guard_sha256"])
    check("nonempty agreeing guard overlap", bool(overlap) and all(report["source_sha256_before"][p] == launch["guard_sha256"][p] for p in overlap))
    for relative in ("benchmark/perf3_geometry.jl", "test/test-geometry-view-attributes.jl"):
        check("external covers " + relative, str(ROOT / relative) in launch["guard_sha256"])
    check("internal covers benchmark", str(ROOT / "benchmark/perf3_geometry.jl") in report["source_sha256_before"])
    check("comparison wrapper unchanged", sha(launch["driver"]) == launch["driver_sha256"])
    check("optimized single-thread launch", "--threads=1" in launch["flags"] and "-O2" in launch["flags"] and "--inline=no" not in launch["flags"])
    check("optimized single-thread report", report["threads"] == report["thread_id"] == 1 and report["opt_level"] == 2 and report["inline_enabled"] == report["compile_enabled"] == 1)
    check("bounded 360/420 second protocol", report["soft_budget_seconds"] == 360 and report["hard_budget_seconds"] == 420)
    launch_code = json.loads((RUN / "launch-args.json").read_text())["e"]
    check("Kaimon controlling 420-second timer", "Timer(420)" in launch_code)
    check("parent elapsed recorded and within hard budget", closed["elapsed_seconds"] is not None and 0 < closed["elapsed_seconds"] < 420)
    check("child elapsed within parent and soft budgets", report["elapsed_seconds_excluding_initial_imports"] < 360 and report["elapsed_seconds_since_driver_include"] <= closed["elapsed_seconds"])
    check("unchanged simulation geometry contract", report["seed"] == 1 and report["geometry_seed"] == 0 and report["internode_sides"] == 8 and report["cap_ends"] is False)
    check("prescribed profiles horizons samples", report["profile_order"] == list(PROFILES) and report["targets"] == list(HORIZONS) and report["warm_samples_per_horizon"] == 3)
    check("expected dependency versions", (report["plantgeom_version"], report["multi_scale_tree_graph_version"], report["plant_sim_engine_version"]) == ("0.20.0", "0.16.0", "0.15.1"))
    check("AMAP checkout provenance", Path(report["amapsim_source"]) == ROOT / "src/AMAPSim.jl")
    pg_root = Path(report["plantgeom_source"]).parent.parent
    registered_pg = Path("/Users/rvezy/.julia/packages/PlantGeom/k5Lv8")
    for path in sorted((pg_root / "src").rglob("*.jl")):
        check("PlantGeom fully guarded " + str(path), str(path) in report["source_sha256_before"])
        check("PlantGeom registered 0.20 bytes " + str(path), path.read_bytes() == (registered_pg / path.relative_to(pg_root)).read_bytes())
    for path, expected in report["input_sha256"].items():
        check("pinned FPA " + path, sha(ROOT / path) == expected)

    frozen = Path(report["prepared_inputs"])
    metadata_path = Path(str(frozen) + ".toml")
    metadata = load_toml(metadata_path)
    check("frozen input bytes", sha(frozen) == report["prepared_inputs_sha256"] == metadata["serialized_inputs_sha256"])
    check("frozen metadata bytes", sha(metadata_path) == report["prepared_inputs_metadata_sha256"])
    check("historical preparation successful and unchanged", metadata["status"] == "passed_preparation" and metadata["source_files_unchanged"] and metadata["source_sha256_before"] == metadata["source_sha256_after"])
    check("historical protocol compatible", metadata["julia_version"] == report["julia_version"] and metadata["seed"] == 1 and metadata["step"] == .25 and metadata["max_horizon"] == 3)
    historical_sources = ROOT / "dev/evidence/perf3-geometry-2026-10-22/sources"
    historical_special = {
        str(ROOT / "src/geometry/reconstruction.jl"): historical_sources / "reconstruction-before-strict-euler-guard.jl",
        str(ROOT / "benchmark/perf3_geometry.jl"): historical_sources / "benchmark-before-source-normalization.jl",
    }
    historical_resolution = {"saved_intermediate_source": 0, "current_identical_bytes": 0, "git_9c53fb1": 0}
    for path, expected in metadata["source_sha256_before"].items():
        location = Path(path)
        if path in historical_special:
            check("historical saved source " + path, sha(historical_special[path]) == expected)
            historical_resolution["saved_intermediate_source"] += 1
        elif location.is_file() and sha(location) == expected:
            historical_resolution["current_identical_bytes"] += 1
        else:
            check("historical changed path belongs to AMAP", location.is_relative_to(ROOT))
            check("historical original git bytes " + path, hashlib.sha256(git_blob("9c53fb1", str(location.relative_to(ROOT)))).hexdigest() == expected)
            historical_resolution["git_9c53fb1"] += 1
    scenes = [(p, h) for p in PROFILES for h in HORIZONS]
    check("26 frozen scenes in exact order", [(r["profile"], r["horizon"]) for r in metadata["snapshots"]] == scenes)
    receipts = {(r["profile"], r["horizon"]): r for r in metadata["snapshots"]}
    for key, row in receipts.items():
        check(str(key) + " preparation nonmutating", row["live_source_runtime_rng_unchanged"])
        rng = bytes.fromhex(row["architecture_rng_serialized_hex"])
        check(str(key) + " full architecture RNG bytes", bool(rng) and hashlib.sha256(rng).hexdigest() == row["architecture_rng_sha256"])

    pairs = report["pairs"]
    check("104 pairs in exact grid order", [(r["profile"], r["horizon"], r["repetition"]) for r in pairs] == [(p, h, n) for p, h in scenes for n in range(4)])
    repeated = {}
    for row in pairs:
        key = row["profile"], row["horizon"]
        label = str((*key, row["repetition"]))
        expected_order = ["reference", "candidate"] if (row["repetition"] + HORIZONS.index(row["horizon"]) + 1) % 2 == 0 else ["candidate", "reference"]
        check(label + " alternating order", row["order"] == expected_order)
        check(label + " exact nonmutating result", row["status"] == "exact_match" and row["frozen_scene_parameters_unchanged"])
        check(label + " priming warm declaration", row["sample_kind"] == ("first_pair_at_horizon" if row["repetition"] == 0 else "warm_pair"))
        check(label + " source provenance", row["prepared_live_source_sha256"] == receipts[key]["source_sha256"] and row["prepared_architecture_rng_sha256"] == receipts[key]["architecture_rng_sha256"])
        a, b = row["reference"], row["candidate"]
        for field in HASH_FIELDS:
            check(label + " exact " + field, bool(re.fullmatch("[0-9a-f]{64}", a[field])) and a[field] == b[field])
        check(label + " owner count", a["geometry_owner_count"] == b["geometry_owner_count"])
        old_rng, new_rng = bytes.fromhex(a["geometry_rng_serialized_hex"]), bytes.fromhex(b["geometry_rng_serialized_hex"])
        check(label + " full geometry RNG equality", bool(old_rng) and old_rng == new_rng)
        check(label + " full geometry RNG hash", hashlib.sha256(old_rng).hexdigest() == a["geometry_rng_sha256"] == b["geometry_rng_sha256"])
        signature = (row["source_state_sha256"], a["geometry_owner_count"], *(a[k] for k in HASH_FIELDS), a["geometry_rng_serialized_hex"])
        if key in repeated:
            check(label + " source geometry RNG repeatability", signature == repeated[key])
        else:
            repeated[key] = signature
    warm = [r for r in pairs if r["sample_kind"] == "warm_pair"]
    check("78 warm and 26 first pairs", len(warm) == 78 and sum(r["repetition"] == 0 for r in pairs) == 26)
    for side in ("reference", "candidate"):
        check(side + " all warm compile recompile zero", all(r[side]["geometry"]["compile_seconds"] == r[side]["geometry"]["recompile_seconds"] == 0 for r in warm))
    profiles = []
    for profile in PROFILES:
        rows = [r for r in warm if r["profile"] == profile and r["horizon"] > 0]
        check(profile + " 36 positive-horizon pairs", len(rows) == 36)
        profiles.append({"profile": profile, "positive_horizons": summarize(rows), "horizon3": summarize([r for r in rows if r["horizon"] == 3]), "per_horizon": [{"horizon": h, **summarize([r for r in rows if r["horizon"] == h])} for h in HORIZONS if h > 0]})

    validations = []
    for name, count, marker in (("focused", 3138, "FOCUSED_TEST_COMPLETE"), ("controller", 149, "CONTROLLER_DRIVER_COMPLETE")):
        directory = ARC / name
        receipt = closed_receipt(directory)
        guard = json.loads((directory / "source-before.json").read_text())
        current_guard(name, guard["guard_sha256"])
        check(name + " wrapper unchanged", sha(guard["driver"]) == guard["driver_sha256"])
        log = (directory / "process.log").read_text()
        check(name + " completion marker", marker in log)
        if name == "focused":
            check(name + " assertions and source guards", f"Test.TestCounts(true, 0, 0, 0, 0, {count}, 0, 0, 0," in log and "source_test_bytes_unchanged=true" in log)
        else:
            check(name + " assertions", bool(re.search(rf"Interactive growth controller\s*\|\s*{count}\s+{count}\s+", log)))
        validations.append({"run": name, "assertions": count, "parent_elapsed_seconds": receipt["elapsed_seconds"], "guarded_files": len(guard["guard_sha256"]), "log_sha256": sha(directory / "process.log")})
    diagnostics = json.loads((ARC / "diagnostic-close-audit.json").read_text())
    check("four historical diagnostic receipts", set(diagnostics) == {"profile", "attribute-probe-final", "construction-probe", "baseline-tests"})
    for name, receipt in diagnostics.items():
        closed_receipt(ARC / name)
        check(name + " historical close SHA audit", receipt["source_and_driver_unchanged_at_close"] and sha(ARC / name / "source-before.json") == receipt["source_before_sha256"])
    baseline_log = (ARC / "baseline-tests/process.log").read_text()
    check("45 regression assertions pass on baseline", "Test.TestCounts(true, 0, 0, 0, 0, 45, 0, 0, 0," in baseline_log and "BASELINE_VIEW_TESTS_COMPLETE" in baseline_log)

    answer = {
        "kind": "independent_perf3_temporary_view_geometry_audit", "status": "passed",
        "baseline_revision": BASELINE, "candidate_revision": subprocess.check_output(["git", "-C", str(ROOT), "rev-parse", CANDIDATE], text=True).strip(),
        "benchmark_revision": subprocess.check_output(["git", "-C", str(ROOT), "rev-parse", BENCHMARK_REVISION], text=True).strip(),
        "reference_functions": REFERENCE_FUNCTIONS, "shared_declarations": 74,
        "baseline_source_sha256": BASELINE_SHA, "candidate_source_sha256": sha(ROOT / "src/geometry/reconstruction.jl"),
        "benchmark_driver_sha256": sha(ROOT / "benchmark/perf3_geometry.jl"), "wrapper_sha256": launch["driver_sha256"],
        "report_sha256": sha(RUN / "comparison.toml"), "frozen_input_sha256": sha(frozen), "frozen_metadata_sha256": sha(metadata_path),
        "internal_guard_count": internal_count, "external_guard_count": external_count, "guard_overlap_count": len(overlap),
        "historical_preparation_guard_resolution": historical_resolution,
        "pairs": len(pairs), "warm_pairs": len(warm), "warm_geometry_records": 2 * len(warm), "repeatability_scenes": len(repeated),
        "full_geometry_rng_byte_comparisons": len(pairs), "hash_fields": HASH_FIELDS,
        "parent_elapsed_seconds": closed["elapsed_seconds"], "driver_elapsed_seconds": report["elapsed_seconds_since_driver_include"],
        "profiles": profiles, "validations": validations, "check_count": len(CHECKS), "checks": CHECKS,
        "limits": [
            "The combined candidate changes attribute staging and supplies the known disposable root for new_id. No standalone speedup is attributed to the known-root-ID adjustment; constructor microprobe results remain separate diagnostics.",
            "Four reference functions come from the SHA-pinned baseline; 74 shared declarations are syntax guarded inside Julia. This audit verifies the declared scope and saved harness bytes, without independently parsing Julia ASTs.",
            "Frozen preparation used a saved intermediate Euler implementation and pre-normalization harness. These historical bytes are checked against preserved copies, other unchanged current bytes or original 9c53fb1 git blobs; they are not falsely compared with the intentionally changed current implementation.",
            "Architecture RNG comes from 26 frozen preparation receipts. This comparison proves reconstruction does not mutate frozen scenes/parameters; it does not rerun biological growth or deserialize Julia meshes in Python.",
            "Performance uses 36 positive-horizon warm pairs per profile, excluding snapshot copy, fingerprints, mesh materialization, file I/O and display. It makes no display, FPS, partial-cache or custom-prototype speedup claim.",
            "Paired speedup is the median of matched reference/candidate ratios, distinct from the ratio of pooled medians. Compilation is reported separately and is not subtracted from timings.",
        ],
    }
    output = ARC / "view-comparison-independent.json"
    check("new audit output", not output.exists())
    answer["check_count"] = len(CHECKS)
    output.write_text(json.dumps(answer, indent=2) + "\n")
    print(json.dumps({"status": "passed", "checks": len(CHECKS), "output": str(output), "parent_elapsed_seconds": closed["elapsed_seconds"], "profiles": [{k: v for k, v in p.items() if k != "per_horizon"} for p in profiles]}, indent=2))


if __name__ == "__main__":
    main()
