#!/usr/bin/env python3
"""Extract source-only Merisier zero-draw and final physical observations.

The compact insertion supplement reconstructs the complete native capture from
the immutable 229-U reference. No Julia observation or model output is read.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import types
from pathlib import Path

import capture_merisier_stage2_state_replay as producer

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
PREVIOUS = ROOT / "test/fixtures/categorical_profile_replay/merisier_stage2"
ORACLE = "native_cpp_merisier_stage2_state_profile_source"
BASE_RAW_SHA256 = "58da61d37403eaeb1ef66c8b11778bd3945088488abdda6e32c8cb6ed29760c3"
INPUT_SHA256 = "cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a"
TAPE_SHA256 = "b57469fbbb3b44e81f7a157920801ae7db6d1884a85e93381dc52d66245d7e19"
VALUES_SHA256 = "ce6d7d08c20fa0aa14359133af395003bd8727ed40b561008485c4e4379e7d60"
SERIALIZER_SHA256 = "058c7b3b4a685696466a284d52349e4e28aa6d0728697b62f43bf7fa1420660b"
STRUCTURE_VALIDATOR_SHA256 = "e2d82c391afb5ff7908f9e1b874959537c523d010033e46b3ea2e857160345a1"
GROUPS = {"final_mtg_growth_unit": "growth_units", "final_mtg_cycle": "cycles",
          "final_mtg_zone": "zones", "final_mtg_test": "tests",
          "final_mtg_internode": "internodes"}
PHYSICAL_KINDS = set(GROUPS) | {"final_mtg_complete"}
DRAW_KINDS = {"residence_draw", "axillary_draw", "categorical_draw"}


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def load_pinned(name, expected):
    path = HERE / name
    raw = path.read_bytes()
    if sha(raw) != expected:
        raise ValueError("immutable extraction dependency changed: " + name)
    module = types.ModuleType("_amapsim_merisier_state_" + path.stem)
    module.__file__ = str(path)
    exec(compile(raw, str(path), "exec"), module.__dict__)
    return module


serializer = load_pinned("extract_mechanisms.py", SERIALIZER_SHA256)
structure = load_pinned("extract_rauh_final_mtg_replay.py", STRUCTURE_VALIDATOR_SHA256)


def finite(value):
    if isinstance(value, dict):
        return all(finite(item) for item in value.values())
    if isinstance(value, list):
        return all(finite(item) for item in value)
    return not isinstance(value, float) or math.isfinite(value)


def rows(raw):
    result = [serializer.load_json(line) for line in raw.splitlines() if line.strip()]
    if any(not isinstance(row, dict) or not finite(row) for row in result):
        raise ValueError("invalid native JSONL record")
    return result


def base_raw():
    raw = (PREVIOUS / "raw.jsonl").read_bytes()
    if sha(raw) != BASE_RAW_SHA256:
        raise ValueError("immutable native Merisier reference changed")
    return raw


def allowed_added(row):
    kind = row.get("record_kind")
    return kind in PHYSICAL_KINDS or kind == "preformation_binomial_deterministic" or (
        row.get("role_code") == 7 and row.get("lateral_production_index") == 2 and
        kind in ("categorical_deterministic", "categorical_semantic"))


def split_raw(raw):
    retained, insertions, base_line = [], [], 1
    for line in raw.splitlines(keepends=True):
        row = rows(line)[0]
        if producer.is_added(row):
            if not allowed_added(row):
                raise ValueError("unreviewed added native record")
            insertions.append(dict(before_base_line_one_based=base_line,
                                   raw_line=line.decode("ascii")))
        else:
            retained.append(line)
            base_line += 1
    if b"".join(retained) != base_raw():
        raise ValueError("native stream changed outside the new observations")
    return b"".join((json.dumps(row, sort_keys=True, separators=(",", ":")) + "\n").encode("ascii")
                    for row in insertions)


def reconstruct(supplement):
    original = base_raw().splitlines(keepends=True)
    result, cursor = [], 1
    for insertion in rows(supplement):
        index = insertion.get("before_base_line_one_based")
        if set(insertion) != {"before_base_line_one_based", "raw_line"} or type(index) is not int or not cursor <= index <= len(original) + 1:
            raise ValueError("invalid native insertion position")
        line = insertion["raw_line"].encode("ascii")
        parsed = rows(line)
        if len(parsed) != 1 or not line.endswith(b"\n") or not producer.is_added(parsed[0]) or not allowed_added(parsed[0]):
            raise ValueError("invalid added native insertion")
        result.extend(original[cursor - 1:index - 1])
        result.append(line)
        cursor = index
    result.extend(original[cursor - 1:])
    return b"".join(result)


def zero_draws(native):
    observations, uniforms = [], 0
    for index, row in enumerate(native, 1):
        kind = row["record_kind"]
        if kind in DRAW_KINDS:
            uniforms += 1
            if row.get("draw_index") != uniforms:
                raise ValueError("native uniform order differs")
        if kind not in ("preformation_binomial_deterministic", "categorical_deterministic"):
            continue
        if row.get("uniform_count") != 0 or row.get("call_index") != 0:
            raise ValueError("zero-draw observation consumed a uniform")
        item = dict(row)
        if kind == "categorical_deterministic":
            if index >= len(native) or native[index]["record_kind"] != "categorical_semantic":
                raise ValueError("missing adjacent native categorical semantics")
            for key in ("semantic_source_state", "semantic_result_one_based", "categorical_previous_family"):
                value = native[index][key]
                if key in item and item[key] != value:
                    raise ValueError("conflicting native semantic observation")
                item[key] = value
        item.update(zero_draw_index=len(observations) + 1, source_record_index=index,
                    uniforms_before=uniforms, law_kind="binomial_deterministic" if
                    kind.startswith("preformation") else "categorical_deterministic")
        observations.append(item)
    return observations, uniforms


def payload(row):
    return {key: value for key, value in row.items() if key not in ("schema_version", "record_kind")}


def extract(raw_path, capture_path):
    raw = Path(raw_path).read_bytes()
    capture_raw = Path(capture_path).read_bytes()
    cap = serializer.load_json(capture_raw)
    wanted = dict(oracle=ORACLE, operation="replay", profile="merisier", requested_stage=2,
                  seed=1, profile_completed=True, prefix_validated=True, process_exitcode=1,
                  termsignal=0, harness_exitcode=0, uniform_count=229, topology_simplification=0,
                  geometry_simplification=0, geometry=False,
                  source_tree_sha256="30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273")
    if producer.ORACLE != ORACLE or any(cap.get(key) != value for key, value in wanted.items()):
        raise ValueError("completed native Merisier capture contract differs")
    if cap["raw_sha256"] != sha(raw) or cap["producer_sha256"] != sha(Path(producer.__file__).read_bytes()) or cap["axillary_extension"] != producer.provenance() or cap["image_sha256"] != producer.core.legacy.IMAGE:
        raise ValueError("native capture/tool provenance differs")
    for name, expected in (("input.fpa", INPUT_SHA256), ("uniforms.txt", TAPE_SHA256), ("values.txt", VALUES_SHA256)):
        if sha((PREVIOUS / name).read_bytes()) != expected:
            raise ValueError("immutable shared native input changed: " + name)
    if cap["parameter_sha256"] != INPUT_SHA256 or cap["uniform_tape_sha256"] != TAPE_SHA256:
        raise ValueError("capture shared input or tape differs")
    native = rows(raw)
    values = producer.capacity.chunked(PREVIOUS / "values.txt", producer.capacity._original_record)
    producer.validate_rows(native, values, producer.tape_rows(PREVIOUS / "uniforms.txt"))
    supplement = split_raw(raw)
    if reconstruct(supplement) != raw:
        raise ValueError("native supplement reconstruction differs")
    zeros, uniform_count = zero_draws(native)
    old_zeros, old_uniform_count = zero_draws(rows(base_raw()))
    preserved = [row for row in zeros if not producer.is_added(row)]
    comparable = lambda row: {key: value for key, value in row.items()
                              if key not in ("zero_draw_index", "source_record_index")}
    if uniform_count != 229 or old_uniform_count != 229 or list(map(comparable, preserved)) != list(map(comparable, old_zeros)):
        raise ValueError("historical uniforms or zero-draw payload/order changed")
    physical_rows = [row for row in native if row["record_kind"] in PHYSICAL_KINDS]
    if not physical_rows or physical_rows[-1]["record_kind"] != "final_mtg_complete" or sum(row["record_kind"] == "final_mtg_complete" for row in physical_rows) != 1:
        raise ValueError("incomplete native final physical hierarchy")
    summary = payload(physical_rows[-1])
    if summary.pop("horizon") != 2:
        raise ValueError("native physical horizon differs")
    provenance = dict(expected_data_origin=ORACLE, raw_sha256=sha(raw), capture_manifest_sha256=sha(capture_raw),
                      producer_sha256=sha(Path(producer.__file__).read_bytes()),
                      extractor_sha256=sha(Path(__file__).read_bytes()), serializer_sha256=SERIALIZER_SHA256,
                      structure_validator_sha256=STRUCTURE_VALIDATOR_SHA256, base_raw_sha256=BASE_RAW_SHA256,
                      input_sha256=INPUT_SHA256, uniform_tape_sha256=TAPE_SHA256,
                      supplement_sha256=sha(supplement), previous_raw_without_added_exact=True,
                      previous_zero_payloads_exact=True, previous_zero_count=len(old_zeros),
                      uniform_capacity=256, event_capacity=512, uniform_count=229)
    event_count = sum(row["record_kind"] == "bud_event_begin" for row in native)
    categories = [row for row in zeros if row["law_kind"] == "categorical_deterministic"]
    zero_document = dict(schema_version=1, requested_stage=2, seed=1, uniform_count=229,
                         event_count=event_count, zero_draws=zeros, provenance=dict(provenance),
                         summary=dict(zero_count=len(zeros), binomial_zero_count=len(zeros) - len(categories),
                                      categorical_zero_count=len(categories),
                                      categorical_by_lateral_production={str(lp): sum(row["lateral_production_index"] == lp for row in categories)
                                                                       for lp in sorted({row["lateral_production_index"] for row in categories})}))
    physical = dict(schema_version=1, requested_stage=2, seed=1,
                    axes=[payload(row) for row in native if row["record_kind"] == "axis_snapshot"],
                    summary=summary, provenance=dict(provenance))
    for kind, section in GROUPS.items():
        physical[section] = [payload(row) for row in physical_rows if row["record_kind"] == kind]
    structure.validate_structure(physical)
    return zero_document, physical, supplement


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("raw", "capture", "zeros", "expected", "supplement"):
        parser.add_argument("--" + name, type=Path, required=True)
    args = parser.parse_args()
    try:
        outputs = (args.zeros, args.expected, args.supplement)
        if len(set(path.resolve() for path in outputs)) != 3 or any(path.exists() for path in outputs):
            raise ValueError("refuse duplicate output or overwrite")
        zeros, physical, supplement = extract(args.raw, args.capture)
        args.zeros.write_bytes(serializer.toml_bytes(zeros))
        args.expected.write_bytes(serializer.toml_bytes(physical))
        args.supplement.write_bytes(supplement)
    except (ValueError, OSError, KeyError) as error:
        parser.exit(1, str(error) + "\n")


if __name__ == "__main__":
    main()
