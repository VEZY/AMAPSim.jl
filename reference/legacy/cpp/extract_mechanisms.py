#!/usr/bin/env python3
"""Extract independent numeric expectations from complete C++ JSONL captures.

Only the raw capture and its producer manifest are inputs. No Julia observation,
fixture expectation, model implementation, or parameter value is read. Source
zero-based counters become explicitly one-based comparison indices; source
end-unit bits are observed boundary flags, not inferred final export topology.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import tempfile
from typing import Any

VERSION = 2
MECHANISMS = {1: "immediate", 2: "delayed_type_1", 3: "delayed_type_2", 4: "traumatic", 6: "cycle_delayed"}
KINDS = {"bud_event_begin", "bud_event_end", "branch_created", "pruning_begin", "pruning_progressive", "pruning_total", "configuration", "axis_snapshot", "geometry", "oracle_complete"}
EVENT_SEMANTICS = {"growth_unit_index", "cycle_index", "growth_unit_test_index", "completed_growth_unit_test_count", "axis_test_count", "realized", "bud_died", "survived", "axis_ended", "growth_unit_ended", "cycle_ended", "immediate_branch_count", "delayed_branch_count", "cycle_delayed_branch_count", "traumatic_branch_count", "next_dormancy_time", "pruning_event", "pruning_action"}


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def unique_object(pairs: list[tuple[str, Any]]) -> dict[str, Any]:
    result: dict[str, Any] = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate JSON key: {key}")
        result[key] = value
    return result


def load_json(data: bytes) -> Any:
    def invalid_constant(value: str) -> Any:
        raise ValueError(f"nonfinite JSON number: {value}")
    return json.loads(data, object_pairs_hook=unique_object, parse_constant=invalid_constant)


def integer(row: dict[str, Any], field: str, minimum: int = 0) -> int:
    value = row.get(field)
    if type(value) is not int or value < minimum:
        raise ValueError(f"invalid integer {field}")
    return value


def number(row: dict[str, Any], field: str) -> float:
    value = row.get(field)
    if type(value) not in (int, float) or not math.isfinite(value):
        raise ValueError(f"invalid finite number {field}")
    # JSON emits exact-valued C++ doubles as e.g. `1`. Their semantic type
    # remains real-valued time/geometry; discrete indices use integer().
    return float(value)


def finish(row: dict[str, Any], available_scope: set[str]) -> dict[str, Any]:
    row["unavailable_fields"] = sorted(available_scope - set(row))
    row["not_applicable_fields"] = []
    return row


def manifest_projection(axes: list[dict[str, Any]], geometry: list[dict[str, Any]], complete: dict[str, Any], requested: bool) -> dict[str, Any]:
    axis_map = {integer(axis, "axis_id", 1): axis for axis in axes}
    if len(axis_map) != len(axes) or integer(complete, "axis_count") != len(axes):
        raise ValueError("axis snapshot count or identity mismatch")
    if integer(complete, "geometry_count") != len(geometry):
        raise ValueError("geometry completion count mismatch")
    plant: dict[str, Any] = {"plant_index": 1, "development_time": number(complete, "horizon"), "summary": {
        "axis_count": len(axes),
        "developed_internode_count": sum(integer(axis, "realized_count") for axis in axes),
        "developed_growth_unit_count": sum(integer(axis, "growth_unit_count") for axis in axes),
    }}
    if not requested:
        if geometry:
            raise ValueError("unrequested geometry was captured")
        return {"plants": [plant]}
    by_axis: dict[int, list[dict[str, Any]]] = {}
    for organ in geometry:
        axis_id = integer(organ, "axis_id", 1)
        if axis_id not in axis_map:
            raise ValueError("geometry owner is absent from final axis snapshots")
        by_axis.setdefault(axis_id, []).append({
            "axis_internode_index": integer(organ, "axis_internode_index_zero_based") + 1,
            "XX": number(organ, "tip_x"), "YY": number(organ, "tip_y"),
            "ZZ": number(organ, "tip_z"), "Dia": number(organ, "diameter_top"),
        })
    for rows in by_axis.values():
        rows.sort(key=lambda row: row["axis_internode_index"])
        if len({row["axis_internode_index"] for row in rows}) != len(rows):
            raise ValueError("geometry repeats an axis-local organ index")
    roots = [axis_id for axis_id, axis in axis_map.items() if integer(axis, "parent_axis_id") == 0]
    if axes and (len(roots) != 1 or roots[0] != 1):
        raise ValueError("final topology must have one observed primary axis")
    # The shared lateral geometry view excludes Nature-2 subtrees and pending
    # axes. All native axes still contribute to the explicit native axis count.
    children: dict[int, list[int]] = {}
    for axis_id, axis in axis_map.items():
        parent = integer(axis, "parent_axis_id")
        if parent and parent not in axis_map:
            raise ValueError("final axis has an absent bearer")
        children.setdefault(parent, []).append(axis_id)
    records: list[dict[str, Any]] = []
    visited: set[int] = set()
    def visit(axis_id: int, path: list[int], visible_parent: bool) -> None:
        if axis_id in visited:
            raise ValueError("final axis topology contains a cycle")
        visited.add(axis_id)
        axis = axis_map[axis_id]
        visible = visible_parent and integer(axis, "nature") != 2 and bool(by_axis.get(axis_id))
        if axis_id == 1:
            visible = True
        if visible:
            record = {"axis_path": path, "branching_order": len(path) // 2, "internodes": by_axis.get(axis_id, [])}
            if path:
                record.update(bearer_axis_internode_index=path[-2], bearer_child_index=path[-1])
            records.append(record)
        groups: dict[int, list[int]] = {}
        for child in sorted(children.get(axis_id, [])):
            child_axis = axis_map[child]
            if integer(child_axis, "nature") != 2 and by_axis.get(child):
                rank = integer(child_axis, "bearer_test_index_zero_based") + 1
                groups.setdefault(rank, []).append(child)
            else:
                visit(child, [], False)
        for rank, siblings in sorted(groups.items()):
            for sibling_rank, child in enumerate(siblings, 1):
                visit(child, path + [rank, sibling_rank], visible)
    if roots:
        visit(roots[0], [], True)
    if len(visited) != len(axes):
        raise ValueError("unreachable final axes")
    plant["geometry"] = {
        "complete_internode_rows": len(geometry), "incomplete_internode_rows": 0,
        "primary_axis_internodes": by_axis.get(1, []), "axis_internodes": records,
    }
    return {"plants": [plant]}


def extract(raw_bytes: bytes, capture_bytes: bytes, *, input_kind: str = "unclassified") -> dict[str, Any]:
    capture = load_json(capture_bytes)
    if capture.get("schema_version") != 1 or capture.get("oracle") != "native_cpp_instrumented_source":
        raise ValueError("unsupported capture manifest or oracle")
    if input_kind not in ("authored_synthetic", "unclassified"):
        raise ValueError("unsupported caller input classification")
    raw_sha = digest(raw_bytes)
    matching = [run for run in capture.get("runs", []) if run.get("sha256") == raw_sha]
    if not matching or any(run.get("harness_exit_status") != 0 or run.get("gaspp_exit_status") != 1 or run.get("sanitizer_status") not in ("not_run", "clean") for run in matching):
        raise ValueError("raw bytes are not a successful manifest-pinned C++ capture")
    records = [load_json(line) for line in raw_bytes.splitlines() if line.strip()]
    if not records or any(row.get("schema_version") != 1 or row.get("record_kind") not in KINDS for row in records):
        raise ValueError("unsupported raw observation schema or record kind")
    if any("record_count" in run and integer(run, "record_count") != len(records) for run in matching):
        raise ValueError("raw record count disagrees with capture manifest")
    configurations = [row for row in records if row["record_kind"] == "configuration"]
    completions = [row for row in records if row["record_kind"] == "oracle_complete"]
    if len(configurations) != 1 or len(completions) != 1 or records[-1]["record_kind"] != "oracle_complete":
        raise ValueError("capture is incomplete or not single-plant")
    config, complete = configurations[0], completions[0]
    if integer(config, "topology_simplification") or integer(config, "geometry_simplification"):
        raise ValueError("shared comparison requires explicitly disabled simplification")
    stage, seed = number(capture, "stage"), integer(capture, "seed")
    if number(config, "horizon") != stage or number(complete, "horizon") != stage:
        raise ValueError("capture horizons disagree")
    parameter_sha = capture.get("parameter_sha256")
    if not isinstance(parameter_sha, str) or len(parameter_sha) != 64 or any(c not in "0123456789abcdef" for c in parameter_sha):
        raise ValueError("missing parameter identity")
    event_sources: list[dict[str, Any]] = []
    current: dict[str, Any] | None = None
    event_phase = True
    for row in records:
        kind = row["record_kind"]
        if kind == "configuration":
            event_phase = False
        if kind == "bud_event_begin":
            if not event_phase:
                raise ValueError("bud dispatch follows final configuration")
            if integer(row, "event_index", 1) != len(event_sources) + 1:
                raise ValueError("bud event order is not contiguous")
            current = {"begin": row, "branches": [], "pruning": []}
            event_sources.append(current)
        elif kind in {"bud_event_end", "branch_created", "pruning_begin", "pruning_progressive", "pruning_total"}:
            if current is None or not event_phase:
                raise ValueError("event observation has no preceding dispatch")
            begin = current["begin"]
            if number(row, "time") != number(begin, "time"):
                raise ValueError("event observation time disagrees with dispatch")
            if kind == "bud_event_end":
                if "end" in current or integer(row, "event_index", 1) != begin["event_index"] or row["axis_id"] != begin["axis_id"]:
                    raise ValueError("event end identity mismatch")
                current["end"] = row
            elif kind == "branch_created":
                if row["parent_axis_id"] != begin["axis_id"]:
                    raise ValueError("branch owner disagrees with dispatch")
                current["branches"].append(row)
            else:
                if row["axis_id"] != begin["axis_id"]:
                    raise ValueError("pruning owner disagrees with dispatch")
                current["pruning"].append(row)
    events: list[dict[str, Any]] = []
    branches: list[dict[str, Any]] = []
    for source in event_sources:
        begin, end = source["begin"], source.get("end")
        event = {"record_kind": "bud_event", "event_index": begin["event_index"], "time": number(begin, "time"), "axis_id": integer(begin, "axis_id", 1), "parent_axis_id": integer(begin, "parent_axis_id")}
        if end is not None:
            gu_index = integer(end, "growth_unit_index_zero_based", -1)
            event["bud_died"] = integer(end, "death_after_growth") != 0
            if gu_index >= 0:
                for name in ("growth_unit_index", "cycle_index"):
                    event[name] = integer(end, name + "_zero_based") + 1
                main_created = integer(end, "main_test_created")
                if main_created not in (0, 1):
                    raise ValueError("invalid observed main-test creation flag")
                if main_created:
                    event["growth_unit_test_index"] = integer(end, "main_growth_unit_test_index_zero_based") + 1
                event["completed_growth_unit_test_count"] = integer(end, "completed_growth_unit_test_count")
                event["axis_test_count"] = integer(end, "axis_test_count")
                intrinsic_cycle_ended = integer(end, "intrinsic_cycle_ended")
                if intrinsic_cycle_ended not in (0, 1):
                    raise ValueError("invalid intrinsic cycle completion flag")
                event["cycle_ended"] = bool(intrinsic_cycle_ended)
                bits = integer(end, "end_unit_after_growth")
                event.update(realized=integer(end, "realized_after") > integer(end, "realized_before"), survived=not event["bud_died"], axis_ended=bool(bits & 1), growth_unit_ended=bool(bits & 2))
                for group, codes in (("immediate", {1}), ("delayed", {2, 3}), ("cycle_delayed", {6}), ("traumatic", {4})):
                    event[group + "_branch_count"] = sum(integer(branch, "mechanism_source_code", 1) in codes for branch in source["branches"])
            elif number(end, "next_time") > event["time"]:
                event["next_dormancy_time"] = number(end, "next_time")
        else:
            modes = [row for row in source["pruning"] if row["record_kind"] == "pruning_begin"]
            actions = [row for row in source["pruning"] if row["record_kind"] in ("pruning_progressive", "pruning_total")]
            if len(modes) != 1 or len(actions) != 1:
                raise ValueError("dispatch has neither complete growth nor pruning observations")
            mode = integer(modes[0], "mode", 1)
            if mode not in (1, 2):
                raise ValueError("unknown source pruning mode")
            event["pruning_event"] = "total_pruning" if mode == 1 else "progressive_pruning"
            event["pruning_action"] = "total_axis_pruning" if actions[0]["record_kind"] == "pruning_total" else "remove_terminal_growth_unit"
        finish(event, EVENT_SEMANTICS)
        if end is not None and gu_index >= 0 and not main_created:
            event["unavailable_fields"].remove("growth_unit_test_index")
            event["not_applicable_fields"].append("growth_unit_test_index")
        events.append(event)
        for raw in source["branches"]:
            code = integer(raw, "mechanism_source_code", 1)
            if code not in MECHANISMS:
                raise ValueError("unknown source branch mechanism")
            branch = {"record_kind": "branch_created", "event_index": event["event_index"], "time": number(raw, "time"), "axis_id": integer(raw, "axis_id", 1), "parent_axis_id": integer(raw, "parent_axis_id", 1), "mechanism": MECHANISMS[code], "birth_time": number(raw, "birth_time"), "lateral_production_index": integer(raw, "lateral_production_index_zero_based") + 1, "whorl_slot": integer(raw, "whorl_slot_one_based", 1), "whorl_size": integer(raw, "whorl_size", 1), "bearer_test_index": integer(raw, "bearer_axis_test_index_zero_based") + 1}
            branches.append(finish(branch, set()))
    if not events:
        raise ValueError("mechanism capture contains no bud events")
    axes = [row for row in records if row["record_kind"] == "axis_snapshot"]
    geometry = [row for row in records if row["record_kind"] == "geometry"]
    return {"schema_version": 1, "case": {"parameter_sha256": parameter_sha, "stage": stage, "seed": seed}, "events": events, "branches": branches, "manifest": manifest_projection(axes, geometry, complete, capture.get("geometry") is True), "provenance": {"expected_data_origin": "independent_cpp_observation", "input_kind": input_kind, "input_classification_authority": "caller_review_not_inferred_from_parameter_values", "extractor_version": VERSION, "extractor_sha256": digest(Path(__file__).read_bytes()), "raw_capture_sha256": raw_sha, "capture_manifest_sha256": digest(capture_bytes), "counter_contract": "source_main_test_before_tail_zero_based_plus_one; completed_counts_after_tail; intrinsic_cycle_end_not_dispatch_ENDCYCLE; pending_minus_one_unavailable", "scope": "declared common observations; raw source counters and unprojected geometry retained in captures"}}


def toml_bytes(document: dict[str, Any]) -> bytes:
    def scalar(value: Any) -> str:
        if isinstance(value, str):
            return json.dumps(value, ensure_ascii=False)
        if type(value) is bool:
            return "true" if value else "false"
        if type(value) is int and -(2**63) <= value < 2**63:
            return str(value)
        if type(value) is float and math.isfinite(value):
            return repr(value)
        if isinstance(value, list) and not any(isinstance(item, dict) for item in value):
            return "[" + ", ".join(scalar(item) for item in value) + "]"
        raise ValueError("unsupported TOML value")
    lines: list[str] = []
    def emit(table: dict[str, Any], path: list[str]) -> None:
        for key, value in sorted(table.items()):
            if not isinstance(value, dict) and not (isinstance(value, list) and value and isinstance(value[0], dict)):
                lines.append(f"{json.dumps(key)} = {scalar(value)}")
        for key, value in sorted(table.items()):
            child = path + [key]
            title = ".".join(json.dumps(part) for part in child)
            if isinstance(value, dict):
                lines.extend(("", f"[{title}]"))
                emit(value, child)
            elif isinstance(value, list) and value and isinstance(value[0], dict):
                if not all(isinstance(item, dict) for item in value):
                    raise ValueError("mixed TOML record array")
                for item in value:
                    lines.extend(("", f"[[{title}]]"))
                    emit(item, child)
    emit(document, [])
    return ("\n".join(lines) + "\n").encode("utf-8")


def field_paths(value: dict[str, Any], prefix: str = "") -> list[str]:
    result: list[str] = []
    for key, item in sorted(value.items()):
        path = f"{prefix}.{key}" if prefix else key
        if isinstance(item, dict):
            result.extend(field_paths(item, path))
        elif isinstance(item, list) and item and all(isinstance(row, dict) for row in item):
            for index, row in enumerate(item, 1):
                result.extend(field_paths(row, f"{path}[{index}]"))
        else:
            result.append(path)
    return sorted(result)


def declarations(expected: dict[str, Any]) -> dict[str, list[str]]:
    return {"event_fields": sorted({key for row in expected["events"] for key in row} - {"unavailable_fields", "not_applicable_fields"}), "branch_fields": sorted({key for row in expected["branches"] for key in row} - {"unavailable_fields", "not_applicable_fields"}), "manifest_fields": field_paths(expected["manifest"])}


def publish(path: Path, data: bytes, inputs: list[Path], force: bool) -> None:
    if path.resolve() in {source.resolve() for source in inputs}:
        raise ValueError("output must not overwrite a source input")
    if (path.exists() or path.is_symlink()) and not force:
        raise ValueError("output already exists; use --force")
    path.parent.mkdir(parents=True, exist_ok=True)
    descriptor, temporary = tempfile.mkstemp(dir=path.parent, prefix=".extract-")
    try:
        with os.fdopen(descriptor, "wb") as stream:
            stream.write(data)
        os.replace(temporary, path)
    finally:
        Path(temporary).unlink(missing_ok=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("raw", type=Path)
    parser.add_argument("capture_manifest", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--declarations", type=Path)
    parser.add_argument("--input-kind", choices=("authored_synthetic", "unclassified"), default="unclassified", help="reviewed caller classification; not inferred by the capture producer")
    parser.add_argument("--force", action="store_true")
    args = parser.parse_args()
    raw_bytes, capture_bytes = args.raw.read_bytes(), args.capture_manifest.read_bytes()
    expected = extract(raw_bytes, capture_bytes, input_kind=args.input_kind)
    protected = [args.raw, args.capture_manifest]
    parameter_path = load_json(capture_bytes).get("parameter_path")
    if isinstance(parameter_path, str):
        protected.append(Path(parameter_path))
    if args.declarations is not None and args.declarations.resolve() == args.output.resolve():
        raise ValueError("expected data and declarations need distinct output paths")
    payload = toml_bytes(expected)
    publish(args.output, payload, protected, args.force)
    if args.declarations is not None:
        publish(args.declarations, toml_bytes(declarations(expected)), protected + [args.output], args.force)
    print(json.dumps({"expected_sha256": digest(payload), "events": len(expected["events"]), "branches": len(expected["branches"]), "observables": declarations(expected)}, sort_keys=True))


if __name__ == "__main__":
    main()
