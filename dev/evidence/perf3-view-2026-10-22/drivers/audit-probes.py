"""Independent receipt/source/numerical audit; no Julia execution."""
from pathlib import Path
import hashlib
import json
import re
import statistics
import subprocess
import tomllib

ARC = Path(__file__).resolve().parent
ROOT = Path("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl")
INPUTS = ARC.parent / "perf3-geometry-2026-10-22/inputs/frozen-inputs.bin"
checks = 0


def require(ok, message):
    global checks
    checks += 1
    if not ok:
        raise AssertionError(message)


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def toml(path):
    return tomllib.loads(Path(path).read_text())


def summary(rows, seconds="seconds", byte_key="bytes", count_key="allocations"):
    return {
        "records": len(rows),
        "median_ms": statistics.median(row[seconds] for row in rows) * 1000,
        "median_allocated_bytes": statistics.median(row[byte_key] for row in rows),
        "median_allocation_count": statistics.median(row[count_key] for row in rows),
        "compilation_seconds_total": sum(row["compile_seconds"] for row in rows),
        "recompilation_seconds_total": sum(row["recompile_seconds"] for row in rows),
        "gc_seconds_total": sum(row["gc_seconds"] for row in rows),
    }


def paired(reference, candidate, byte_key="bytes", count_key="allocations"):
    require(len(reference) == len(candidate), "unequal pair count")
    return {
        "pair_count": len(reference),
        "median_paired_speedup": statistics.median(
            old["seconds"] / new["seconds"] for old, new in zip(reference, candidate)),
        "median_paired_byte_reduction_percent": statistics.median(
            100 * (old[byte_key] - new[byte_key]) / old[byte_key]
            for old, new in zip(reference, candidate)),
        "median_paired_allocation_reduction_percent": statistics.median(
            100 * (old[count_key] - new[count_key]) / old[count_key]
            for old, new in zip(reference, candidate)),
        "fewer_byte_pairs": sum(new[byte_key] < old[byte_key]
            for old, new in zip(reference, candidate)),
    }


report = {
    "scope": "attribute copy and constructor microprobes only; no full geometry, RNG or display validation",
    "limitations": [
        "Attribute probe groups cases rather than alternating order; timings are diagnostic.",
        "Construction shape oracle sorts attribute keys, so its exactness does not itself establish column iteration order.",
        "Attribute probe detects changed column key iteration order for unbound staging on all six frozen states; adversarial cases alone preserve order.",
        "Construction probe augments eight keys and preserves actual parent connectivity, but omits bending/insertion.",
        "Merisier constructor allocation count rises despite fewer allocated bytes.",
        "Known-root IDs show no allocation benefit in this bounded probe; timing differences remain noisy.",
    ],
    "runs": {}, "attribute": {}, "construction": {},
}

for name in ("attribute-probe-final", "construction-probe"):
    folder = ARC / name
    guard = json.loads((folder / "source-before.json").read_text())
    mismatches = [path for path, expected in guard["guard_sha256"].items()
        if not Path(path).is_file() or sha(path) != expected]
    require(not mismatches, f"source changes during audit: {mismatches}")
    require(sha(guard["driver"]) == guard["driver_sha256"], f"driver guard {name}")
    flags = guard["flags"]
    require("-O2" in flags and "--inline=no" not in flags, "ordinary optimization flags")
    require("--threads=1" in flags and "--gcthreads=1" in flags, "thread flags")
    receipt = json.loads((folder / "close-result.json").read_text())
    text = "\n".join(block.get("text", "") for block in receipt["result"]["content"])
    require(all(part in text for part in (
        "running = false", "exitcode = 0", "termsignal = 0", "timed_out = false")),
        f"unclean process receipt: {name}")
    elapsed = float(re.search(r"elapsed_seconds = ([0-9.]+)", text).group(1))
    report["runs"][name] = {
        "driver": guard["driver"], "driver_sha256": guard["driver_sha256"],
        "source_guard_count": len(guard["guard_sha256"]),
        "source_guards_match_at_audit": True, "process_elapsed_seconds": elapsed,
        "flags": flags, "clean_close": True,
    }

baseline = ARC / "baseline-reconstruction.jl"
git_blob = subprocess.check_output(["git", "-C", str(ROOT), "show", "HEAD:src/geometry/reconstruction.jl"])
require(hashlib.sha256(git_blob).hexdigest() == sha(baseline), "saved baseline != HEAD")
require(sha(ROOT / "src/geometry/reconstruction.jl") == sha(baseline), "production no longer baseline")
report["baseline_reconstruction_sha256"] = sha(baseline)
report["baseline_head"] = subprocess.check_output(
    ["git", "-C", str(ROOT), "rev-parse", "HEAD"], text=True).strip()

a = toml(ARC / "attribute-probe-final/attribute-copy-probe.toml")
b = toml(ARC / "construction-probe/view-construction-probe.toml")
require(a["input_sha256"] == b["inputs_sha256"] == sha(INPUTS), "input hash mismatch")
require(a["mtg_root"] == b["mtg_path"] == "/Users/rvezy/.julia/packages/MultiScaleTreeGraph/kbBTp", "MTG provenance")
require(a["mtg_version"] == "0.16.0", "MTG version")
require(a["source_scenes_unchanged"], "source scenes changed")
require(a["adversarial_column_order_exact"] ==
    {"reference": True, "singlepass": True, "unbound": True}, "adversarial column order")
require(len(a["rows"]) == 180, "attribute record count")
require(all(row["column_order_exact"] for row in a["rows"]
    if row["case"] != "unbound"), "reference or dictionary column order")
require(all(not row["column_order_exact"] for row in a["rows"]
    if row["case"] == "unbound"), "unexpected unbound column-order distribution")
keys = [(r["profile"], r["horizon"], r["case"], r["phase"], r["repetition"]) for r in a["rows"]]
require(len(set(keys)) == len(keys), "duplicate attribute observations")
require(all(row["metric"]["compile_seconds"] == row["metric"]["recompile_seconds"] == 0
    for row in a["rows"]), "attribute warm compilation")
report["attribute"]["scope"] = a["scope"]
report["attribute"]["adversarial_column_order_exact_all_cases"] = True
report["attribute"]["frozen_column_order_exact_by_case"] = {
    name: all(row["column_order_exact"] for row in a["rows"] if row["case"] == name)
    for name in ("reference", "singlepass", "unbound")}
report["attribute"]["unbound_changed_column_order_state_count"] = len({
    (row["profile"], row["horizon"]) for row in a["rows"]
    if row["case"] == "unbound" and not row["column_order_exact"]})
report["attribute"]["rows"] = []
for profile in ("rauh", "merisier"):
    for phase in ("copy", "attach"):
        for horizon in (None, 1.0, 2.0, 3.0):
            group = {name: [r["metric"] for r in a["rows"]
                if r["profile"] == profile and r["phase"] == phase and r["case"] == name
                and (horizon is None or r["horizon"] == horizon)]
                for name in ("reference", "singlepass", "unbound")}
            require(all(len(rows) == (15 if horizon is None else 5)
                for rows in group.values()), "attribute group coverage")
            report["attribute"]["rows"].append({
                "profile": profile, "phase": phase,
                "horizon": "pooled_1_2_3" if horizon is None else horizon,
                "cases": {name: summary(rows) for name, rows in group.items()},
                "comparisons_to_reference": {
                    name: paired(group["reference"], group[name])
                    for name in ("singlepass", "unbound")},
            })

require(b["status"] == "passed" and b["source_files_unchanged"], "construction status")
require(b["source_sha256_before"] == b["source_sha256_after"], "construction source guards")
require(all(sha(path) == expected for path, expected in b["source_sha256_after"].items()),
    "construction internal source guards no longer match")
require(len(b["profiles"]) == 2, "construction profiles")
variants = ("dict_implicit_id", "columnar_implicit_id", "dict_known_root_id", "columnar_known_root_id")
for profile in b["profiles"]:
    require(profile["exact_all_variants"] and profile["source_unchanged"], "construction shape/source")
    require(len(profile["warm"]) == 12 and len(profile["priming"]) == 4, "construction counts")
    require(profile["horizon"] == 3.0 and profile["node_count"] <= 1000, "construction bounds")
    require(all(r["compile_seconds"] == r["recompile_seconds"] == 0
        for r in profile["warm"]), "construction warm compilation")
    group = {name: sorted([r for r in profile["warm"] if r["variant"] == name],
        key=lambda r: r["sample"]) for name in variants}
    require(all([r["sample"] for r in rows] == [1, 2, 3] for rows in group.values()),
        "construction sample coverage")
    report["construction"][profile["profile"]] = {
        "node_count": profile["node_count"],
        "shape_and_sorted_attributes_exact": True,
        "cases": {name: summary(rows, byte_key="allocated_bytes", count_key="allocation_count")
            for name, rows in group.items()},
        "comparisons_to_dict_implicit_id": {
            name: paired(group["dict_implicit_id"], group[name],
                byte_key="allocated_bytes", count_key="allocation_count")
            for name in variants[1:]},
    }

report["check_count"] = checks
report["status"] = "passed"
output = ARC / "probe-audit-independent.json"
output.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")
print(json.dumps({"status": report["status"], "checks": checks, "output": str(output)}))
