#!/usr/bin/env python3
"""Extract independent native delayed categorical observations, without Julia.

Native transition values and their sequential Float32 CDF remain literal. A
semantic source observation is required after each categorical result. Branches
of an interrupted dispatch are retained separately from completed events.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import types
from pathlib import Path

import capture_categorical_profile_replay as producer
import categorical_replay_validation as validation

HERE = Path(__file__).resolve().parent
PRUNING_SHA256 = "9fe80b957570bd74c55978f9f03b00c8ce4ca7c7778b499630aab7c2d2934668"
MECHANISM_EXTRACTOR_SHA256 = "058c7b3b4a685696466a284d52349e4e28aa6d0728697b62f43bf7fa1420660b"
SOURCE_TREE_SHA256 = "30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273"
ORACLE = "native_cpp_categorical_profile_source"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def _projector():
    """Load the immutable source-only pruning mapping in an isolated module."""
    raw = (HERE / "extract_stage2_pruning_profile_replay.py").read_bytes()
    if digest(raw) != PRUNING_SHA256:
        raise ValueError("immutable pruning projector changed")
    text = raw.decode()
    old = "capture_stage2_lifetime_profile_replay"
    if text.count(old) != 2:
        raise ValueError("pruning projector import anchors differ")
    changed = text.replace(old, "capture_categorical_profile_replay").encode()
    module = types.ModuleType("_amapsim_categorical_pruning_projection")
    module.__file__ = __file__
    exec(compile(changed, str(HERE / "categorical_pruning.derived.py"), "exec"), module.__dict__)
    native, inner = module.derived_extractor()
    if digest(Path(native.mechanisms.__file__).read_bytes()) != MECHANISM_EXTRACTOR_SHA256:
        raise ValueError("immutable mechanism projector changed")
    return native, dict(parent_sha256=PRUNING_SHA256, derived_sha256=digest(changed),
                        import_derivation=dict(old=old, new="capture_categorical_profile_replay", match_count=2),
                        inner_derivation=inner)


def _calls(rows):
    calls = []
    deterministic = []
    draw = None
    awaiting_semantic = None
    for row in rows:
        kind = row["record_kind"]
        if kind in ("residence_draw", "axillary_draw", "categorical_draw"):
            if draw is not None:
                raise ValueError("unclosed extracted draw")
            draw = row
        elif kind in ("residence_end", "axillary_end", "categorical_end"):
            if draw is None:
                raise ValueError("source result has no draw")
            call = {key: value for key, value in row.items() if key not in ("schema_version", "record_kind")}
            call_kind = {"residence_end": "residence", "axillary_end": "axillary_bernoulli", "categorical_end": "delayed_categorical"}[kind]
            phase = ("initial_nondifferentiation" if row["role_code"] == 4 else "vigor_transition_residence") if call_kind == "residence" else "axillary_slot" if call_kind == "axillary_bernoulli" else "delayed_markov"
            call.update(call_kind=call_kind, phase=phase, call_index=draw["call_index"],
                        trial_index=draw["trial_index"], uniform_value=draw["value"])
            if call["call_index"] != len(calls) + 1:
                raise ValueError("noncontiguous extracted call order")
            calls.append(call)
            if kind == "categorical_end":
                awaiting_semantic = call
            draw = None
        elif kind == "categorical_deterministic":
            call = {key: value for key, value in row.items() if key not in ("schema_version", "record_kind")}
            call.update(call_kind="delayed_categorical", phase="delayed_markov")
            deterministic.append(call)
            awaiting_semantic = call
        elif kind == "categorical_semantic":
            if awaiting_semantic is None:
                raise ValueError("categorical semantic observation has no native result")
            for field in ("semantic_source_state", "semantic_result_one_based", "categorical_previous_family"):
                if field in awaiting_semantic and awaiting_semantic[field] != row[field]:
                    raise ValueError("semantic observation would replace a different qualified source field")
                awaiting_semantic[field] = row[field]
            awaiting_semantic = None
    if draw is not None or awaiting_semantic is not None:
        raise ValueError("incomplete extracted law or semantic result")
    return calls, deterministic


def extract(raw_path: Path, capture_path: Path, tape_path: Path, values_path: Path):
    raw_path, capture_path, tape_path, values_path = map(Path, (raw_path, capture_path, tape_path, values_path))
    raw = raw_path.read_bytes()
    cap = json.loads(capture_path.read_bytes())
    for key, wanted in dict(oracle=ORACLE, source_tree_sha256=SOURCE_TREE_SHA256,
                            operation="replay", requested_stage=2, seed=1, termsignal=0,
                            harness_exitcode=0, prefix_validated=True,
                            topology_simplification=0, geometry_simplification=0).items():
        if cap.get(key) != wanted:
            raise ValueError("native capture contract differs: " + key)
    legacy = producer.core.legacy
    if cap.get("image_sha256") != legacy.IMAGE or cap.get("axillary_extension") != producer.provenance() or cap.get("producer_sha256") != digest(Path(producer.__file__).read_bytes()):
        raise ValueError("native producer identity differs")
    if cap.get("raw_sha256") != digest(raw) or cap.get("uniform_tape_sha256") != digest(tape_path.read_bytes()):
        raise ValueError("retained raw or tape changed")
    values = producer.capacity.chunked(values_path, producer.capacity._original_record)
    tape = validation.tape_rows(tape_path)
    rows = [json.loads(line) for line in raw.splitlines() if line.strip()]
    producer.validate_rows(rows, values, tape)
    native, derivation = _projector()
    calls, deterministic = _calls(rows)
    if len(calls) != len(tape) or cap["uniform_count"] != len(calls):
        raise ValueError("native call or uniform count differs")
    terminal = next(row for row in rows if row["record_kind"] == "endpoint_terminal")
    complete = terminal["stop_kind"] == "stage_complete"
    data = dict(schema_version=1, requested_stage=2, seed=1, profile_completed=complete,
                calls=calls, residences=[call for call in calls if call["call_kind"] == "residence"],
                axillary_calls=[call for call in calls if call["call_kind"] == "axillary_bernoulli"],
                categorical_calls=[call for call in calls if call["call_kind"] == "delayed_categorical"],
                categorical_deterministic=deterministic)
    projected_sha = "not_applicable_incomplete_source"
    if complete:
        if cap["process_exitcode"] != 1 or cap["profile_completed"] is not True:
            raise ValueError("native completion status differs")
        selected = [row for row in rows if row["record_kind"] in native.mechanisms.KINDS]
        projected = b"".join((json.dumps(row, sort_keys=True, separators=(",", ":")) + "\n").encode() for row in selected)
        adapter = dict(schema_version=1, oracle="native_cpp_instrumented_source", stage=2, seed=1,
                       geometry=False, parameter_sha256=cap["parameter_sha256"],
                       runs=[dict(sha256=digest(projected), harness_exit_status=0, gaspp_exit_status=1,
                                  sanitizer_status="not_run", record_count=len(selected))])
        common = native.mechanisms.extract(projected, json.dumps(adapter).encode(), input_kind="unclassified")
        data.update(events=common["events"], branches=common["branches"], manifest=common["manifest"],
                    axes=[row for row in rows if row["record_kind"] == "axis_snapshot"])
        projected_sha = digest(projected)
    else:
        expected_status = {"unsupported_random": 88, "uniform_budget": 89, "event_budget": 89}.get(terminal["stop_kind"])
        if cap["process_exitcode"] != expected_status or cap["profile_completed"] is not False:
            raise ValueError("native bounded status differs")
        events, branches, pending = native.partial_events(rows)
        data.update(events=events, branches=branches)
        if pending is not None:
            data["pending_event"] = pending["begin"]
            if pending["branches"]:
                data["pending_branches"] = pending["branches"]
        begins = [row for row in rows if row["record_kind"] in ("negative_binomial_begin", "axillary_begin", "categorical_begin")]
        if len(begins) > len(calls):
            data["pending_call"] = begins[-1]
    growth_count = sum(row["record_kind"] == "bud_event_end" for row in rows)
    pruning_count = sum(row["record_kind"] in ("pruning_total", "pruning_progressive") for row in rows)
    if cap["event_count"] != growth_count or len(data["events"]) != growth_count + pruning_count or [row["event_index"] for row in data["events"]] != list(range(1, len(data["events"]) + 1)):
        raise ValueError("native growth/pruning dispatch counts differ")
    if "pending_event" in data and data["pending_event"]["event_index"] != len(data["events"]) + 1:
        raise ValueError("native pending dispatch ordinal differs")
    data.update(growth_event_count=growth_count, pruning_event_count=pruning_count)
    data["terminal"] = {key: value for key, value in terminal.items() if key not in ("schema_version", "record_kind")}
    data["terminal"].update(requested_stage_completed=complete, event_count=len(data["events"]),
                            closed_dispatch_count=len(data["events"]), capture_growth_event_count=cap["event_count"],
                            process_exitcode=cap["process_exitcode"], harness_exitcode=0,
                            pending_branch_observation_count=len(data.get("pending_branches", [])))
    data["provenance"] = dict(expected_data_origin=ORACLE, input_sha256=cap["parameter_sha256"],
                              raw_sha256=digest(raw), uniform_tape_sha256=digest(tape_path.read_bytes()),
                              capture_manifest_sha256=digest(capture_path.read_bytes()),
                              extractor_sha256=digest(Path(__file__).read_bytes()),
                              validator_sha256=digest(Path(validation.__file__).read_bytes()),
                              pruning_projector_derivation=derivation,
                              mechanism_extractor_sha256=MECHANISM_EXTRACTOR_SHA256,
                              mechanism_projected_stream_sha256=projected_sha,
                              scope="literal native delayed transition vector/CDF and semantic source result; no PMF normalization",
                              event_count_contract="capture counts growth ends; events contain completed growth/pruning dispatches only",
                              pending_scope="pending branches and calls are observations of an incomplete dispatch, not committed events")
    return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("raw", "capture", "tape", "values", "output"):
        parser.add_argument("--" + name, type=Path, required=True)
    args = parser.parse_args()
    try:
        if args.output.exists():
            raise ValueError("refuse overwrite")
        native, _ = _projector()
        args.output.write_bytes(native.mechanisms.toml_bytes(extract(args.raw, args.capture, args.tape, args.values)))
    except (ValueError, OSError, KeyError) as error:
        parser.exit(1, str(error) + "\n")


if __name__ == "__main__":
    main()
