"""Offline validation of the bounded native delayed categorical replay lane.

The three native values are an ordered legacy transition vector, not a PMF.
Their Float32 residual and sequential CDF are retained without normalization.
"""
from __future__ import annotations

import math
import struct
from pathlib import Path

CONTEXT_FIELDS = (
    "event_index", "axis_id", "time", "gu_index_zero_based",
    "cycle_index_zero_based", "test_cursor_zero_based", "role_code",
)
COLUMNS = CONTEXT_FIELDS + (
    "law_code", "n", "p", "d", "trial_index", "value",
    "lateral_production_index", "whorl_slot", "whorl_size",
    "probability_0", "probability_1", "probability_2", "categorical_old_state",
)
INTEGER_COLUMNS = set(COLUMNS) - {
    "time", "n", "p", "value", "probability_0", "probability_1", "probability_2",
}
BINDING = CONTEXT_FIELDS + (
    "law_code", "n", "p", "d", "lateral_production_index", "whorl_slot",
    "whorl_size", "probability_0", "probability_1", "probability_2",
    "categorical_old_state", "mechanism_source_code", "bearer_reference_age",
    "query_reference_age", "current_reference_age", "birth_time",
)
CATEGORICAL_CONTEXT = (
    "categorical_callsite_code", "direction", "branching_position_zero_based",
    "probabilities", "cumulative_probabilities", "categorical_input_old_state",
)


def f32(value):
    try:
        return struct.unpack("f", struct.pack("f", value))[0]
    except (OverflowError, struct.error) as error:
        raise ValueError("value does not fit native Float32") from error


def native_cdf(probabilities):
    if len(probabilities) != 3:
        raise ValueError("three native transition values required")
    first = f32(probabilities[0])
    second = f32(first + f32(probabilities[1]))
    return [first, second, f32(second + f32(probabilities[2]))]


def native_result(probabilities, uniform):
    """Return the native zero-based first crossing; never clamp a missing one."""
    limit = f32(uniform)
    for index, threshold in enumerate(native_cdf(probabilities)):
        if threshold > limit:
            return index
    raise ValueError("native sequential CDF has no result for this uniform")


def deterministic_result(probabilities):
    cdf = native_cdf(probabilities)
    if cdf[0] == 1:
        return 0
    if cdf[0] == 0 and cdf[1] == 1:
        return 1
    if cdf[0] == 0 and cdf[1] == 0 and cdf[2] == 1:
        return 2
    return None


def semantic_state(old_state, result):
    if result not in (0, 1, 2):
        raise ValueError("invalid native categorical result")
    if old_state in (0, 8, 9, 10):
        return (old_state, 2, 3)[result]
    if old_state in (1, 2, 4, 6):
        return (old_state, 0, 3)[result]
    if old_state == 3:
        return (old_state, 0, 2)[result]
    if old_state == 255:
        return (0, 2, 3)[result]
    raise ValueError("unknown native delayed previous state")


def semantic_index(source_state):
    if source_state in (0, 8, 9, 10):
        return 1
    if source_state in (1, 2, 4, 6):
        return 2
    if source_state == 3:
        return 3
    raise ValueError("unknown native delayed semantic state")


def previous_family(source_state):
    if source_state == 255:
        return 255
    return (0, 2, 3)[semantic_index(source_state) - 1]


def _finite(value):
    if isinstance(value, bool):
        return True
    if isinstance(value, (int, float)):
        return math.isfinite(value)
    if isinstance(value, list):
        return all(_finite(item) for item in value)
    return True


def _scope(row, *, raw=False):
    for name in INTEGER_COLUMNS - {"trial_index"}:
        if type(row.get(name)) is not int:
            raise ValueError("noninteger context field " + name)
    if row["event_index"] < 0 or row["axis_id"] < 1 or row["time"] < 0 or any(
        row[name] < -1 for name in ("gu_index_zero_based", "cycle_index_zero_based", "test_cursor_zero_based")
    ):
        raise ValueError("invalid native context")
    role = row["role_code"]
    probabilities = [row.get("probability_" + str(index)) for index in range(3)]
    if role in (4, 5):
        required = dict(law_code=3, n=-1, p=1, d=0, lateral_production_index=0,
                        whorl_slot=0, whorl_size=0, categorical_old_state=-1)
    elif role == 6:
        required = dict(law_code=2, n=1, d=0, lateral_production_index=1, categorical_old_state=-1)
        if not 0 < row["p"] < 1 or f32(row["p"]) != row["p"] or not 1 <= row["whorl_slot"] <= row["whorl_size"]:
            raise ValueError("invalid native axillary probability or slot")
    elif role == 7:
        required = dict(law_code=4, n=3, p=probabilities[0], d=0,
                        lateral_production_index=1, whorl_slot=0, whorl_size=0)
        if row["event_index"] < 1 or any(
            type(value) not in (int, float) or not math.isfinite(value) or f32(value) != value
            for value in probabilities
        ) or not all(0 <= value <= 1 for value in probabilities[:2]) or probabilities[2] != f32(f32(1 - probabilities[0]) - probabilities[1]):
            raise ValueError("invalid native transition vector")
        semantic_state(row["categorical_old_state"], 0)
    else:
        raise ValueError("unreviewed random role")
    if any(row.get(name) != value for name, value in required.items()):
        raise ValueError("unreviewed law or context")
    if role != 7 and probabilities != [0, 0, 0]:
        raise ValueError("noncategorical call carries categorical values")
    if raw:
        if role == 7:
            if type(row.get("categorical_input_old_state")) is not int:
                raise ValueError("invalid native input previous state")
            previous_family(row["categorical_input_old_state"])
            if row.get("categorical_callsite_code") != 1 or row.get("mechanism_source_code") != 0 or row.get("probabilities") != probabilities or row.get("cumulative_probabilities") != native_cdf(probabilities):
                raise ValueError("categorical callsite, vector or native CDF differs")
            if type(row.get("direction")) is not int or row["direction"] not in (0, 1) or type(row.get("branching_position_zero_based")) is not int or row["branching_position_zero_based"] < 0:
                raise ValueError("invalid actual delayed scan position")
        elif role == 6 and row.get("mechanism_source_code") != 2:
            raise ValueError("axillary mechanism differs")
        elif role in (4, 5) and (row.get("mechanism_source_code") != 0 or row.get("bearer_reference_age") != -1):
            raise ValueError("residence carries stale branching context")


def tape_rows(path: Path):
    raw = Path(path).read_bytes()
    if len(raw) > 65535 or b"\0" in raw:
        raise ValueError("bounded ASCII tape required")
    result = []
    for line in raw.decode("ascii").splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        columns = line.split()
        if len(columns) != len(COLUMNS):
            raise ValueError("twenty columns required")
        row = {name: int(value) if name in INTEGER_COLUMNS else float(value)
               for name, value in zip(COLUMNS, columns)}
        if not all(_finite(value) for value in row.values()) or row["trial_index"] != 1 or not 0 <= row["value"] < 1:
            raise ValueError("invalid native tape value")
        _scope(row)
        result.append(row)
    if len(result) > 256:
        raise ValueError("uniform capacity exceeded")
    return result


def validate_rows(rows, values, expected=None):
    """Validate genuine begin/draw/end/semantic bindings; technical repeats add no data."""
    if not 1 <= len(values) <= 256 or any(type(value) not in (int, float) or not math.isfinite(value) or not 0 <= value < 1 for value in values):
        raise ValueError("bounded finite supplied uniforms required")
    if not rows or any(row.get("schema_version") != 1 or not all(_finite(v) for v in row.values()) for row in rows):
        raise ValueError("invalid native raw schema or numeric value")
    configs = [row for row in rows if row["record_kind"] == "stage2_configuration"]
    if len(configs) != 1 or rows[0] is not configs[0] or any(
        configs[0].get(name) != value for name, value in dict(
            requested_stage=2, horizon=2, topology_simplification=0, geometry_simplification=0).items()
    ):
        raise ValueError("actual pre-initialization horizon differs")
    terminals = [row for row in rows if row["record_kind"] == "endpoint_terminal"]
    if len(terminals) != 1 or terminals[0].get("requested_stage") != 2:
        raise ValueError("one native stage-two terminal required")
    terminal = terminals[0]
    kind = terminal.get("stop_kind")
    if kind not in ("stage_complete", "unsupported_random", "event_budget", "uniform_budget") or (kind != "stage_complete" and rows[-1] is not terminal):
        raise ValueError("invalid bounded terminal")
    families = {"negative_binomial_begin": ("residence_draw", "residence_end"),
                "axillary_begin": ("axillary_draw", "axillary_end"),
                "categorical_begin": ("categorical_draw", "categorical_end")}
    active = None
    semantic_pending = None
    actual = []
    for row in rows:
        record = row["record_kind"]
        if record in families:
            if active is not None or semantic_pending is not None:
                raise ValueError("nested or uninterpreted native law")
            _scope(row, raw=True)
            if record == "categorical_begin" and deterministic_result(row["probabilities"]) is not None:
                raise ValueError("deterministic categorical call cannot consume a uniform")
            active = dict(begin=row, family=families[record])
        elif record == "categorical_deterministic":
            if active is not None or semantic_pending is not None:
                raise ValueError("nested deterministic categorical call")
            _scope(row, raw=True)
            result = deterministic_result(row["probabilities"])
            if result is None or row.get("result") != result or row.get("result_zero_based") != result or row.get("uniform_count") != 0 or row.get("call_index") != 0:
                raise ValueError("native deterministic shortcut differs")
            semantic_pending = row
        elif record in ("residence_draw", "axillary_draw", "categorical_draw"):
            if active is None or "draw" in active or record != active["family"][0]:
                raise ValueError("unbound or mixed-family draw")
            _scope(row, raw=True)
            if any(row.get(name) != active["begin"].get(name) for name in BINDING + (CATEGORICAL_CONTEXT if row["role_code"] == 7 else ())):
                raise ValueError("begin/draw context differs")
            index = len(actual)
            if index >= len(values) or row.get("draw_index") != index + 1 or row.get("call_index") != index + 1 or row.get("trial_index") != 1 or row["value"] != values[index]:
                raise ValueError("uniform order or supplied value differs")
            active["draw"] = row
            actual.append({name: row[name] for name in COLUMNS})
        elif record in ("residence_end", "axillary_end", "categorical_end"):
            if active is None or "draw" not in active or record != active["family"][1]:
                raise ValueError("unbound native result")
            _scope(row, raw=True)
            draw = active["draw"]
            if any(row.get(name) != draw.get(name) for name in BINDING + (CATEGORICAL_CONTEXT if row["role_code"] == 7 else ())):
                raise ValueError("result context differs")
            uniform = f32(draw["value"])
            if row.get("uniform_float") != uniform or row.get("uniform_count") != 1:
                raise ValueError("native float uniform or call count differs")
            wanted = (0 if record == "residence_end" else int(uniform < draw["p"]) if record == "axillary_end" else native_result(draw["probabilities"], draw["value"]))
            if row.get("result") != wanted:
                raise ValueError("native transform result differs")
            if record == "categorical_end":
                if row.get("result_zero_based") != wanted or row.get("call_index") != draw["call_index"]:
                    raise ValueError("native categorical index differs")
                semantic_pending = row
            active = None
        elif record == "categorical_semantic":
            if semantic_pending is None:
                raise ValueError("unbound native semantic interpretation")
            _scope(row, raw=True)
            if any(row.get(name) != semantic_pending.get(name) for name in BINDING + CATEGORICAL_CONTEXT + ("call_index",)):
                raise ValueError("semantic interpretation context differs")
            if row.get("uniform_count") != semantic_pending["uniform_count"]:
                raise ValueError("semantic interpretation uniform count differs")
            source = semantic_state(row["categorical_old_state"], semantic_pending["result_zero_based"])
            if row.get("semantic_source_state") != source or row.get("semantic_result_one_based") != semantic_index(source) or row.get("categorical_previous_family") != previous_family(row["categorical_old_state"]):
                raise ValueError("native semantic interpretation differs")
            semantic_pending = None
    if semantic_pending is not None or (active is not None and not ("draw" not in active and kind in ("uniform_budget", "unsupported_random"))):
        raise ValueError("unfinished native law or interpretation")
    if terminal.get("uniform_count") != len(actual) or len([row for row in rows if row["record_kind"] == "bud_event_begin"]) > 512:
        raise ValueError("terminal count or event budget differs")
    if expected is not None and actual != expected:
        raise ValueError("strict native replay differs")
    return actual
