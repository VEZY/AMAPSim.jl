"""Print concise accepted audit/report data for the evidence README. No Julia."""
from pathlib import Path
import argparse
import json
import re
import tomllib


def load(path):
    with Path(path).open("rb") as stream:
        return tomllib.load(stream)


def count_tests(text):
    # Julia 1.13 TestCounts: four own counts, then four nested counts.
    match = re.fullmatch(r'Test\.TestCounts\((?:true|false), ((?:\d+, ){7}\d+), ".*"\)', text)
    if not match:
        return {"raw": text}
    values = [int(item) for item in match.group(1).split(", ")]
    return dict(zip(("passed", "failed", "errors", "broken"),
                    (values[i] + values[i + 4] for i in range(4))))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parent)
    parser.add_argument("--audit", type=Path)
    args = parser.parse_args()
    audit_path = args.audit or args.root / "audit-final.json"
    audit = json.loads(audit_path.read_text())
    if audit["status"] != "passed":
        raise ValueError("README data require a complete accepted audit")
    report = load(audit["report_path"])
    if report["status"] != "passed_exact_partial_frame_prototype":
        raise ValueError("README data require a complete accepted comparison")
    result = {key: audit[key] for key in (
        "status", "checks", "exact_pairs", "warm_pairs", "warm_phase_records",
        "cache_cycles", "cumulative_child_seconds", "budget_seconds")}
    result["historical_reference"] = audit["historical_reference"]
    result["profiles"] = {}
    for profile in ("rauh", "merisier"):
        data = {}
        for phase in ("geometry", "materialization", "geometry_and_materialization"):
            values = audit["summary"][profile][phase]
            data[phase] = {
                "full_median_ms": values["seconds"]["full_median"] * 1000,
                "partial_median_ms": values["seconds"]["incremental_median"] * 1000,
                "paired_time_change_percent": values["seconds"]["paired_change_percent_median"],
                "paired_allocated_bytes_change_percent": values["allocated_bytes"]["paired_change_percent_median"],
                "partial_faster_count": values["seconds"]["candidate_less_count"],
                "partial_less_bytes_count": values["allocated_bytes"]["candidate_less_count"],
                "paired_count": values["seconds"]["count"],
            }
        data["horizon_2_25"] = [
            {"cycle": row["cycle"], "cache": row["incremental"]["cache"]["last"],
             "full_geometry_ms": row["full"]["geometry"]["seconds"] * 1000,
             "partial_geometry_ms": row["incremental"]["geometry"]["seconds"] * 1000}
            for row in report["pairs"]
            if row["profile"] == profile and row["horizon"] == 2.25 and row["cycle"] > 0]
        data["cache_cycles"] = [
            {key: row[key] for key in ("cycle", "before_clear", "after_clear",
                "cache_size_bytes_before_clear", "cache_size_bytes_after_clear")}
            for row in report["memory_cycles"] if row["profile"] == profile]
        result["profiles"][profile] = data
    result["tests_by_run_not_additive"] = {}
    for path in sorted(args.root.glob("*/tests.toml")):
        tests = load(path)
        result["tests_by_run_not_additive"][path.parent.name] = {
            "status": tests["status"],
            "groups": {name: count_tests(value["test_counts"])
                       for name, value in tests.items()
                       if isinstance(value, dict) and "test_counts" in value},
            "standalone_counts": {name: count_tests(value)
                                  for name, value in tests.items()
                                  if isinstance(value, str) and value.startswith("Test.TestCounts(")},
        }
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
