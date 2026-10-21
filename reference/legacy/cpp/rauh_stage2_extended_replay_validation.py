"""512-uniform extension of the immutable Rauh one-trial validation lane.

Only the uniform count limits change. The twenty-column format, law scopes,
Float32 transforms, raw bindings and 512-dispatch limit are inherited intact.
"""
from __future__ import annotations

import hashlib
import types
from pathlib import Path

HERE = Path(__file__).resolve().parent
PARENT_SHA256 = "a7de2a228e8b451681e26c1ceb25976bc4ec504eb9df2a3ff12b8f32624e5eed"
UNIFORM_CAPACITY = 512
EVENT_CAPACITY = 512


def _load_parent():
    raw = (HERE / "rauh_stage2_replay_validation.py").read_bytes()
    if hashlib.sha256(raw).hexdigest() != PARENT_SHA256:
        raise ValueError("immutable Rauh validator changed")
    text = raw.decode()
    anchor = "    changes = ["
    replacement = anchor + "\n" + "\n".join((
        '        ("len(result) > 256", "len(result) > 512"),',
        '        ("not 1 <= len(values) <= 256", "not 1 <= len(values) <= 512"),',
    ))
    if text.count(anchor) != 1:
        raise ValueError("capacity derivation anchor changed")
    text = text.replace(anchor, replacement, 1)
    module = types.ModuleType("_amapsim_rauh_extended_validator_parent")
    module.__file__ = __file__
    exec(compile(text, str(HERE / "rauh_extended_validator.derived.py"), "exec"), module.__dict__)
    return module, dict(parent_sha256=PARENT_SHA256,
                        derived_sha256=hashlib.sha256(text.encode()).hexdigest(),
                        uniform_capacity=UNIFORM_CAPACITY, event_capacity=EVENT_CAPACITY,
                        inherited_derivation=module.DERIVATION)


_parent, DERIVATION = _load_parent()
COLUMNS = _parent.COLUMNS
INTEGER_COLUMNS = _parent.INTEGER_COLUMNS
f32 = _parent.f32
tape_rows = _parent.tape_rows
validate_rows = _parent.validate_rows


def __getattr__(name):
    return getattr(_parent, name)
