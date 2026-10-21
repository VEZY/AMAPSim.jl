#!/usr/bin/env python3
"""Extract source-only Rauh preformation observations in the reviewed one-U lane.

The aggregate result includes the native integer shift. Internal Bernoulli
observations remain separate evidence and never add calls or observations to N.
"""
from __future__ import annotations

import hashlib
import types
from pathlib import Path

HERE = Path(__file__).resolve().parent
PARENT_SHA256 = "1f7b019f73faba401fc603d7a96b0b9533cbf6dbc34d6321adbb186aed14fec9"


def _load_parent():
    raw = (HERE / "extract_categorical_profile_replay.py").read_bytes()
    if hashlib.sha256(raw).hexdigest() != PARENT_SHA256:
        raise ValueError("immutable categorical extractor changed")
    text = raw.decode()
    changes = [
        ("capture_categorical_profile_replay", "capture_rauh_stage2_profile_replay", 3),
        ("categorical_replay_validation", "rauh_stage2_replay_validation", 1),
        ("native_cpp_categorical_profile_source", "native_cpp_rauh_stage2_profile_source", 1),
        ('("residence_draw", "axillary_draw", "categorical_draw")',
         '("residence_draw", "axillary_draw", "categorical_draw", "preformation_binomial_draw")', 1),
        ('("residence_end", "axillary_end", "categorical_end")',
         '("residence_end", "axillary_end", "categorical_end", "preformation_binomial_end")', 1),
        ('"categorical_end": "delayed_categorical"',
         '"categorical_end": "delayed_categorical", "preformation_binomial_end": "preformation_binomial"', 1),
        ('else "delayed_markov"',
         'else "cycle_preformation" if call_kind == "preformation_binomial" else "delayed_markov"', 1),
        ('categorical_deterministic=deterministic)',
         'categorical_deterministic=deterministic, binomial_calls=[call for call in calls if call["call_kind"] == "preformation_binomial"], '
         'binomial_trials=[dict(row) for row in rows if row["record_kind"] == "preformation_binomial_trial_end"], '
         'binomial_deterministic=[dict(row) for row in rows if row["record_kind"] == "preformation_binomial_deterministic"])', 1),
        ('("negative_binomial_begin", "axillary_begin", "categorical_begin")',
         '("negative_binomial_begin", "axillary_begin", "categorical_begin", "preformation_binomial_begin")', 1),
        ('    projected_sha = "not_applicable_incomplete_source"',
         '    data.pop("categorical_calls")  # This mode admits no sampled categorical calls.\n'
         '    projected_sha = "not_applicable_incomplete_source"', 1),
        ('data["pending_call"] = begins[-1]',
         'data["pending_call"] = begins[-1]\n'
         '            if begins[-1]["record_kind"] == "negative_binomial_begin" and begins[-1]["role_code"] in (4, 5):\n'
         '                data["pending_residence"] = dict(begins[-1])', 1),
        ('scope="literal native delayed transition vector/CDF and semantic source result; no PMF normalization"',
         'scope="CycleAMAP.cpp135 positive preformation binodec after cap, rounded_n=1 and active native Float32 probability; aggregate result includes shift; other active laws unsupported"', 1),
    ]
    for old, new, count in changes:
        if text.count(old) != count:
            raise ValueError("extractor derivation anchor changed")
        text = text.replace(old, new)
    module = types.ModuleType("_amapsim_rauh_extractor_parent")
    module.__file__ = __file__
    exec(compile(text, str(HERE / "rauh_extractor.derived.py"), "exec"), module.__dict__)
    return module, dict(parent_sha256=PARENT_SHA256,
                        derived_sha256=hashlib.sha256(text.encode()).hexdigest(),
                        edits=[dict(old=old, new=new, match_count=count) for old, new, count in changes])


_parent, DERIVATION = _load_parent()
_calls = _parent._calls
_projector = _parent._projector


def extract(raw_path, capture_path, tape_path, values_path):
    return _parent.extract(raw_path, capture_path, tape_path, values_path)


def main():
    return _parent.main()


if __name__ == "__main__":
    main()
