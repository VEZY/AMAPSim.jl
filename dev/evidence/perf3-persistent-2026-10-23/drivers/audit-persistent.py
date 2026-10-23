"""Offline exactness, budget and descriptive performance audit. Never runs Julia."""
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
PHASES = ("geometry", "materialization", "frame_total")
DIGESTS = ("semantic_sha256", "attributes_sha256", "geometry_objects_sha256",
           "geometry_table_sha256", "per_owner_mesh_sha256", "merged_mesh_sha256",
           "geometry_rng_sha256")
INPUT_SHA = "37a99ca55f44ce4f0918fa89785d81a6de4922ad8eeee7b05a8536d8f6db4667"
METADATA_SHA = "b2b8ef941cf84ebd65d1be4aaf809ea8169867a7e490fe061cf52c121f7acfca"
PG_TREE = "b0530e2c65a9d04df263417f89a23627fc34259a"
HEX64 = re.compile(r"[0-9a-f]{64}")


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def load(path):
    with Path(path).open("rb") as stream:
        return tomllib.load(stream)


def receipt(path):
    raw = json.loads(Path(path).read_text())
    text = "\n".join(item.get("text", "") for item in raw["result"]["content"])
    parsed = {"path": str(Path(path).resolve()), "sha256": sha(path)}
    for key in ("elapsed_seconds", "running", "exitcode", "termsignal", "timed_out"):
        pattern = (r"([0-9.eE+-]+)" if key == "elapsed_seconds" else
                   r"(true|false)" if key in ("running", "timed_out") else r"(-?\d+)")
        match = re.search(rf"{key}\s*=\s*{pattern}", text)
        if not match:
            raise ValueError(f"missing {key} in {path}")
        value = match.group(1)
        parsed[key] = (value == "true" if key in ("running", "timed_out") else
                       float(value) if key == "elapsed_seconds" else int(value))
    parsed["normal_exit"] = (parsed["exitcode"] == parsed["termsignal"] == 0
                             and not parsed["running"] and not parsed["timed_out"])
    return parsed


class Audit:
    def __init__(self):
        self.checks = 0
        self.failures = []

    def check(self, condition, label):
        self.checks += 1
        if not condition:
            self.failures.append(label)

    def metric(self, value, label, warm=False):
        for field in METRICS:
            item = value.get(field)
            self.check(isinstance(item, (int, float)) and not isinstance(item, bool)
                       and math.isfinite(item) and item >= 0, label + ": valid " + field)
        if warm:
            self.check(value.get("compile_seconds") == value.get("recompile_seconds") == 0,
                       label + ": zero warm compilation/recompilation")


def summarize(full, candidate):
    result = {}
    for field in ("seconds", "allocated_bytes", "allocation_count"):
        before = [row[field] for row in full]
        after = [row[field] for row in candidate]
        changes = [100 * (b / a - 1) for a, b in zip(before, after) if a > 0]
        result[field] = dict(count=len(before), full_median=statistics.median(before),
                             persistent_median=statistics.median(after),
                             paired_change_percent_median=statistics.median(changes) if changes else None,
                             persistent_less_count=sum(b < a for a, b in zip(before, after)),
                             persistent_equal_count=sum(b == a for a, b in zip(before, after)),
                             persistent_more_count=sum(b > a for a, b in zip(before, after)))
    return result


def audit_report(audit, report, path, receipts):
    failures_before = len(audit.failures)
    check = audit.check
    label = report["profile"]
    check(report["status"] == "passed_exact_short_gate", label + ": complete exact report")
    check(report["kind"] == "persistent_view_short_gate" and report["schema_version"] == 1,
          label + ": expected schema")
    check(report["horizons"] == [2.0, 2.25] and report["cycles"] == [0, 1, 2],
          label + ": short transition protocol")
    check(report["seed"] == 1 and report["geometry_seed"] == 0
          and report["internode_sides"] == 8 and report["cap_ends"] is False,
          label + ": seeds and tessellation unchanged")
    check(report["plantgeom_version"] == report["registered_plantgeom"]["version"] == "0.20.0"
          and report["registered_plantgeom"]["git-tree-sha1"] == PG_TREE
          and "path" not in report["registered_plantgeom"], label + ": registered PlantGeom provenance")
    check(0 < report["soft_seconds"] < report["hard_seconds"] <= 240,
          label + ": bounded child protocol")
    before, after = report["source_sha256_before"], report["source_sha256_after"]
    check(report["source_files_unchanged"] is True and before == after and len(before) > 100,
          label + ": protected source bytes unchanged")
    for source, expected in before.items():
        check(isinstance(expected, str) and HEX64.fullmatch(expected) is not None,
              label + ": valid source SHA " + source)
        check(Path(source).is_file() and sha(source) == expected, label + ": current source SHA " + source)
    for suffix in ("/persistent-gate.jl", "/benchmark/persistent_geometry_view.jl", "/src/AMAPSim.jl"):
        check(any(source.endswith(suffix) for source in before), label + ": protected " + suffix)
    project = Path(report["active_project"])
    check(str(project) in before and str(project.parent / "Manifest.toml") in before,
          label + ": project and manifest protected")
    check(report["amapsim_source"] in before and report["plantgeom_source"] in before,
          label + ": loaded AMAPSim/PlantGeom sources protected")
    inputs = Path(report["prepared_inputs"])
    metadata = load(str(inputs) + ".toml")
    check(sha(inputs) == report["prepared_inputs_sha256"] == INPUT_SHA,
          label + ": frozen binary byte pin")
    check(sha(str(inputs) + ".toml") == report["prepared_metadata_sha256"] == METADATA_SHA,
          label + ": frozen metadata byte pin")
    check(metadata["status"] == "passed_preparation" and metadata["source_files_unchanged"] is True
          and metadata["julia_version"] == report["julia_version"], label + ": accepted frozen provenance")
    frozen = {(row["profile"], row["horizon"]): row for row in metadata["snapshots"]}
    bound = [item for item in receipts if Path(item["path"]).parent == path.parent.resolve()]
    check(len(bound) == 1, label + ": exactly one child receipt bound to report")
    for item in bound:
        check(item["normal_exit"], label + ": accepted child normal exit")
        check(item["elapsed_seconds"] <= report["hard_seconds"], label + ": obeyed hard cap")
    for field in ("imports", "helpers_include", "prototype_include", "prototype_install", "deserialization"):
        audit.metric(report[field], label + ": " + field)
    rows = report["transitions"]
    check([row["cycle"] for row in rows] == [0, 1, 2], label + ": all three exact transitions")
    canonical = {}
    for row in rows:
        cycle = row["cycle"]
        row_label = f"{label} c{cycle}"
        check(row["status"] == "passed_exact" and row["sample_kind"] == ("priming" if cycle == 0 else "warm"),
              row_label + ": exact and correctly labeled")
        check(row["order"] == (["full", "persistent"] if cycle % 2 == 0 else ["persistent", "full"]),
              row_label + ": alternating order")
        check(row["source_nodes_collected_with_populated_buffer"] is True
              and row["source_node_weakref_count"] > 0, row_label + ": source nodes collect with buffer alive")
        check(row["buffer_size_bytes_before_clear"] >= row["buffer_size_bytes_after_clear"] >= 0,
              row_label + ": valid before/after-clear reachable size")
        for side in ("full", "persistent"):
            values = row["paths"][side]
            audit.metric(values["constructor"], row_label + ": " + side + " constructor", warm=cycle > 0)
            check([frame["horizon"] for frame in values["frames"]] == [2.0, 2.25],
                  row_label + ": " + side + " both frames")
            for name in METRICS:
                expected = values["constructor"][name] + sum(frame["frame_total"][name] for frame in values["frames"])
                check(math.isclose(values["startup_inclusive_stage_sum"][name], expected, rel_tol=1e-12, abs_tol=1e-12),
                      row_label + ": " + side + " constructor charged in " + name)
            audit.metric(values["startup_inclusive_stage_sum"], row_label + ": " + side + " startup sum", warm=cycle > 0)
            for frame in values["frames"]:
                frame_label = row_label + f" {side} h{frame['horizon']}"
                provenance = frozen[(label, frame["horizon"])]
                check(frame["actual_merged_matches_ordinary_diagnostic"] is True,
                      frame_label + ": actual returned mesh checked")
                for field in ("architecture_rng_sha256", "architecture_rng_serialized_hex"):
                    check(frame["frozen_" + field] == provenance[field], frame_label + ": frozen " + field)
                check(hashlib.sha256(bytes.fromhex(frame["geometry_rng_serialized_hex"])).hexdigest()
                      == frame["geometry_rng_sha256"], frame_label + ": full geometry RNG byte/hash binding")
                check(hashlib.sha256(bytes.fromhex(frame["frozen_architecture_rng_serialized_hex"])).hexdigest()
                      == frame["frozen_architecture_rng_sha256"], frame_label + ": frozen architecture RNG byte/hash binding")
                for field in DIGESTS:
                    check(isinstance(frame[field], str) and HEX64.fullmatch(frame[field]) is not None,
                          frame_label + ": valid " + field)
                exact = [frame[field] for field in DIGESTS] + [frame["geometry_rng_serialized_hex"]]
                key = frame["horizon"]
                if key not in canonical:
                    canonical[key] = exact
                check(exact == canonical[key], frame_label + ": full/persistent and all repetitions exact")
                for phase in PHASES:
                    audit.metric(frame[phase], frame_label + ": " + phase, warm=cycle > 0)
        check([frame["owner_count"] for frame in row["paths"]["full"]["frames"]]
              == [frame["owner_count"] for frame in row["paths"]["persistent"]["frames"]],
              row_label + ": geometry owner counts equal")
    recomputed = []
    warm = [row for row in rows if row["cycle"] > 0]
    for row in warm:
        full, candidate = row["paths"]["full"], row["paths"]["persistent"]
        f_target, c_target = full["frames"][-1]["frame_total"], candidate["frames"][-1]["frame_total"]
        f_start, c_start = full["startup_inclusive_stage_sum"], candidate["startup_inclusive_stage_sum"]
        values = {"cycle": row["cycle"]}
        for prefix, f, c in (("target", f_target, c_target), ("startup_inclusive", f_start, c_start)):
            for field, metric in (("time", "seconds"), ("bytes", "allocated_bytes")):
                values[f"{prefix}_{field}_lower"] = c[metric] < f[metric]
                values[f"{prefix}_{field}_ratio"] = c[metric] / f[metric]
        recomputed.append(values)
    performance = report["performance_gate"]
    bool_fields = ("target_time_lower", "target_bytes_lower", "startup_inclusive_time_lower", "startup_inclusive_bytes_lower")
    passed = len(recomputed) == 2 and all(all(row[field] for field in bool_fields) for row in recomputed)
    check(performance["kind"] == "cheap_rejection_gate_not_statistical_validation"
          and performance["passed"] is passed, label + ": recomputed strict performance gate")
    check(len(performance["comparisons"]) == len(recomputed), label + ": both warm gate observations")
    for expected, actual in zip(recomputed, performance["comparisons"]):
        for key, value in expected.items():
            check(actual.get(key) == value if isinstance(value, (bool, int)) else
                  math.isclose(actual.get(key, math.nan), value, rel_tol=1e-12),
                  label + ": recomputed gate " + key)
    summaries = {}
    for index, horizon in enumerate((2.0, 2.25)):
        summaries[str(horizon)] = {phase: summarize(
            [row["paths"]["full"]["frames"][index][phase] for row in warm],
            [row["paths"]["persistent"]["frames"][index][phase] for row in warm]) for phase in PHASES}
    summaries["constructor"] = summarize([row["paths"]["full"]["constructor"] for row in warm],
                                          [row["paths"]["persistent"]["constructor"] for row in warm])
    summaries["startup_inclusive_stage_sum"] = summarize(
        [row["paths"]["full"]["startup_inclusive_stage_sum"] for row in warm],
        [row["paths"]["persistent"]["startup_inclusive_stage_sum"] for row in warm])
    return dict(report_path=str(path.resolve()), report_sha256=sha(path),
                audit_passed=len(audit.failures) == failures_before, exact_pairs=len(rows) * 2,
                warm_phase_records=len(warm) * 2 * 2 * len(PHASES), warm_constructor_records=len(warm) * 2,
                performance_gate_passed=passed, recomputed_comparisons=recomputed, summary=summaries,
                retained_buffer=[{key: row[key] for key in ("cycle", "buffer_size_bytes_before_clear",
                    "buffer_size_bytes_after_clear", "source_node_weakref_count")} for row in rows])


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parent)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--summary", type=Path)
    parser.add_argument("--budget-seconds", type=float, default=240)
    args = parser.parse_args()
    args.output = args.output or args.root / "audit.json"
    args.summary = args.summary or args.root / "summary.md"
    audit = Audit()
    receipts, attempts = [], []
    launches = sorted(args.root.glob("*/launch-args.json"))
    audit.check(bool(launches), "at least one controlled Julia child")
    for launch in launches:
        close = launch.parent / "close-result.json"
        audit.check(close.is_file(), "closed child: " + str(launch.parent))
        if close.is_file():
            item = receipt(close)
            audit.check(not item["running"] and math.isfinite(item["elapsed_seconds"])
                        and item["elapsed_seconds"] >= 0, "finite final elapsed: " + str(launch.parent))
            receipts.append(item)
        before_path, after_path = launch.parent / "source-before.json", launch.parent / "source-after.json"
        audit.check(before_path.is_file() and after_path.is_file(), "external guards present: " + str(launch.parent))
        if before_path.is_file() and after_path.is_file():
            before, after = json.loads(before_path.read_text()), json.loads(after_path.read_text())
            audit.check(before["guard_sha256"] == after, "external source hashes unchanged: " + str(launch.parent))
            audit.check(sha(before["driver"]) == before["driver_sha256"], "driver unchanged: " + str(launch.parent))
    total = sum(item["elapsed_seconds"] for item in receipts)
    audit.check(total <= args.budget_seconds <= 240, "all attempted child runtime within announced budget")
    candidates = {}
    for path in sorted(args.root.glob("*/gate.toml")):
        report = load(path)
        attempts.append(dict(path=str(path.resolve()), sha256=sha(path), status=report.get("status"),
                             profile=report.get("profile"), error=report.get("error")))
        if report.get("status") == "passed_exact_short_gate":
            candidates.setdefault(report["profile"], []).append((path, report))
    audit.check("rauh" in candidates, "accepted Rauh report available")
    selected = {}
    for profile in ("rauh", "merisier"):
        if profile not in candidates:
            continue
        if profile == "merisier":
            audit.check("rauh" in selected and selected["rauh"]["audit_passed"]
                        and selected["rauh"]["performance_gate_passed"],
                        "Merisier only after accepted Rauh gain")
        path, report = max(candidates[profile], key=lambda pair: pair[0].stat().st_mtime_ns)
        selected[profile] = audit_report(audit, report, path, receipts)
    meri_attempted = (any(item["profile"] == "merisier" for item in attempts)
                      or any("merisier" in launch.parent.name.lower() for launch in launches))
    audit.check(not meri_attempted or (selected.get("rauh", {}).get("audit_passed")
                and selected.get("rauh", {}).get("performance_gate_passed")),
                "every Merisier attempt follows an accepted Rauh gain")
    result = dict(status="passed" if not audit.failures else "failed", checks=audit.checks,
                  failures=audit.failures, cumulative_child_seconds=total, budget_seconds=args.budget_seconds,
                  child_receipts=receipts, attempted_reports=attempts,
                  failed_child_attempts=sum(not item["normal_exit"] for item in receipts), profiles=selected)
    result["merisier_eligibility"] = ("run" if "merisier" in selected else
        "eligible_not_run" if selected.get("rauh", {}).get("audit_passed")
        and selected.get("rauh", {}).get("performance_gate_passed") else "not_eligible_no_Rauh_gain")
    args.output.write_text(json.dumps(result, indent=2) + "\n")
    lines = ["# Persistent geometry view: short paired gate", "",
             f"Audit **{result['status']}**: {audit.checks} checks; all attempted children "
             f"{total:.3f}/{args.budget_seconds:g} s; {result['failed_child_attempts']} failed child attempts.", "",
             "One priming and two warm transitions per accepted profile, 2.0 → 2.25. "
             "Each frame matches complete recorded attributes/geometry/meshes and full serialized geometry RNG; "
             "architecture RNG is frozen provenance. No biological simulation runs in this gate.", "",
             "Full and persistent paths use ordinary merged materialization. Constructor cost is charged in the "
             "startup-inclusive sum of the two measured frame totals. Input copies and exact diagnostics are excluded. "
             "Positive paired changes increase cost. Percentages are medians of individual paired changes, "
             "which can differ from percentages calculated from pooled medians. This is a cheap rejection gate, "
             "not statistical performance validation."]
    def table_row(profile, label, value):
        t, b = value["seconds"], value["allocated_bytes"]
        change = "—" if t["paired_change_percent_median"] is None else f"{t['paired_change_percent_median']:+.3f}%"
        byte_change = "—" if b["paired_change_percent_median"] is None else f"{b['paired_change_percent_median']:+.3f}%"
        counts = f"{t['persistent_less_count']} / {t['persistent_equal_count']} / {t['persistent_more_count']}"
        if label == "constructor":
            change, byte_change, counts = "—", "—", "—"
        lines.append(f"| {profile} / {label} | {1000*t['full_median']:.3f} | "
                     f"{1000*t['persistent_median']:.3f} | {change} | {byte_change} | {counts} |")
    for profile, values in selected.items():
        lines += ["", "## " + profile.capitalize(), "",
                  "| Profile / stage | Full median ms | Persistent median ms | Paired time change | Paired byte change | Faster / equal / slower |",
                  "| --- | ---: | ---: | ---: | ---: | ---: |"]
        for horizon in ("2.0", "2.25"):
            for phase in PHASES:
                table_row(profile, horizon + " " + phase, values["summary"][horizon][phase])
        table_row(profile, "constructor", values["summary"]["constructor"])
        table_row(profile, "startup-inclusive two-frame sum", values["summary"]["startup_inclusive_stage_sum"])
        lines += ["", f"**{profile}: strict performance gate {'passed' if values['performance_gate_passed'] else 'rejected'}.** "
                  f"{values['exact_pairs']} exact frame pairs; {values['warm_phase_records']} warm phase records and "
                  f"{values['warm_constructor_records']} warm constructor records have zero compile/recompile counters."]
        for row in values["recomputed_comparisons"]:
            lines.append(f"- Warm cycle {row['cycle']}: target time/bytes ratios "
                         f"{row['target_time_ratio']:.4f}/{row['target_bytes_ratio']:.4f}; "
                         f"startup-inclusive time/bytes ratios "
                         f"{row['startup_inclusive_time_ratio']:.4f}/{row['startup_inclusive_bytes_ratio']:.4f}.")
    lines += ["", "Constructor relative changes/counts are omitted because the full-path constructor is a no-op; "
              "the measured absolute persistent constructor cost remains charged in the startup-inclusive sum.",
              "", "Merisier status: `" + result["merisier_eligibility"] + "`.", "",
              "All child attempts and incomplete/failed reports remain listed in audit.json; accepted report paths "
              "bind normal-exit process receipts. Source nodes collect with the populated private view retained. "
              "Reachable buffer sizes and before/after source hashes remain in the raw reports. "
              "Rendering/FPS, longer-term memory behavior and general geometry support are outside this gate."]
    if audit.failures:
        lines += ["", "Audit failures:"] + ["- " + item for item in audit.failures]
    args.summary.write_text("\n".join(lines) + "\n")
    print(json.dumps({key: result[key] for key in ("status", "checks", "failures",
          "cumulative_child_seconds", "failed_child_attempts", "merisier_eligibility")}, indent=2))
    return 0 if not audit.failures else 1


if __name__ == "__main__":
    raise SystemExit(main())
