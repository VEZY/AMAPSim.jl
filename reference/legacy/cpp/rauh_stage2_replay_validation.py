"""Offline, fail-closed validation of Rauh's CycleAMAP preformation lane.

Only active positive binodec requests rounding to one native trial are added.
The old residence bindings remain in an isolated, SHA-pinned validator.
"""
from __future__ import annotations

import hashlib
import math
import types
from pathlib import Path

HERE = Path(__file__).resolve().parent
PARENT_SHA256 = "1a74e1244dd39039db945446dbca1be3b9e670be3fb280009bb64187e7fcc8f8"
KINDS = ("preformation_binomial_begin", "preformation_binomial_draw",
         "preformation_binomial_trial_end", "preformation_binomial_end")
DETERMINISTIC = "preformation_binomial_deterministic"
PREFORMATION_CONTEXT = ("preformation_callsite_code", "rounded_n",
                       "initialization_cycle_index_zero_based", "preformation_max_test_count",
                       "preformation_two_zone", "growth_unit_test_count_before")


def _load_parent():
    raw = (HERE / "categorical_replay_validation.py").read_bytes()
    if hashlib.sha256(raw).hexdigest() != PARENT_SHA256:
        raise ValueError("immutable categorical validator changed")
    text = raw.decode()
    changes = [
        ('"categorical_begin": ("categorical_draw", "categorical_end")}',
         '"categorical_begin": ("categorical_draw", "categorical_end"),'
         '"preformation_binomial_begin": ("preformation_binomial_draw", "preformation_binomial_end")}'),
        ('("residence_draw", "axillary_draw", "categorical_draw")',
         '("residence_draw", "axillary_draw", "categorical_draw", "preformation_binomial_draw")'),
        ('("residence_end", "axillary_end", "categorical_end")',
         '("residence_end", "axillary_end", "categorical_end", "preformation_binomial_end")'),
        ('wanted = (0 if record == "residence_end" else',
         'wanted = (int(uniform < draw["p"]) + draw["d"] if record == "preformation_binomial_end" else 0 if record == "residence_end" else'),
    ]
    for old, new in changes:
        if text.count(old) != 1:
            raise ValueError("validator derivation anchor changed")
        text = text.replace(old, new, 1)
    module = types.ModuleType("_amapsim_rauh_validator_parent")
    module.__file__ = __file__
    exec(compile(text, str(HERE / "rauh_validator.derived.py"), "exec"), module.__dict__)
    return module, dict(parent_sha256=PARENT_SHA256,
                        derived_sha256=hashlib.sha256(text.encode()).hexdigest(),
                        edits=[dict(old=old, new=new, match_count=1) for old, new in changes])


_parent, DERIVATION = _load_parent()
COLUMNS = _parent.COLUMNS
INTEGER_COLUMNS = _parent.INTEGER_COLUMNS
f32 = _parent.f32
_original_scope = _parent._scope


def _scope(row, *, raw=False):
    role = row.get("role_code")
    if role in (4, 5):
        return _original_scope(row, raw=raw)
    if raw and role == 7 and row.get("record_kind") in ("categorical_deterministic", "categorical_semantic"):
        # These source-only zero-U pairs are retained, not part of the admitted
        # tape/call stream. The pinned parent verifies their native semantics.
        return _original_scope(row, raw=True)
    if role != 8:
        raise ValueError("Rauh lane admits residence and preformation roles only")
    for key in INTEGER_COLUMNS - {"trial_index"}:
        if type(row.get(key)) is not int:
            raise ValueError("noninteger preformation context: " + key)
    if row["event_index"] < 1 or row["axis_id"] < 1 or row["time"] < 0 or any(
        row[key] < -1 for key in ("gu_index_zero_based", "cycle_index_zero_based", "test_cursor_zero_based")
    ):
        raise ValueError("invalid actual preformation context")
    n, p = row.get("n"), row.get("p")
    if any(type(value) not in (int, float) or not math.isfinite(value) or f32(value) != value
           for value in (n, p)) or not 0 <= n <= 2147483647 or not 0 <= p <= 1:
        raise ValueError("invalid native preformation parameters")
    rounded = math.floor(n + .5)
    deterministic = raw and row.get("record_kind") == DETERMINISTIC
    if not deterministic and (rounded != 1 or not 0 < p < 1 or row.get("trial_index") != 1):
        raise ValueError("only one active native preformation trial is reviewed")
    required = dict(law_code=1, lateral_production_index=0, whorl_slot=0,
                    whorl_size=0, probability_0=0, probability_1=0,
                    probability_2=0, categorical_old_state=-1)
    if any(row.get(key) != value for key, value in required.items()):
        raise ValueError("preformation carries unreviewed law or stale metadata")
    if raw and (row.get("preformation_callsite_code") != 1 or row.get("rounded_n") != rounded or
                row.get("mechanism_source_code") != 0 or row.get("bearer_reference_age") != -1):
        raise ValueError("actual CycleAMAP preformation scope differs")
    if raw and (any(type(row.get(key)) is not int or row[key] < 0 for key in PREFORMATION_CONTEXT) or
                row["preformation_two_zone"] not in (0, 1) or
                (not deterministic and not 0 <= row["d"] <= row["preformation_max_test_count"])):
        raise ValueError("invalid actual preformation cycle or budget context")


_parent._scope = _scope
tape_rows = _parent.tape_rows


def validate_rows(rows, values, expected=None):
    """Bind the actual aggregate and internal trial without adding pseudo-calls."""
    active = None
    binding = _parent.BINDING + PREFORMATION_CONTEXT
    for row in rows:
        kind = row.get("record_kind")
        if row.get("role_code") in (6, 7) and kind not in ("categorical_deterministic", "categorical_semantic", "endpoint_terminal"):
            raise ValueError("active axillary or categorical call is outside the Rauh lane")
        if row.get("role_code") == 8 and kind not in (*KINDS, DETERMINISTIC, "endpoint_terminal"):
            raise ValueError("unreviewed preformation observation kind")
        if kind == DETERMINISTIC:
            _scope(row, raw=True)
            rounded, p, d = row["rounded_n"], row["p"], row["d"]
            if active is not None or (rounded != 0 and 0 < p < 1):
                raise ValueError("stochastic request labeled deterministic")
            before = rounded if p == 1 else 0
            if row.get("result_before_shift") != before or row.get("result") != before + d or row.get("uniform_count") != 0 or row.get("call_index") != 0:
                raise ValueError("native deterministic preformation result differs")
        elif kind in KINDS:
            _scope(row, raw=True)
            if kind == KINDS[0]:
                if active is not None:
                    raise ValueError("nested native preformation request")
                active = dict(begin=row, next=1)
            else:
                if active is None or kind != KINDS[active["next"]] or any(
                    row.get(key) != active["begin"].get(key) for key in binding
                ):
                    raise ValueError("unbound or reordered preformation observation")
                if kind == KINDS[1]:
                    active["draw"] = row
                else:
                    draw = active["draw"]
                    trial = int(f32(draw["value"]) < draw["p"])
                    if row.get("call_index") != draw.get("call_index") or row.get("trial_result") != trial or row.get("uniform_float") != f32(draw["value"]):
                        raise ValueError("native preformation trial differs")
                    if kind == KINDS[3]:
                        if row.get("result_before_shift") != trial or row.get("result") != trial + row["d"] or row.get("uniform_count") != 1:
                            raise ValueError("native shifted aggregate differs")
                        active = None
                        continue
                active["next"] += 1
    if active is not None:
        # A bounded native stop can precede its first U, but cannot certify a
        # partially interpreted trial or aggregate as a completed call.
        terminal = rows[-1] if rows else {}
        if active["next"] != 1 or terminal.get("record_kind") != "endpoint_terminal" or terminal.get("stop_kind") not in ("uniform_budget", "unsupported_random"):
            raise ValueError("unfinished native preformation result")
    return _parent.validate_rows(rows, values, expected)
