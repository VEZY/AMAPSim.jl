"""Offline audit and descriptive summary. Never launches Julia."""
from pathlib import Path
import argparse
import hashlib
import json
import math
import re
import statistics
import tomllib

METRICS = ("seconds", "compile_seconds", "recompile_seconds", "allocated_bytes",
           "allocation_count", "gc_seconds")
DIGESTS = ("semantic_sha256", "geometry_rng_sha256", "geometry_objects_sha256",
           "persisted_attributes_sha256", "geometry_table_sha256", "per_owner_mesh_sha256",
           "merged_mesh_sha256")
PHASES = ("geometry", "materialization", "geometry_and_materialization")
HEX64 = re.compile(r"[0-9a-f]{64}")
HISTORICAL_REFERENCE_SHA256 = "cfd54a2177ca1b65e2662f56e9f3ad40d3c3181e3e172515d3162f6983ab7fd7"


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def load(path):
    with Path(path).open("rb") as stream:
        return tomllib.load(stream)


def receipt(path):
    raw = json.loads(Path(path).read_text())
    text = "\n".join(x.get("text", "") for x in raw["result"]["content"])
    result = {"path": str(Path(path).resolve()), "sha256": sha(path)}
    for key in ("elapsed_seconds", "running", "exitcode", "termsignal", "timed_out"):
        pattern = (r"([0-9.eE+-]+)" if key == "elapsed_seconds" else
                   r"(true|false)" if key in ("running", "timed_out") else r"(-?\d+)")
        match = re.search(rf"{key}\s*=\s*{pattern}", text)
        if not match:
            raise ValueError(f"missing {key} in final receipt {path}")
        value = match.group(1)
        result[key] = (value == "true" if key in ("running", "timed_out") else
                       float(value) if key == "elapsed_seconds" else int(value))
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("report", type=Path)
    parser.add_argument("--budget-root", type=Path, required=True)
    parser.add_argument("--budget-seconds", type=float, default=900.0)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--summary", type=Path, required=True)
    parser.add_argument("--historical-reference", type=Path,
                        help="Optional accepted perf3-view comparison; exact SHA is pinned in this auditor")
    args = parser.parse_args()
    report = load(args.report)
    checks, failures = 0, []

    def check(ok, label):
        nonlocal checks
        checks += 1
        if not ok:
            failures.append(label)

    def metric(value, label, warm=False):
        for key in METRICS:
            item = value.get(key)
            check(isinstance(item, (float, int)) and not isinstance(item, bool)
                  and math.isfinite(item) and item >= 0, f"{label}: valid {key}")
        if warm:
            check(value.get("compile_seconds") == value.get("recompile_seconds") == 0,
                  f"{label}: zero warm compilation and recompilation")

    check(report.get("status") == "passed_exact_partial_frame_prototype", "complete successful report")
    check(report.get("profiles") == ["rauh", "merisier"], "profile order")
    check(report.get("targets") == [i / 4 for i in range(13)], "exact quarter-state grid")
    check(report.get("cycles") == [0, 1, 2], "one priming plus two warm cycles")
    check(report.get("prepared_snapshot_count") == 26, "26 frozen states")
    check(report.get("threads") == 1 and report.get("opt_level") == 2
          and report.get("inline_enabled") == 1, "ordinary single-threaded O2 and inlining")
    check(report.get("geometry_seed") == 0 and report.get("seed") == 1
          and report.get("internode_sides") == 8 and report.get("cap_ends") is False,
          "unchanged seeds and tessellation")
    check(0 < report.get("soft_budget_seconds", math.inf)
          < report.get("hard_budget_seconds", math.inf) <= args.budget_seconds, "bounded child protocol")
    before, after = report.get("source_sha256_before", {}), report.get("source_sha256_after", {})
    check(report.get("source_files_unchanged") is True and before == after and len(before) > 100,
          "protected source/input hashes identical")
    for path, expected in before.items():
        check(isinstance(expected, str) and HEX64.fullmatch(expected) is not None,
              f"valid protected digest: {path}")
        check(Path(path).is_file() and sha(path) == expected, f"current protected bytes match: {path}")
    prepared = Path(report["prepared_inputs"])
    metadata = load(str(prepared) + ".toml")
    check(sha(prepared) == report.get("prepared_inputs_sha256")
          == metadata.get("serialized_inputs_sha256"), "byte-pinned frozen input binary")
    check(sha(str(prepared) + ".toml") == report.get("prepared_metadata_sha256"), "frozen metadata bytes")
    check(metadata.get("status") == "passed_preparation" and metadata.get("source_files_unchanged") is True,
          "successful immutable frozen preparation")
    frozen = {(x["profile"], x["horizon"]): x for x in metadata["snapshots"]}
    historical = {}
    historical_receipt = None
    if args.historical_reference is not None:
        historical_report = load(args.historical_reference)
        historical_sha = sha(args.historical_reference)
        check(historical_sha == HISTORICAL_REFERENCE_SHA256, "historical accepted reference byte pin")
        check(historical_report.get("status") == "passed_exact_comparison"
              and historical_report.get("source_files_unchanged") is True,
              "historical reference reports successful immutable comparison")
        historical_rows = historical_report.get("pairs", [])
        check(len(historical_rows) == 104, "historical reference has all 104 accepted pairs")
        for index, old_row in enumerate(historical_rows):
            label = f"historical pair {index + 1}"
            old_key = (old_row["profile"], old_row["horizon"])
            old_candidate = old_row["candidate"]
            compatible = all(isinstance(old_candidate.get(field), str)
                             and HEX64.fullmatch(old_candidate[field]) is not None
                             for field in DIGESTS)
            check(compatible, label + ": compatible exact digest encoding")
            check(old_row.get("status") == "exact_match", label + ": accepted exact pair")
            check(old_key in frozen, label + ": known frozen state")
            if old_key in frozen:
                check(old_row.get("prepared_architecture_rng_sha256")
                      == frozen[old_key].get("architecture_rng_sha256"),
                      label + ": architecture RNG matches frozen preparation")
            if old_key in historical:
                previous = historical[old_key]
                check([old_candidate.get(field) for field in DIGESTS]
                      == [previous["candidate"].get(field) for field in DIGESTS]
                      and old_candidate.get("geometry_rng_serialized_hex")
                      == previous["candidate"].get("geometry_rng_serialized_hex"),
                      label + ": historical repetitions have identical exact scientific values")
            elif compatible:
                historical[old_key] = old_row
        check(set(historical) == set(frozen), "historical reference covers all 26 frozen states")
        historical_receipt = dict(
            path=str(args.historical_reference.resolve()), sha256=historical_sha,
            expected_sha256=HISTORICAL_REFERENCE_SHA256, accepted_pairs=len(historical_rows),
            unique_states=len(historical), new_pairs_compared=0,
            new_path_comparisons=0, scientific_value_comparisons=0)
    expected_grid = [(p, c, i / 4) for p in ("rauh", "merisier") for c in range(3) for i in range(13)]
    pairs = report.get("pairs", [])
    check([(x.get("profile"), x.get("cycle"), x.get("horizon")) for x in pairs] == expected_grid,
          "all 78 exact profile/cycle/horizon pairs in order")
    previous_stats, baseline, warm = {}, {}, []
    for index, row in enumerate(pairs):
        label = f"pair {index + 1} {row.get('profile')} c{row.get('cycle')} h{row.get('horizon')}"
        key = (row["profile"], row["horizon"])
        provenance = frozen[key]
        check(row.get("status") == "passed_exact" and row.get("frozen_attributes_parameters_unchanged") is True,
              label + ": exact success and immutable source")
        for field, source in (("frozen_architecture_rng_sha256", "architecture_rng_sha256"),
                              ("frozen_architecture_rng_serialized_hex", "architecture_rng_serialized_hex"),
                              ("frozen_preparation_source_sha256", "source_sha256")):
            check(row.get(field) == provenance.get(source), label + ": " + field)
        check(sorted(row.get("order", [])) == ["full", "incremental"], label + ": both paths once")
        check(row.get("sample_kind") == ("priming_trajectory" if row["cycle"] == 0 else "warm_trajectory"),
              label + ": declared warm/priming scope")
        full, candidate = row["full"], row["incremental"]
        if historical_receipt is not None and key in historical:
            old_row = historical[key]
            old_candidate = old_row["candidate"]
            for side, values in (("full", full), ("incremental", candidate)):
                for field in (*DIGESTS, "geometry_rng_serialized_hex"):
                    check(values.get(field) == old_candidate.get(field),
                          label + f": {side} matches accepted historical {field}")
                    historical_receipt["scientific_value_comparisons"] += 1
                historical_receipt["new_path_comparisons"] += 1
            check(row.get("frozen_architecture_rng_sha256")
                  == old_row.get("prepared_architecture_rng_sha256"),
                  label + ": architecture RNG matches accepted historical provenance")
            historical_receipt["scientific_value_comparisons"] += 1
            historical_receipt["new_pairs_compared"] += 1
        for field in DIGESTS:
            check(full.get(field) == candidate.get(field), label + ": exact " + field)
            check(isinstance(full.get(field), str) and HEX64.fullmatch(full[field]) is not None,
                  label + ": valid " + field)
        check(full.get("geometry_rng_serialized_hex") == candidate.get("geometry_rng_serialized_hex"),
              label + ": full serialized geometry RNG bytes equal")
        for side, values in (("full", full), ("incremental", candidate)):
            rng_bytes = bytes.fromhex(values["geometry_rng_serialized_hex"])
            check(hashlib.sha256(rng_bytes).hexdigest() == values["geometry_rng_sha256"],
                  label + f": {side} RNG byte/hash binding")
            check(values.get("actual_materialization_matches_ordinary_diagnostic") is True,
                  label + f": {side} actual returned mesh compared with ordinary reference")
            for phase in PHASES:
                metric(values[phase], label + f": {side} {phase}", warm=row["cycle"] > 0)
            metric(values["snapshot_copy"], label + f": {side} detached copy")
        check(full.get("geometry_owner_count") == candidate.get("geometry_owner_count"), label + ": owner count")
        stats = candidate["cache"]
        check(0 <= stats.get("entries", math.inf) <= candidate["geometry_owner_count"] + 1, label + ": bounded entries")
        for scope in ("last", "total"):
            for field in ("prefix_hits", "prefix_misses", "postfix_hits", "postfix_misses", "fallbacks", "evictions"):
                value = stats[scope].get(field)
                check(isinstance(value, int) and not isinstance(value, bool) and value >= 0,
                      label + f": nonnegative {scope} {field}")
        cycle_key = (row["profile"], row["cycle"])
        old = previous_stats.get(cycle_key, dict(prefix_hits=0, prefix_misses=0, postfix_hits=0, postfix_misses=0, fallbacks=0, evictions=0))
        for field in old:
            check(stats["total"][field] == old[field] + stats["last"][field], label + f": cumulative {field}")
        previous_stats[cycle_key] = stats["total"]
        if key in baseline:
            check([full[x] for x in DIGESTS] == baseline[key], label + ": repeatable full semantic values")
        else:
            baseline[key] = [full[x] for x in DIGESTS]
        if row["cycle"] > 0:
            warm.append(row)
    check(len(warm) == 52, "52 warm pairs / 104 warm path observations")
    for profile in ("rauh", "merisier"):
        rows = [row for row in pairs if row["profile"] == profile]
        counted = {field: sum(row["incremental"]["cache"]["last"][field] for row in rows)
                   for field in ("prefix_hits", "postfix_hits")}
        check(sum(counted.values()) > 0, profile + ": genuine partial frame reuse observed")
        check(report.get(profile + "_observed_frame_reuse") == counted,
              profile + ": frame reuse summary binds detailed counters")
    cycles = report.get("memory_cycles", [])
    check([(x["profile"], x["cycle"]) for x in cycles] == [(p, c) for p in ("rauh", "merisier") for c in range(3)],
          "all six memory/cache cycles")
    for row in cycles:
        label = f"memory {row['profile']} cycle {row['cycle']}"
        check(row.get("source_node_weakref_count", 0) > 0, label + ": all detached node weakrefs recorded")
        check(row.get("all_detached_source_nodes_collected_with_populated_cache") is True,
              label + ": populated cache owns no detached nodes")
        check(row.get("cleared_cache_object_collected") is True, label + ": cache object collected")
        check(row.get("cache_entries_after_clear") == row["after_clear"].get("entries") == 0,
              label + ": empty! removes all entries")
        check(all(x == 0 for scope in ("last", "total") for x in row["after_clear"][scope].values()),
              label + ": empty! resets all counters")
    launches = sorted(args.budget_root.rglob("launch-args.json"))
    check(bool(launches), "at least one controlled Julia child launch")
    receipts = []
    for launch in launches:
        closed = launch.parent / "close-result.json"
        check(closed.is_file(), f"launched child has final receipt: {launch.parent}")
        if closed.is_file():
            item = receipt(closed)
            check(item["running"] is False and math.isfinite(item["elapsed_seconds"])
                  and item["elapsed_seconds"] >= 0, f"closed child has finite elapsed: {launch.parent}")
            receipts.append(item)
    total = sum(x["elapsed_seconds"] for x in receipts)
    check(total <= args.budget_seconds, "all attempted Julia children fit cumulative budget")
    selected_receipts = [x for x in receipts if Path(x["path"]).parent == args.report.resolve().parent]
    check(len(selected_receipts) == 1, "comparison report binds exactly one child receipt")
    for item in selected_receipts:
        check(item["exitcode"] == item["termsignal"] == 0 and item["timed_out"] is False,
              "selected comparison child exits normally")
        check(item["elapsed_seconds"] <= report["hard_budget_seconds"], "comparison child obeys hard cap")
    summary = {}
    for profile in ("rauh", "merisier"):
        selected = [x for x in warm if x["profile"] == profile and x["horizon"] > 0]
        if not selected:
            continue
        summary[profile] = {}
        for phase in PHASES:
            summary[profile][phase] = {}
            for measure in ("seconds", "allocated_bytes", "allocation_count"):
                full = [x["full"][phase][measure] for x in selected]
                candidate = [x["incremental"][phase][measure] for x in selected]
                ratios = [a / b for a, b in zip(full, candidate) if b > 0]
                paired_changes = [100.0 * (b / a - 1.0) for a, b in zip(full, candidate) if a > 0]
                summary[profile][phase][measure] = dict(
                    count=len(full), full_median=statistics.median(full),
                    incremental_median=statistics.median(candidate),
                    paired_speedup_median=statistics.median(ratios) if ratios else None,
                    paired_speedup_min=min(ratios) if ratios else None,
                    paired_speedup_max=max(ratios) if ratios else None,
                    paired_change_percent_median=statistics.median(paired_changes) if paired_changes else None,
                    paired_change_percent_min=min(paired_changes) if paired_changes else None,
                    paired_change_percent_max=max(paired_changes) if paired_changes else None,
                    paired_change_percent_count=len(paired_changes),
                    candidate_less_count=sum(b < a for a, b in zip(full, candidate)),
                    candidate_equal_count=sum(b == a for a, b in zip(full, candidate)),
                    candidate_more_count=sum(b > a for a, b in zip(full, candidate)))
        summary[profile]["horizon3"] = [x for x in selected if x["horizon"] == 3.0]
        summary[profile]["frame_counters_by_horizon"] = [
            dict(horizon=horizon,
                 samples=[row["incremental"]["cache"]["last"]
                          for row in selected if row["horizon"] == horizon])
            for horizon in sorted({row["horizon"] for row in selected})]
        summary[profile]["frame_cycle_totals"] = [
            dict(cycle=row["cycle"], total=row["before_clear"]["total"],
                 entries=row["before_clear"]["entries"],
                 cache_size_bytes_before_clear=row.get("cache_size_bytes_before_clear"),
                 cache_size_bytes_after_clear=row["cache_size_bytes_after_clear"])
            for row in cycles if row["profile"] == profile]
    output = dict(status="passed" if not failures else "failed", checks=checks, failures=failures,
                  report_path=str(args.report.resolve()), report_sha256=sha(args.report),
                  cumulative_child_seconds=total, budget_seconds=args.budget_seconds,
                  child_receipts=receipts, exact_pairs=len(pairs), warm_pairs=len(warm),
                  warm_phase_records=len(warm) * 2 * len(PHASES), cache_cycles=len(cycles), summary=summary)
    output["historical_reference"] = historical_receipt
    args.output.write_text(json.dumps(output, indent=2) + "\n")
    lines = ["# Partial frame reconstruction prototype", "",
             f"Audit: **{output['status']}**, {checks} checks; {len(pairs)} exact pairs; "
             f"{len(warm)} warm pairs; cumulative children {total:.3f}/{args.budget_seconds:g} s.", "",
             "The candidate reuses pure prefix/postfix frame calculations while invoking every hook and prototype constructor. Both paths materialize meshes without a mesh cache. "
             "Geometry and materialization timings are separate; total includes both. These are descriptive same-process results.", "",
             "Positive paired change means the cached path costs more. Paired percentages compare each matched observation "
             "before taking the median; ratios of pooled medians can differ because horizons mix plant sizes. "
             "The less/equal/more columns count cached values relative to the full path.", "",
             "| Profile / phase | Measure | Full median | Cached median | Median full/cached ratio | Median paired change | Less / equal / more |",
             "| --- | --- | ---: | ---: | ---: | ---: | ---: |"]
    for profile, data in summary.items():
        for phase in PHASES:
            for measure, label, scale in (("seconds", "ms", 1000),
                                           ("allocated_bytes", "bytes", 1),
                                           ("allocation_count", "allocations", 1)):
                values = data[phase][measure]
                before = values["full_median"] * scale
                after = values["incremental_median"] * scale
                before_text = f"{before:,.3f}" if measure == "seconds" else f"{before:,.1f}"
                after_text = f"{after:,.3f}" if measure == "seconds" else f"{after:,.1f}"
                lines.append(f"| {profile} / {phase} | {label} | {before_text} | {after_text} | "
                             f"{values['paired_speedup_median']:.3f}x | "
                             f"{values['paired_change_percent_median']:+.3f}% | "
                             f"{values['candidate_less_count']} / {values['candidate_equal_count']} / "
                             f"{values['candidate_more_count']} |")
    lines += ["", "Frame cache counters below list warm cycles 1 and 2 separately; hits represent calculations skipped, "
              "while every hook/prototype constructor still runs. Entries are measured after each reconstruction.", "",
              "| Profile / horizon | Prefix hits / misses, c1; c2 | Postfix hits / misses, c1; c2 | Fallbacks, c1; c2 | Entries, c1; c2 |",
              "| --- | ---: | ---: | ---: | ---: |"]
    for profile in ("rauh", "merisier"):
        for horizon in (i / 4 for i in range(1, 13)):
            rows = [row for row in warm if row["profile"] == profile and row["horizon"] == horizon]
            rows.sort(key=lambda row: row["cycle"])
            prefix = "; ".join(f"{row['incremental']['cache']['last']['prefix_hits']} / "
                               f"{row['incremental']['cache']['last']['prefix_misses']}" for row in rows)
            postfix = "; ".join(f"{row['incremental']['cache']['last']['postfix_hits']} / "
                                f"{row['incremental']['cache']['last']['postfix_misses']}" for row in rows)
            fallback = "; ".join(str(row["incremental"]["cache"]["last"]["fallbacks"]) for row in rows)
            entries_text = "; ".join(str(row["incremental"]["cache"]["entries"]) for row in rows)
            lines.append(f"| {profile} / {horizon:g} | {prefix} | {postfix} | {fallback} | {entries_text} |")
    lines += ["", "Warm observations: 24 positive-horizon pairs per profile. Source attributes, geometry objects/tables, "
              "per-owner world meshes, actual merged vertices/faces/ordered owners and full geometry RNG bytes match exactly. "
              "Frozen preparation records preserve architecture RNG provenance; no architecture simulation runs in this comparison child.",
              "", "This does not establish skipped AMAP view construction, skipped callback execution, rendering/FPS, long-duration memory stability or general geometry support."]
    if historical_receipt is not None:
        lines += ["", f"Accepted historical reference SHA256: {historical_receipt['sha256']}. "
                  f"Compared {historical_receipt['new_pairs_compared']} new pairs / "
                  f"{historical_receipt['new_path_comparisons']} paths with its {historical_receipt['unique_states']} states: "
                  f"{historical_receipt['scientific_value_comparisons']} exact scientific-value comparisons, "
                  "including full geometry RNG bytes and architecture RNG provenance."]
    if failures:
        lines += ["", "Audit failures:"] + ["- " + item for item in failures]
    args.summary.write_text("\n".join(lines) + "\n")
    print(json.dumps({k: output[k] for k in ("status", "checks", "failures", "exact_pairs", "warm_pairs",
                                           "warm_phase_records", "cumulative_child_seconds")}, indent=2))
    return 0 if not failures else 1


if __name__ == "__main__":
    raise SystemExit(main())
