#!/usr/bin/env python3
"""Independent, read-only cross-PlantGeom geometry/provenance audit."""
from pathlib import Path
import hashlib
import json
import math
import re
import statistics
import subprocess
import tomllib

ARC = Path(__file__).resolve().parent
OUT = ARC / "independent-audit.json"
FIELDS = {
    "semantic_sha256", "geometry_objects_sha256", "persisted_attributes_sha256",
    "geometry_table_sha256", "per_owner_mesh_sha256", "merged_mesh_sha256",
    "geometry_rng_sha256",
}
checks = 0


def check(condition, label):
    global checks
    checks += 1
    if not condition:
        raise AssertionError(label)


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def load(path):
    return tomllib.loads(Path(path).read_text())


def read_json(path):
    return json.loads(Path(path).read_text())


def receipt_text(path):
    return "\n".join(item.get("text", "") for item in read_json(path)["result"]["content"])


def summary(values):
    values = list(values)
    return {"n": len(values), "median": statistics.median(values),
            "minimum": min(values), "maximum": max(values)}


def geometry_summary(rows, implementation):
    result = {field: summary(row[implementation]["geometry"][field] for row in rows)
              for field in ("seconds", "allocated_bytes", "allocation_count", "gc_seconds")}
    result["milliseconds"] = summary(row[implementation]["geometry"]["seconds"] * 1000 for row in rows)
    return result


def main():
    check(not OUT.exists(), "independent output must be new")
    expected_grid = [(profile, index / 4, repetition)
                     for profile in ("rauh", "merisier") for index in range(13) for repetition in range(4)]
    raw = {}
    compact = {}
    runs = {}
    artifacts = [Path(__file__)]
    for environment in ("baseline", "candidate"):
        folder = ARC / f"amap-geometry-{environment}"
        report_path = folder / "comparison.toml"
        compact_path = folder / "canonical-geometry-digests.toml"
        d = raw[environment] = load(report_path)
        c = compact[environment] = load(compact_path)
        check(d["status"] == c["status"] == "passed_exact_comparison", f"completed {environment}")
        check(d["source_files_unchanged"] is True, f"internal source guard pass {environment}")
        check(d["source_sha256_before"] == d["source_sha256_after"], f"internal source hashes agree {environment}")
        for path, expected in d["source_sha256_before"].items():
            check(sha(path) == expected, f"internal measured source still matches {environment}: {path}")
        before = read_json(folder / "source-before.json")
        for path, expected in before["guard_sha256"].items():
            check(sha(path) == expected, f"external source still matches {environment}: {path}")
        check(sha(before["driver"]) == before["driver_sha256"], f"external driver unchanged {environment}")
        check(c["comparison_sha256"] == sha(report_path), f"compact map belongs to raw report {environment}")
        check(c["prepared_inputs_sha256"] == d["prepared_inputs_sha256"] == sha(d["prepared_inputs"]),
              f"same immutable prepared data {environment}")
        check([(r["profile"], r["horizon"], r["repetition"]) for r in d["pairs"]] == expected_grid,
              f"full ordered raw grid {environment}")
        check([(r["profile"], r["horizon"], r["repetition"]) for r in c["pairs"]] == expected_grid,
              f"full ordered compact grid {environment}")
        check(d["seed"] == 1 and d["geometry_seed"] == 0 and d["internode_sides"] == 8
              and d["cap_ends"] is False, f"same options {environment}")
        check(d["opt_level"] == 2 and d["compile_enabled"] == d["inline_enabled"] == 1
              and d["threads"] == d["thread_id"] == 1, f"ordinary O2 single thread {environment}")
        check(d["unchanged_shared_declarations"] == 75, f"shared source declarations unchanged {environment}")
        warm = [r for r in d["pairs"] if r["repetition"] > 0]
        check(len(warm) == 78, f"78 warm pairs {environment}")
        for r, cr in zip(d["pairs"], c["pairs"]):
            label = (environment, r["profile"], r["horizon"], r["repetition"])
            check(r["status"] == "exact_match" and r["frozen_scene_parameters_unchanged"], f"pair exact and nonmutating {label}")
            check(r["sample_kind"] == ("first_pair_at_horizon" if r["repetition"] == 0 else "warm_pair"),
                  f"warm/priming distinction {label}")
            expected_order = ["reference", "candidate"] if (r["repetition"] + round(r["horizon"] * 4) + 1) % 2 == 0 else ["candidate", "reference"]
            check(r["order"] == expected_order, f"alternating within-process order {label}")
            for implementation in ("reference", "candidate"):
                check(set(cr[implementation]) == FIELDS, f"all seven compact fields {label} {implementation}")
                for field in FIELDS:
                    check(cr[implementation][field] == r[implementation][field], f"compact/raw agree {label} {implementation} {field}")
                    check(r["reference"][field] == r["candidate"][field], f"adapter/no-adapter exact {label} {field}")
                rng = r[implementation]["geometry_rng_serialized_hex"]
                check(hashlib.sha256(bytes.fromhex(rng)).hexdigest() == r[implementation]["geometry_rng_sha256"],
                      f"full geometry RNG bytes resolve {label} {implementation}")
                for metric, value in r[implementation]["geometry"].items():
                    check(isinstance(value, (float, int)) and math.isfinite(value) and value >= 0,
                          f"finite geometry metric {label} {implementation} {metric}")
                if r["repetition"] > 0:
                    check(r[implementation]["geometry"]["compile_seconds"] == r[implementation]["geometry"]["recompile_seconds"] == 0,
                          f"warm geometry compilation/recompilation zero {label} {implementation}")
        text = receipt_text(folder / "close-result.json")
        check(text == "(running = false, exitcode = 0, termsignal = 0, timed_out = false)", f"clean Kaimon close {environment}")
        log = (folder / "process.log").read_text()
        wrapper_seconds = float(re.search(r"UPSTREAM_AMAP_COMPLETE pairs=104 seconds=([\d.]+)", log)[1])
        check(wrapper_seconds < d["hard_budget_seconds"] == 420, f"bounded full wrapper {environment}")
        check(d["elapsed_seconds_since_driver_include"] < wrapper_seconds, f"separate include and wrapper scopes {environment}")
        runs[environment] = {"closure": text, "wrapper_seconds": wrapper_seconds, "hard_budget_seconds": 420,
            "internal_source_files": len(d["source_sha256_before"]), "external_source_files": len(before["guard_sha256"]),
            "plantgeom_source": d["plantgeom_source"], "plantgeom_version": d["plantgeom_version"],
            "raw_report_sha256": sha(report_path), "compact_sha256": sha(compact_path)}
        artifacts.extend(path for path in folder.iterdir() if path.is_file())

    metadata_fields = ("julia_version", "machine", "cpu_model", "amapsim_source", "amapsim_version",
        "baseline_revision", "baseline_source_sha256", "prepared_inputs_sha256", "prepared_inputs_metadata_sha256",
        "plant_sim_engine_version", "multi_scale_tree_graph_version", "input_sha256", "targets")
    for field in metadata_fields:
        check(raw["baseline"][field] == raw["candidate"][field], f"cross-environment fixed metadata {field}")
    cross_digest_checks = 0
    for a, b in zip(raw["baseline"]["pairs"], raw["candidate"]["pairs"]):
        for field in ("prepared_live_source_sha256", "prepared_architecture_rng_sha256", "source_state_sha256"):
            check(a[field] == b[field], f"identical prepared source/RNG across environments {field}")
        for implementation in ("reference", "candidate"):
            for field in FIELDS:
                check(a[implementation][field] == b[implementation][field],
                      f"cross-PlantGeom exact {a['profile']} {a['horizon']} {a['repetition']} {implementation} {field}")
                cross_digest_checks += 1
            check(a[implementation]["geometry_rng_serialized_hex"] == b[implementation]["geometry_rng_serialized_hex"],
                  f"cross-PlantGeom complete geometry RNG bytes {a['profile']} {a['horizon']} {a['repetition']} {implementation}")
    check(cross_digest_checks == 1456, "104 pairs times 2 implementations times 7 exact digests")

    manifest_differences = {}
    for kind in ("amap", "amap-test", "xpalm"):
        a_path = ARC / f"environments/{kind}-baseline/Manifest.toml"
        b_path = ARC / f"environments/{kind}-candidate/Manifest.toml"
        a, b = load(a_path), load(b_path)
        changed = sorted(key for key in a["deps"].keys() | b["deps"].keys() if a["deps"].get(key) != b["deps"].get(key))
        check(changed == ["PlantGeom"], f"only PlantGeom dependency record differs {kind}")
        a_pg, b_pg = a["deps"]["PlantGeom"][0].copy(), b["deps"]["PlantGeom"][0].copy()
        a_root, b_root = a_pg.pop("path"), b_pg.pop("path")
        check(a_pg == b_pg, f"PlantGeom dependency fields differ only by source path {kind}")
        top_level_changes = sorted(key for key in a.keys() | b.keys() if key != "deps" and a.get(key) != b.get(key))
        check(set(top_level_changes) <= {"project_hash"}, f"only expected manifest project hash differs {kind}")
        manifest_differences[kind] = {"dependency_records": changed, "plantgeom_paths": [a_root, b_root],
            "top_level_fields": top_level_changes, "baseline_sha256": sha(a_path), "candidate_sha256": sha(b_path)}
        artifacts.extend([a_path, b_path])

    source_roots = {environment: Path(d["plantgeom_source"]).parent for environment, d in raw.items()}
    pg_sources = {environment: {str(Path(path).relative_to(source_roots[environment])): digest
        for path, digest in d["source_sha256_before"].items() if Path(path).is_relative_to(source_roots[environment])}
        for environment, d in raw.items()}
    changed_pg_sources = sorted(key for key in pg_sources["baseline"].keys() | pg_sources["candidate"].keys()
        if pg_sources["baseline"].get(key) != pg_sources["candidate"].get(key))
    check(changed_pg_sources == ["geometry_backend.jl", "reconstruction/conventions.jl"], "only the two intended PlantGeom source files differ")
    baseline_source = source_roots["baseline"]
    installed = Path("/Users/rvezy/.julia/packages/PlantGeom/k5Lv8/src")
    check({str(p.relative_to(baseline_source)): sha(p) for p in baseline_source.rglob("*.jl")} ==
          {str(p.relative_to(installed)): sha(p) for p in installed.rglob("*.jl")}, "baseline source exactly equals installed registered PlantGeom 0.20.0")

    derived = {}
    for profile in ("rauh", "merisier"):
        selected = {environment: [r for r in d["pairs"] if r["profile"] == profile and r["repetition"] > 0 and r["horizon"] > 0]
                    for environment, d in raw.items()}
        check(all(len(rows) == 36 for rows in selected.values()), f"36 nonzero warm updates per environment {profile}")
        data = {"workload": "36 nonzero warm frozen-scene reconstructions per environment; 3 observations at each of 12 horizons",
                "geometry": {}, "horizon_3": {}, "sums_of_12_reconstructions": {}}
        for environment, rows in selected.items():
            data["geometry"][environment] = {implementation: geometry_summary(rows, implementation) for implementation in ("reference", "candidate")}
            data["horizon_3"][environment] = {implementation: geometry_summary([r for r in rows if r["horizon"] == 3], implementation)
                for implementation in ("reference", "candidate")}
            data["sums_of_12_reconstructions"][environment] = {}
            for implementation in ("reference", "candidate"):
                sums = []
                for repetition in (1, 2, 3):
                    selected_rows = [r for r in rows if r["repetition"] == repetition]
                    check(len(selected_rows) == 12, f"12 inputs to a reconstruction sum {profile} {environment} {implementation} {repetition}")
                    sums.append({"repetition": repetition, **{field: sum(r[implementation]["geometry"][field] for r in selected_rows)
                        for field in ("seconds", "allocated_bytes", "allocation_count")}})
                data["sums_of_12_reconstructions"][environment][implementation] = {"rows": sums,
                    "summary": {field: summary(row[field] for row in sums) for field in ("seconds", "allocated_bytes", "allocation_count")}}
        data["matched_workload_ratio_released_no_adapter_over_upstream_no_adapter"] = summary(
            a["reference"]["geometry"]["seconds"] / b["reference"]["geometry"]["seconds"]
            for a, b in zip(selected["baseline"], selected["candidate"]))
        data["within_upstream_ratio_no_adapter_over_adapter"] = summary(
            row["reference"]["geometry"]["seconds"] / row["candidate"]["geometry"]["seconds"] for row in selected["candidate"])
        derived[profile] = data

    result = {"schema_version": 1, "status": "passed_independent_cross_plantgeom_geometry_audit", "checks_passed": checks,
        "runs": runs, "pairs_per_environment": 104, "cross_environment_exact_digest_checks": cross_digest_checks,
        "warm_geometry_records_with_zero_compilation_and_recompilation": 312,
        "manifest_differences": manifest_differences, "changed_plantgeom_source_files": changed_pg_sources,
        "candidate_git_commit": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=source_roots["candidate"]).decode().strip(),
        "derived": derived,
        "limits": [
            "One process per PlantGeom source revision; cross-process matched-workload ratios are descriptive, without process-level replication or confidence intervals.",
            "Geometry timers exclude copying, validation, mesh materialization and display. Reconstruction sums are not complete biological simulation trajectories.",
            "All seven exact same-version Julia digests and full geometry RNG bytes agree across environments; Python verifies retained outputs and provenance without deserializing Julia objects.",
            "The registered and unreleased PlantGeom sources both report version 0.20.0; source paths, hashes and Git commit identify the candidate change.",
            "No new GL/display, interactive response-time, visual C++ parity or long-duration memory claim follows from these data.",
        ],
        "artifacts": {str(path.relative_to(ARC)): {"sha256": sha(path), "bytes": path.stat().st_size} for path in sorted(set(artifacts))}}
    OUT.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    print(json.dumps({"status": result["status"], "checks": checks, "receipt": str(OUT), "sha256": sha(OUT),
        "median_ms": {profile: {environment: {implementation: values["milliseconds"]["median"]
            for implementation, values in data["geometry"][environment].items()} for environment in raw} for profile, data in derived.items()}}, indent=2))


if __name__ == "__main__":
    main()
