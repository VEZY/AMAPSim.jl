"""Offline independent audit and descriptive before/after summary; never starts Julia.

All launched direct child folders under --budget-root must have final receipts.
Earlier failed/interrupted children still count against the cumulative budget.
Only the selected before/after children qualify the measurement comparison.
"""
from pathlib import Path
import argparse
import csv
import gzip
import hashlib
import json
import math
import re
import statistics
import sys
import tomllib

GRID = [i / 4 for i in range(13)]
WARM_GUARDS = [2.0, 2.25, 2.5]
METRICS = ("seconds", "compile_seconds", "recompile_seconds", "allocated_bytes",
           "allocation_count", "gc_seconds")
HISTORICAL = Path("/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-pipeline-2026-10-23-1200s/full2/pipeline.toml")
FROZEN = Path("/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-geometry-2026-10-22/inputs/frozen-inputs.bin.toml")
ROOT = Path("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl")
HEX64 = re.compile(r"[0-9a-f]{64}")


def load(path):
    with Path(path).open("rb") as stream:
        return tomllib.load(stream)


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


class Audit:
    def __init__(self):
        self.checks = 0
        self.failures = []

    def check(self, value, label):
        self.checks += 1
        if not value:
            self.failures.append(label)

    def digest(self, value, label):
        self.check(isinstance(value, str) and HEX64.fullmatch(value) is not None, label)

    def metric(self, value, label, warm=False):
        for key in METRICS:
            x = value.get(key)
            self.check(isinstance(x, (float, int)) and not isinstance(x, bool)
                       and math.isfinite(x) and x >= 0, f"{label}: {key} valid")
        if warm:
            self.check(value.get("compile_seconds") == value.get("recompile_seconds") == 0,
                       f"{label}: zero warm compile/recompile")


def receipt(path):
    raw = json.loads(Path(path).read_text())
    text = "\n".join(c.get("text", "") for c in raw["result"]["content"])
    result = {"path": str(Path(path).resolve()), "sha256": sha(path)}
    patterns = {"elapsed_seconds": r"elapsed_seconds\s*=\s*([0-9.eE+-]+)",
                "running": r"running\s*=\s*(true|false)",
                "exitcode": r"exitcode\s*=\s*(-?\d+)",
                "termsignal": r"termsignal\s*=\s*(-?\d+)",
                "timed_out": r"timed_out\s*=\s*(true|false)"}
    for key, pattern in patterns.items():
        match = re.search(pattern, text)
        if match is None:
            raise ValueError(f"missing final process {key}: {path}")
        value = match.group(1)
        result[key] = (value == "true" if key in ("running", "timed_out") else
                       float(value) if key == "elapsed_seconds" else int(value))
    return result


def normal(row):
    return not row["running"] and row["exitcode"] == row["termsignal"] == 0 and not row["timed_out"]


def state(audit, value, historical, frozen, label, expected=None):
    horizon = value.get("horizon")
    audit.check(horizon in GRID, label + ": horizon in exact grid")
    if horizon not in GRID:
        return
    previous = historical[horizon]
    keys = ("source_parameters_rng_step_sha256", "frozen_source_attributes_sha256",
            "canonical_runtime_sha256", "simulation_step", "architecture_rng_serialized_hex",
            "architecture_rng_sha256")
    for key in keys:
        audit.check(value.get(key) == previous.get(key), f"{label}: historical {key}")
    for key in ("source_parameters_rng_step_sha256", "frozen_source_attributes_sha256",
                "canonical_runtime_sha256", "architecture_rng_sha256", "parameter_sha256"):
        audit.digest(value.get(key), f"{label}: valid digest {key}")
    fields = value.get("canonical_runtime_fields", {})
    audit.check(len(fields) == previous.get("canonical_runtime_status_property_count"),
                label + ": every canonical private status field present")
    for key, digest in fields.items():
        audit.digest(digest, f"{label}: canonical field {key}")
    try:
        raw = bytes.fromhex(value.get("architecture_rng_serialized_hex"))
        exact = bool(raw) and hashlib.sha256(raw).hexdigest() == value.get("architecture_rng_sha256")
    except (TypeError, ValueError):
        exact = False
    audit.check(exact, label + ": full RNG serialization/digest")
    audit.check(value.get("architecture_rng_serialized_hex") == frozen[horizon]["architecture_rng_serialized_hex"],
                label + ": original frozen full RNG")
    audit.check(isinstance(value.get("node_count"), int) and value["node_count"] > 0,
                label + ": nonempty whole source graph")
    if expected is not None:
        audit.check(value == expected, label + ": exact original/candidate full record including private field digests")


def inspect_report(audit, path, historical, frozen, baseline_refs=None, allow_before_stop=False):
    data = load(path)
    prefix = str(path.parent.name)
    stopped = (allow_before_stop and data.get("status") == "failed"
               and data.get("error") == "soft budget before profile preparation")
    audit.check(data.get("schema_version") == 1 and (data.get("status") == "passed" or stopped),
                prefix + ": complete schema/status or explicit narrowly qualified trailing profiling stop")
    audit.check(data.get("profile") == "rauh" and data.get("seed") == 1, prefix + ": pinned profile/seed")
    audit.check(data.get("grid") == GRID, prefix + ": full incremental horizon grid")
    audit.check(data.get("warm_trajectories") == 5 and data.get("warm_exact_state_horizons") == WARM_GUARDS,
                prefix + ": five fresh warm trajectories and explicit neighboring guards")
    audit.check(data.get("threads") == data.get("blas_threads") == 1, prefix + ": serial one BLAS thread")
    audit.check(data.get("compile_enabled") == 1 and data.get("opt_level") == 2 and data.get("inline_enabled") == 1,
                prefix + ": ordinary production O2 compilation/inlining")
    audit.check(data.get("amapsim_source") == str(ROOT / "src/AMAPSim.jl"), prefix + ": loaded local package")
    audit.check(data.get("historical_report_sha256") == sha(HISTORICAL), prefix + ": preceding full O2 provenance")
    audit.check(data.get("frozen_metadata_sha256") == sha(FROZEN), prefix + ": original frozen input receipt provenance")
    audit.metric(data.get("package_load", {}), prefix + ": package load")
    audit.metric(data.get("harness_include", {}), prefix + ": harness include")
    before, after = data.get("source_sha256_before", {}), data.get("source_sha256_after", {})
    if stopped:
        original = json.loads((path.parent / "source-before.json").read_text())
        external = json.loads((path.parent / "source-after.json").read_text())
        internal = json.loads((path.parent / "internal-source-after.json").read_text())
        audit.check(bool(before) and before == internal.get("source_sha256")
                    and internal.get("source_files_unchanged") is True,
                    prefix + ": explicit post-exit internal protected hashes unchanged before edits")
        audit.check(bool(original.get("guard_sha256")) and original["guard_sha256"] == external.get("guard_sha256")
                    and external.get("source_files_unchanged") is True
                    and external.get("protected_file_count") == len(original["guard_sha256"]),
                    prefix + ": independent external protected hashes unchanged before edits")
        audit.check(data.get("profiles") is None, prefix + ": interrupted baseline allocation sampler honestly absent")
        original_measure = path.parent / "measure-source.jl"
        live_measure_name = str(path.parent.parent / "measure.jl")
        audit.check(original_measure.is_file() and sha(original_measure) == before.get(live_measure_name),
                    prefix + ": original failed child's complete measurement harness preserved byte-exactly")
    else:
        audit.check(bool(before) and before == after and data.get("source_files_unchanged") is True,
                    prefix + ": all measured source and input hashes unchanged during run")
    required = [ROOT / "src/AMAPSim.jl", ROOT / "src/models/architecture_development.jl",
                ROOT / "examples/interactive_growth/engine.jl", ROOT / "examples/interactive_growth/pipeline-oracle.jl",
                ROOT / "Project.toml", ROOT / "Manifest.toml", Path(data.get("project", "")), HISTORICAL, FROZEN]
    for key in ("pse_source", "mtg_source", "plantgeom_source"):
        required.append(Path(data.get(key, "")))
    for item in required:
        audit.check(str(item) in before, prefix + ": required guarded input " + str(item))
    all_src = {str(p) for p in (ROOT / "src").rglob("*.jl")}
    audit.check(all_src <= set(before), prefix + ": every current local production Julia source guarded")
    for key in ("pse_source", "mtg_source", "plantgeom_source"):
        dependency_root = Path(data[key]).parent
        audit.check({str(p) for p in dependency_root.rglob("*.jl")} <= set(before),
                    prefix + ": every loaded dependency source guarded " + key)
    priming, warm = data.get("priming_steps", []), data.get("warm_steps", [])
    audit.check(len(priming) == 13 and [r.get("horizon") for r in priming] == GRID,
                prefix + ": 13 ordered priming checkpoints")
    refs = {}
    for row in priming:
        h = row.get("horizon")
        audit.check(row.get("iteration") == 0 and row.get("exact_state_checked") is True
                    and row.get("status") == "exact_match", prefix + f": priming record {h}")
        audit.metric(row.get("timing", {}), prefix + f": priming {h}")
        observed = row.get("exact_state", {})
        state(audit, observed, historical, frozen, prefix + f": priming {h}",
              None if baseline_refs is None else baseline_refs.get(h))
        refs[h] = observed
    audit.check(len(warm) == 65 and [(r.get("iteration"), r.get("horizon")) for r in warm]
                == [(i, h) for i in range(1, 6) for h in GRID], prefix + ": full 5 by 13 fresh warm grid")
    for row in warm:
        h, iteration = row.get("horizon"), row.get("iteration")
        label = prefix + f": warm {iteration}/{h}"
        audit.metric(row.get("timing", {}), label, warm=h != 0)
        checked = h in WARM_GUARDS
        audit.check(row.get("exact_state_checked") is checked, label + ": declared guard scope")
        audit.check(row.get("status") == ("exact_match" if checked else "timed_only"), label + ": honest sample status")
        if checked:
            state(audit, row.get("exact_state", {}), historical, frozen, label, refs.get(h))
        else:
            audit.check("exact_state" not in row, label + ": no fabricated full-state record")
    setups = data.get("trajectory_setups", [])
    audit.check([r.get("iteration") for r in setups] == list(range(6)), prefix + ": six independent fresh setups")
    for row in setups:
        audit.metric(row.get("timing", {}), prefix + f": untimed fresh setup {row.get('iteration')}")
    if stopped:
        for name in ("cpu-flat.txt", "cpu-tree.txt"):
            text = (path.parent / name).read_text()
            match = re.search(r"Total snapshots:\s*(\d+)", text)
            audit.check(match is not None and int(match.group(1)) == 804,
                        prefix + ": completed CPU profile file has retained 804 snapshots " + name)
        # The raw failed status and missing allocation profile remain unchanged.
        # No new allocation-sampler result or ordinary successful process is inferred.
        return data, refs
    profile = data.get("profiles", {})
    cpu = profile.get("cpu_repetitions", [])
    cpu_requested = profile.get("cpu_repetitions_requested", 3)
    audit.check(cpu_requested in (0, 3) and len(cpu) == cpu_requested
                and [r.get("iteration") for r in cpu] == list(range(1, cpu_requested + 1)),
                prefix + ": declared separate CPU-sampled transition count")
    for row in cpu:
        audit.metric(row.get("timing_with_sampler", {}), prefix + ": CPU-sampled transition")
        state(audit, row.get("exact_state", {}), historical, frozen, prefix + ": CPU-sampled exact state", refs.get(2.25))
    audit.check(profile.get("allocation_sample_rate") == .002, prefix + ": allocation sampling probability")
    audit.metric(profile.get("allocation_timing_with_sampler", {}), prefix + ": allocation-sampled transition")
    state(audit, profile.get("allocation_exact_state", {}), historical, frozen,
          prefix + ": allocation-sampled exact state", refs.get(2.25))
    sample_path = path.parent / "allocation-samples.csv"
    compressed = not sample_path.is_file()
    if compressed:
        sample_path = path.parent / "allocation-samples.csv.gz"
    opener = (lambda: gzip.open(sample_path, "rt", newline="")) if compressed else (lambda: sample_path.open(newline=""))
    csv.field_size_limit(16 * 1024 * 1024)
    with opener() as stream:
        samples = list(csv.DictReader(stream))
    audit.check(len(samples) == profile.get("allocation_sample_count") and bool(samples), prefix + ": all sampled allocations retained")
    audit.check(sum(int(r["size_bytes"]) for r in samples) == profile.get("allocation_sampled_bytes"),
                prefix + ": observed sampled bytes reconcile")
    for row in samples:
        audit.check(bool(row["type"]) and bool(row["selected_source_frame"]) and bool(row["stack"]),
                    prefix + ": retained actual sampled type and full stack")
    for field, column in (("allocation_frames_top20", "selected_source_frame"), ("allocation_types_top20", "type")):
        aggregates = {}
        for sample in samples:
            label = sample[column]
            count, size = aggregates.get(label, (0, 0))
            aggregates[label] = (count + 1, size + int(sample["size_bytes"]))
        rows = profile.get(field, [])
        audit.check(len(rows) == min(20, len(aggregates)) and len({r["label"] for r in rows}) == len(rows),
                    prefix + ": complete unique top20 observed sample table " + field)
        for row in rows:
            audit.check((row.get("sampled_allocations"), row.get("sampled_bytes")) == aggregates.get(row.get("label")),
                        prefix + ": observed sample aggregate reconciles " + field)
        omitted = set(aggregates) - {r["label"] for r in rows}
        audit.check(not rows or not omitted or min(r["sampled_bytes"] for r in rows) >= max(aggregates[k][1] for k in omitted),
                    prefix + ": actual largest observed sampled-byte labels retained " + field)
    if cpu_requested:
        for name in ("cpu-flat.txt", "cpu-tree.txt"):
            audit.check((path.parent / name).stat().st_size > 0, prefix + ": CPU profile file " + name)
    return data, refs


def quantiles(values):
    if not values:
        return {"n": 0, "min": None, "median": None, "p95": None, "max": None, "raw": []}
    values = sorted(values)
    n = len(values)
    location = (n - 1) * .95
    lo, hi = math.floor(location), math.ceil(location)
    p95 = values[lo] * (hi - location) + values[hi] * (location - lo) if lo != hi else values[lo]
    return {"n": n, "min": values[0], "median": statistics.median(values), "p95": p95, "max": values[-1], "raw": values}


def inspect_narrow(audit, path, historical, frozen, baseline_refs):
    data = load(path)
    prefix = path.parent.name
    audit.check(data.get("schema_version") == 2 and data.get("kind") == "rauh_narrow_target_latency"
                and data.get("status") == "passed", prefix + ": completed narrow final target schema")
    audit.check(data.get("profile") == "rauh" and data.get("seed") == 1, prefix + ": pinned profile/seed")
    audit.check(data.get("grid") == [2.0, 2.25] and data.get("preparation_grid") == GRID[:9]
                and data.get("warm_trajectories") == 5, prefix + ": fresh identical quarter-step preparation grid")
    audit.check(data.get("threads") == data.get("blas_threads") == 1, prefix + ": serial one BLAS thread")
    audit.check(data.get("compile_enabled") == 1 and data.get("opt_level") == 2 and data.get("inline_enabled") == 1,
                prefix + ": normal production O2 compilation/inlining")
    audit.check(data.get("amapsim_source") == str(ROOT / "src/AMAPSim.jl"), prefix + ": loaded local package")
    audit.check(data.get("historical_report_sha256") == sha(HISTORICAL), prefix + ": preceding complete O2 pilot provenance")
    audit.check(data.get("frozen_metadata_sha256") == sha(FROZEN), prefix + ": original frozen RNG receipt provenance")
    audit.metric(data.get("package_load", {}), prefix + ": package load")
    audit.metric(data.get("harness_include", {}), prefix + ": harness include")
    before, after = data.get("source_sha256_before", {}), data.get("source_sha256_after", {})
    audit.check(bool(before) and before == after and data.get("source_files_unchanged") is True,
                prefix + ": all protected final candidate code, inputs and references unchanged")
    required = [ROOT / "src/AMAPSim.jl", ROOT / "src/models/architecture_development.jl",
                ROOT / "examples/interactive_growth/engine.jl", ROOT / "examples/interactive_growth/pipeline-oracle.jl",
                ROOT / "Project.toml", ROOT / "Manifest.toml", Path(data.get("project", "")), HISTORICAL, FROZEN,
                path.parent.parent / "measure.jl", path.parent.parent / "final-measure.jl",
                path.parent.parent / "final-driver.jl", Path(data.get("baseline_report", ""))]
    for name in ("pse_source", "mtg_source", "plantgeom_source"):
        required.append(Path(data.get(name, "")))
        dependency_root = Path(data[name]).parent
        audit.check({str(p) for p in dependency_root.rglob("*.jl")} <= set(before),
                    prefix + ": every loaded dependency source guarded " + name)
    for item in required:
        audit.check(str(item) in before, prefix + ": required protected input " + str(item))
    audit.check({str(p) for p in (ROOT / "src").rglob("*.jl")} <= set(before),
                prefix + ": every production Julia source guarded")
    final_source = path.parent.parent / "final-measure.jl"
    audit.check(sha(final_source) == before.get(str(final_source)),
                prefix + ": inspected narrow helper is the byte-protected measured source")
    text = final_source.read_text()
    preparation_text = text[text.index("Base.@noinline function prepare("):text.index("Base.@noinline function sample!(")]
    sample_text = text[text.index("Base.@noinline function sample!("):text.index("Base.@noinline function run(")]
    normalize = lambda value: re.sub(r"\s+", "", value)
    prep = normalize(preparation_text)
    ordered_prep = ("session=Base.invokelatest(R.fresh)", "GC.gc(true)", "forhinR.GRID",
                    "h==0&&continue", "h>2.0&&break", "Base.invokelatest(R.advance,session,h)",
                    "session.live_horizon=h")
    offset = -1
    ordered = True
    for token in ordered_prep:
        following = prep.find(token, offset + 1)
        ordered = ordered and following > offset
        offset = following
    audit.check(ordered and preparation_text.count("GC.gc(true)") == 1,
                prefix + ": actual preparation helper creates fresh seed1 state, full-GCs, then advances exact original quarter grid to2.0")
    compact_sample = normalize(sample_text)
    timed_call = "measured=@timedBase.invokelatest(R.advance,session,2.25)"
    audit.check(compact_sample.count(timed_call) == 1 and "GC.gc" not in sample_text,
                prefix + ": actual measured expression is only the original advance barrier with no extra post-preparation full-GC")
    priming, warm = data.get("priming_steps", []), data.get("warm_steps", [])
    audit.check(len(priming) == 1 and [r.get("iteration") for r in priming] == [0],
                prefix + ": one final-target priming sample")
    audit.check(len(warm) == 5 and [r.get("iteration") for r in warm] == list(range(1, 6)),
                prefix + ": five independent fresh final-target warm samples")
    for row in priming + warm:
        label = prefix + f": target sample {row.get('iteration')}"
        audit.check(row.get("from_horizon") == 2.0 and row.get("horizon") == 2.25
                    and row.get("status") == "exact_match", label + ": exact target transition")
        audit.check(row.get("sample_kind") == ("first_target_priming" if row.get("iteration") == 0 else "warm_fresh_target"),
                    label + ": explicit first-use/warm classification")
        audit.metric(row.get("timing", {}), label, warm=row.get("iteration", 0) > 0)
        audit.metric(row.get("preparation", {}), label + ": separate untimed fresh preparation")
        for name, h in (("exact_state_before", 2.0), ("exact_state_after", 2.25)):
            record = row.get(name, {})
            audit.check(record.get("horizon") == h, label + ": scientific checkpoint " + name)
            state(audit, record, historical, frozen, label + ": " + name, baseline_refs[h])
    audit.check("profiles" not in data, prefix + ": no invented final sampled profile or full-grid claim")
    return data, baseline_refs


def summarize(before, after):
    result = []
    horizons = [2.25] if after.get("kind") == "rauh_narrow_target_latency" else GRID[1:]
    for h in horizons:
        row = {"horizon": h, "metrics": {}}
        for key in METRICS:
            a = quantiles([x["timing"][key] for x in before["warm_steps"] if x["horizon"] == h])
            b = quantiles([x["timing"][key] for x in after["warm_steps"] if x["horizon"] == h])
            row["metrics"][key] = {"before": a, "after": b,
                "median_change_percent": (b["median"] / a["median"] - 1) * 100
                if a["median"] and b["median"] is not None else None}
        result.append(row)
    return result


def inspect_focused(audit, path, candidate):
    data = load(path)
    audit.check(data.get("status") == "passed", "focused functional tests passed")
    audit.check(data.get("source") == str(ROOT / "src/AMAPSim.jl"), "focused tests loaded measured local package")
    audit.check(data.get("threads") == 1 and data.get("opt_level") == 0 and data.get("inline_enabled") == 0,
                "focused O0/no-inline functional run explicitly separate from O2 timings")
    audit.check(data.get("julia_version") == candidate.get("julia_version"), "focused tests use same Julia version")
    counts = data.get("counts", {})
    passes = counts.get("passes", 0) + counts.get("cumulative_passes", 0)
    audit.check(passes == 857, "focused exact 857 passing assertions")
    for key in ("fails", "errors", "broken"):
        audit.check(counts.get(key) == counts.get("cumulative_" + key) == 0, "focused zero direct/cumulative " + key)
    expected_names = {"test-parameters.jl", "test-branching-kernels.jl", "test-geometry-kernels.jl",
                      "test-bud-state-copy.jl", "test-axis-owned-traversal.jl"}
    hashes = data.get("test_source_sha256", {})
    audit.check({Path(k).name for k in hashes} == expected_names and len(hashes) == 5
                and data.get("test_files_unchanged") is True, "focused exactly five original unchanged test files")
    external_before = json.loads((path.parent / "source-before.json").read_text())
    external_after = json.loads((path.parent / "source-after-current.json").read_text())
    audit.check(bool(external_before.get("guard_sha256"))
                and external_before["guard_sha256"] == external_after.get("guard_sha256")
                and not external_after.get("changed_since_run"), "focused complete external source inventory unchanged")
    for name, expected_hash in hashes.items():
        audit.check(external_before["guard_sha256"].get(name) == expected_hash and sha(name) == expected_hash,
                    "focused actual original test source hash " + name)
    arch = str(ROOT / "src/models/architecture_development.jl")
    audit.check(external_before["guard_sha256"].get(arch) == candidate["source_sha256_after"].get(arch),
                "focused tests exercise exactly measured architecture source")
    process = receipt(path.parent / "close-result.json")
    audit.check(normal(process), "focused functional child exits normally without deadline")
    return {"report": str(path.resolve()), "sha256": sha(path), "status": data.get("status"),
            "assertions_passed": passes, "file_count": len(hashes), "test_source_sha256": hashes,
            "opt_level": data.get("opt_level"), "inline_enabled": data.get("inline_enabled"),
            "scope": "Functional regression tests only; O0 timing is never pooled with O2 performance measurements",
            "process_receipt": process}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--before", type=Path, required=True)
    parser.add_argument("--after", type=Path, required=True)
    parser.add_argument("--budget-root", type=Path)
    parser.add_argument("--extra-receipt", type=Path, action="append", default=[])
    parser.add_argument("--expected-changed-source", action="append", default=[])
    parser.add_argument("--budget-seconds", type=float, default=600)
    parser.add_argument("--initial-budget-seconds", type=float, default=600,
                        help="Retain the initial planned ceiling separately when an explicit revised ceiling is supplied")
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--summary-md", type=Path)
    parser.add_argument("--verify-current", action="store_true")
    parser.add_argument("--allow-before-profiling-budget-stop", action="store_true",
                        help="Narrowly qualify completed original measurement block only; preserve its failed trailing profiling status")
    parser.add_argument("--diagnostic-run", type=Path, action="append", default=[],
                        help="Independently audit an unselected complete full-grid diagnostic candidate; never pool its timings")
    parser.add_argument("--focused-run", type=Path,
                        help="Audit the separate O0 functional regression receipt and five original test-file hashes")
    args = parser.parse_args()
    args.before, args.after = args.before.resolve(), args.after.resolve()
    args.diagnostic_run = [path.resolve() for path in args.diagnostic_run]
    args.extra_receipt = [path.resolve() for path in args.extra_receipt]
    args.focused_run = args.focused_run.resolve() if args.focused_run else None
    args.budget_root = args.budget_root.resolve() if args.budget_root else None
    audit = Audit()
    history = load(HISTORICAL)
    audit.check(history.get("status") == "passed_complete_pipeline", "reference full O2 pilot passed")
    historical = {r["exact_live_state"]["horizon"]: r["exact_live_state"] for r in history["frames"] if r["profile"] == "rauh"}
    frozen_data = load(FROZEN)
    audit.check(frozen_data.get("status") == "passed_preparation", "original frozen scene preparation passed")
    frozen = {r["horizon"]: r for r in frozen_data["snapshots"] if r["profile"] == "rauh"}
    before, refs = inspect_report(audit, args.before, historical, frozen,
                                 allow_before_stop=args.allow_before_profiling_budget_stop)
    final_narrow = load(args.after).get("kind") == "rauh_narrow_target_latency"
    after, _ = (inspect_narrow(audit, args.after, historical, frozen, refs) if final_narrow else
                inspect_report(audit, args.after, historical, frozen, refs))
    diagnostic_runs = []
    for diagnostic_path in args.diagnostic_run:
        diagnostic, _ = inspect_report(audit, diagnostic_path, historical, frozen, refs)
        audit.check(Path(diagnostic.get("baseline_report", "")).resolve() == args.before.resolve(),
                    "diagnostic candidate explicitly compared original report " + str(diagnostic_path))
        diagnostic_receipt = receipt(diagnostic_path.parent / "close-result.json")
        audit.check(normal(diagnostic_receipt), "unselected diagnostic candidate exited normally " + str(diagnostic_path))
        diagnostic_before = diagnostic["source_sha256_before"]
        original_before = before["source_sha256_before"]
        diagnostic_changed = sorted(k for k in set(diagnostic_before) & set(original_before)
                                    if diagnostic_before[k] != original_before[k]
                                    and str(ROOT) in k)
        audit.check(diagnostic_changed == [str(ROOT / "src/parameters/types.jl")],
                    "unselected inline-only hint changes exactly parameter types source")
        target_rows = [r for r in diagnostic["warm_steps"] if r["horizon"] == 2.25]
        diagnostic_runs.append({"report": str(diagnostic_path.resolve()), "sha256": sha(diagnostic_path),
                               "qualification": "complete full-grid diagnostic candidate, unselected; timings not pooled",
                               "production_sources_changed": diagnostic_changed,
                               "target_metrics": {key: quantiles([r["timing"][key] for r in target_rows]) for key in METRICS},
                               "allocation_profile_scope": "observed samples from unselected inline-only candidate, not original disjoint shares"})
    focused = inspect_focused(audit, args.focused_run, after) if args.focused_run else None
    audit.check(before["julia_version"] == after["julia_version"] == history["julia_version"], "same Julia serialization version")
    for key in ("project", "amapsim_source", "pse_source", "mtg_source", "plantgeom_source"):
        audit.check(before[key] == after[key], "same loaded environment provenance " + key)
    audit.check(after.get("baseline_report") and Path(after["baseline_report"]).resolve() == args.before.resolve(), "candidate explicitly compared selected original report")
    stopped = before.get("status") == "failed" and args.allow_before_profiling_budget_stop
    before_sha = (json.loads((args.before.parent / "internal-source-after.json").read_text())["source_sha256"]
                  if stopped else before["source_sha256_after"])
    after_sha = after["source_sha256_before"]
    if final_narrow:
        added = {str(args.after.parent.parent / n) for n in ("final-driver.jl", "final-measure.jl")}
        added.add(str(args.before))
        removed = {str(args.before.parent.parent / "driver.jl")}
        audit.check(set(after_sha) - set(before_sha) <= added and set(before_sha) - set(after_sha) <= removed,
                    "final protected inventory differs only by explicit narrow drivers and original report")
        audit.check(after.get("baseline_report_sha256") == sha(args.before), "final driver protected exact original full measurement report")
    else:
        audit.check(set(before_sha) == set(after_sha), "same protected source/input inventory across revisions")
    changed = sorted(k for k in set(before_sha) & set(after_sha) if before_sha[k] != after_sha[k])
    expected = args.expected_changed_source or [str(ROOT / "src/parameters/types.jl")]
    allowed_harness = {str(args.before.parent.parent / name) for name in ("driver.jl", "measure.jl")}
    harness_changes = sorted(set(changed) & allowed_harness)
    production_changes = sorted(set(changed) - allowed_harness)
    audit.check(production_changes == sorted(expected), "only declared production candidate changed between measurements")
    if stopped:
        original_text = (args.before.parent / "measure-source.jl").read_text()
        candidate_text = (args.after.parent.parent / "measure.jl").read_text()
        def uninstrumented_body(text):
            start = text.index("Base.@noinline function fresh()")
            end = text.index("Base.@noinline function profile_transition!")
            return text[start:end]
        audit.check(uninstrumented_body(original_text) == uninstrumented_body(candidate_text),
                    "fresh setup, measured incremental transition and state-check bodies byte-identical across harness revisions")
        original_external = json.loads((args.before.parent / "source-after.json").read_text())["guard_sha256"]
        candidate_external_data = json.loads((args.after.parent / "source-before.json").read_text())
        candidate_external = candidate_external_data["guard_sha256"]
        audit.check(set(original_external) == set(candidate_external),
                    "independent external repository/dependency protected inventory preserved across revisions")
        external_changed = sorted(k for k in set(original_external) & set(candidate_external)
                                  if original_external[k] != candidate_external[k])
        audit.check(external_changed == sorted(expected),
                    "independent external repository/dependency hashes change only declared production candidate")
        original_external_before = json.loads((args.before.parent / "source-before.json").read_text())
        if final_narrow:
            driver_path = args.after.parent.parent / "final-driver.jl"
            audit.check(candidate_external_data["driver_sha256"] == after_sha.get(str(driver_path)),
                        "final launcher driver matches internally protected measured driver bytes")
        else:
            audit.check(original_external_before["driver_sha256"] == candidate_external_data["driver_sha256"],
                        "identical launcher driver bytes across selected original/candidate children")
    if args.verify_current:
        current_after = after.get("source_sha256_after", {})
        audit.check(bool(current_after), "completed final after-source guard available for current-source verification")
        for name, expected_hash in current_after.items():
            audit.check(Path(name).is_file() and sha(name) == expected_hash, "current candidate still equals measured source " + name)
    budget_root = args.budget_root or args.before.parent.parent
    paths = set(args.extra_receipt)
    for folder in budget_root.iterdir():
        if folder.is_dir() and (folder / "launch-result.json").exists():
            final = folder / "close-result.json"
            audit.check(final.is_file(), "every launched child has final receipt " + str(folder))
            if final.is_file():
                paths.add(final)
    receipts = [receipt(p) for p in sorted(paths)]
    audit.check(bool(receipts), "all attempts accounted by external final receipts")
    for item in receipts:
        audit.check(not item["running"] and item["elapsed_seconds"] > 0, "completed child budget receipt " + item["path"])
    total = sum(x["elapsed_seconds"] for x in receipts)
    audit.check(total <= args.budget_seconds, "cumulative all-child budget respected")
    for path in (args.before.parent / "close-result.json", args.after.parent / "close-result.json"):
        matches = [r for r in receipts if Path(r["path"]).resolve() == path.resolve()]
        if path.parent.resolve() == args.before.parent.resolve() and stopped:
            qualified_stop = (len(matches) == 1 and not matches[0]["running"]
                              and matches[0]["exitcode"] == 1 and matches[0]["termsignal"] == 0
                              and not matches[0]["timed_out"])
            audit.check(qualified_stop, "completed original measurements precede explicit software profiling stop; no normal-exit claim")
        else:
            audit.check(len(matches) == 1 and normal(matches[0]), "qualifying selected child exits normally " + str(path))
    rows = summarize(before, after)
    target = next(r for r in rows if r["horizon"] == 2.25)
    allocation_delta = target["metrics"]["allocated_bytes"]["median_change_percent"]
    audit.check(isinstance(allocation_delta, (int, float)) and allocation_delta < 0,
                "target transition median allocation bytes reduced in completed comparison")
    cold = {"scope": "Different driver scopes; counters recorded separately, never subtracted from wall time or treated as a first-call optimization comparison.",
            "before": {"package_load": before["package_load"], "harness_include": before["harness_include"],
                       "first_fresh_setup": before["trajectory_setups"][0]["timing"],
                       "first_target_after_earlier_quarter_steps": next(r["timing"] for r in before["priming_steps"] if r["horizon"] == 2.25)},
            "after": {"package_load": after["package_load"], "harness_include": after["harness_include"]}}
    if final_narrow and after["priming_steps"]:
        cold["after"].update({"first_fresh_preparation_through2": after["priming_steps"][0]["preparation"],
                              "first_target_after_earlier_quarter_steps": after["priming_steps"][0]["timing"]})
    result = {"status": "passed" if not audit.failures else "failed", "checks": audit.checks,
              "failures": audit.failures, "before_report": str(args.before.resolve()),
              "after_report": str(args.after.resolve()), "before_sha256": sha(args.before), "after_sha256": sha(args.after),
              "production_sources_changed": production_changes, "harness_sources_changed": harness_changes,
              "original_measurement_block_qualified_after_trailing_profiling_stop": stopped,
              "original_raw_status": before.get("status"), "original_raw_error": before.get("error", ""),
              "original_allocation_profile_available": not stopped,
              "final_qualification_scope": "Rauh2→2.25 only with exact state before/after; no final later-horizon or geometry/render performance claim" if final_narrow else "full13-checkpoint incremental grid",
              "unselected_diagnostic_runs": diagnostic_runs,
              "focused_functional_tests": focused, "cold_metrics": cold,
              "qualification_counts": {
                  "original_timed_checkpoint_rows": len(before["priming_steps"]) + len(before["warm_steps"]),
                  "original_structurally_guarded_checkpoint_rows": sum(r.get("exact_state_checked") is True for r in before["priming_steps"] + before["warm_steps"]),
                  "final_priming_target_samples": len(after["priming_steps"]),
                  "final_warm_target_samples": len(after["warm_steps"]),
                  "final_exact_boundary_state_checks": 2 * (len(after["priming_steps"]) + len(after["warm_steps"])) if final_narrow else None,
                  "final_non_rng_private_fields_per_checkpoint": len(after["priming_steps"][0]["exact_state_after"]["canonical_runtime_fields"]) if final_narrow and after["priming_steps"] else None},
              "child_receipts": receipts,
              "cumulative_child_seconds": total, "budget_seconds": args.budget_seconds,
              "initial_planned_budget_seconds": args.initial_budget_seconds,
              "initial_planned_budget_exceeded": total > args.initial_budget_seconds,
              "earlier_unsuccessful_attempts": [x for x in receipts if not normal(x)],
              "horizons": rows,
              "limits": ["Five fresh warm trajectories per revision in one process pair; descriptive statistics only.",
                         "First-use compilation, package load, diagnostics, explicit GC, setup, report IO and profiling are separate.",
                         "Allocation samples are observed samples; inclusive CPU stacks overlap; neither is exact disjoint byte attribution.",
                         "Headless architecture measurement; this does not rerun rendering or geometry performance.",
                         *( ["Final candidate uses a narrower driver with identical quarter-step biological preparation and identical timed advance call, but fewer untimed canonical diagnostics and potentially different GC/heap history. Allocation volume/count is the primary comparison; timing differences are descriptive and not attributed entirely to the production patch."] if final_narrow else [] ),
                         *( ["Original child exited 1 after all 78 measurement rows and their declared scientific guards completed. Its trailing profiling protocol stopped before the allocation sampler; raw failed status is preserved. Completed CPU files and external post-exit source guards are qualified separately. No original allocation-profile type/source shares are claimed."] if stopped else [] )]}
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + "\n")
    if args.summary_md:
        lines = ["# Rauh incremental latency: before and after", "", f"Audit: **{result['status']}**, {audit.checks} checks; cumulative child budget {total:.3f}/{args.budget_seconds:g} s.", "",
                 "Five fresh warm repetitions per revision; values below are descriptive medians and observed ranges. Timing covers `advance_to!` only. All retained positive warm compilation/recompilation counters are zero.", "",
                 "| Horizon | Simulation ms before → after | Range ms before → after | Allocated MiB before → after | Allocations before → after | GC ms before → after |", "| --- | --- | --- | --- | --- | --- |"]
        if args.budget_seconds != args.initial_budget_seconds:
            lines[4:4] = [f"The explicitly selected {args.budget_seconds:g}-second ceiling supersedes the initial {args.initial_budget_seconds:g}-second plan; every attempted child remains included.", ""]
        for row in rows:
            m = row["metrics"]
            t, b, n, gc = (m[k] for k in ("seconds", "allocated_bytes", "allocation_count", "gc_seconds"))
            if not t["before"]["n"] or not t["after"]["n"]:
                lines.append(f"| {row['horizon']:g} | Incomplete comparison | — | — | — | — |")
                continue
            lines.append(f"| {row['horizon']:g} | {t['before']['median']*1e3:.3f} → {t['after']['median']*1e3:.3f} | [{t['before']['min']*1e3:.3f}, {t['before']['max']*1e3:.3f}] → [{t['after']['min']*1e3:.3f}, {t['after']['max']*1e3:.3f}] | {b['before']['median']/2**20:.3f} → {b['after']['median']/2**20:.3f} | {n['before']['median']:,.0f} → {n['after']['median']:,.0f} | {gc['before']['median']*1e3:.3f} → {gc['after']['median']*1e3:.3f} |")
        lines += ["", "Full raw values, min/median/p95/max, source changes, process receipts and qualification failures are retained in the JSON audit. Profiling, startup and first-trajectory counters remain in each original measurement report.", "", *result["limits"], ""]
        lines += ["", "First-use target counters are separate from all five warm samples:", "",
                  "| Revision | First target wall s | Compile-counter s | Recompile-counter s |",
                  "| --- | --- | --- | --- |"]
        for name in ("before", "after"):
            first = cold[name].get("first_target_after_earlier_quarter_steps")
            if first:
                lines.append(f"| {name} | {first['seconds']:.6f} | {first['compile_seconds']:.6f} | {first['recompile_seconds']:.6f} |")
        lines += ["", cold["scope"], ""]
        if final_narrow and after["priming_steps"]:
            lines += ["All 12 final boundary checks (before and after the transition on six fresh plants) match the original and historical reference source attributes, parameters, canonical private runtime and full serialized architecture RNG at horizons 2.0 and 2.25. These include all 16 non-RNG status fields, the complete RNG state and the PSE step; later horizons are outside final-candidate qualification.", ""]
        if focused:
            lines += [f"Separate O0 functional validation: **{focused['assertions_passed']} assertions pass** across five unchanged original test files; zero failures, errors or broken tests. Its elapsed time counts toward the process budget and contributes no O2 timing sample.", ""]
        args.summary_md.write_text("\n".join(lines))
        summary = {key: result[key] for key in ("status", "checks", "cumulative_child_seconds", "budget_seconds",
                   "initial_planned_budget_seconds", "initial_planned_budget_exceeded", "final_qualification_scope",
                   "horizons", "cold_metrics", "focused_functional_tests", "unselected_diagnostic_runs", "qualification_counts", "limits")}
        args.summary_md.with_suffix(".json").write_text(json.dumps(summary, indent=2) + "\n")
    print(json.dumps({"status": result["status"], "checks": audit.checks, "failures": audit.failures,
                      "cumulative_child_seconds": total, "target": target}))
    return 0 if not audit.failures else 1


if __name__ == "__main__":
    sys.exit(main())
