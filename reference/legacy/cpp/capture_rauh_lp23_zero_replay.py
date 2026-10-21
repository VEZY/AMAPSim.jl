#!/usr/bin/env python3
"""Observe only native LP2/LP3 deterministic delayed transitions, without draws.

The pinned 414-U Rauh trajectory is unchanged. The sole C++ edit admits LP2/3
in the existing shortcut observer; native arithmetic and active-law guards stay.
"""
from __future__ import annotations
import hashlib, types
from pathlib import Path

HERE = Path(__file__).resolve().parent
ORACLE = 'native_cpp_rauh_lp23_zero_profile_source'
PARENT_SHA256 = '6ef7f7e3c0cfa20838627435bf56eaa91588cb0a55f38c0b96f2c365b4a2a4b5'
HEADER_SHA256 = 'ab86dc02ab56978a3c2d7bd58dbb67391e6a1a20bb8973a5800fd4f593111841'
VALIDATOR_SHA256 = '21e7b35826065998a8284fe79a823ecb566e41757cf89c96478c54adce871aff'
CAT_VALIDATOR_SHA256 = '1a74e1244dd39039db945446dbca1be3b9e670be3fb280009bb64187e7fcc8f8'
_LOADED = None


def digest(raw): return hashlib.sha256(raw).hexdigest()
def pinned(name, expected):
    raw = (HERE / name).read_bytes()
    if digest(raw) != expected: raise ValueError('immutable parent changed ' + name)
    return raw


def derive_header():
    raw = pinned('rauh_stage2_extended_replay.hpp', HEADER_SHA256)
    old = b'if(!oracle_categorical_load(probabilities,cdf,count)||s.lp!=1)return;'
    new = b'if(!oracle_categorical_load(probabilities,cdf,count)||(s.lp<1||s.lp>3))return;'
    if raw.count(old) != 1: raise ValueError('zero-draw LP scope anchor differs')
    changed = raw.replace(old, new, 1)
    return changed, dict(parent_header_sha256=HEADER_SHA256, derived_header_sha256=digest(changed),
                         old=old.decode(), new=new.decode(), match_count=1,
                         uniform_capacity=512, event_capacity=512, column_count=20)


def load_parent():
    raw = pinned('capture_rauh_stage2_extended_profile_replay.py', PARENT_SHA256)
    pinned('rauh_stage2_extended_replay_validation.py', VALIDATOR_SHA256)
    old, new = 'rauh_stage2_extended_replay.hpp', 'rauh_lp23_zero_replay.hpp'
    if raw.decode().count(old) != 2: raise ValueError('parent header binding differs')
    text = raw.decode().replace(old, new)
    module = types.ModuleType('_amapsim_rauh_lp23_parent'); module.__file__ = __file__
    exec(compile(text, str(HERE / 'rauh_lp23_parent.derived.py'), 'exec'), module.__dict__)
    return module


parent = load_parent()


def categorical_validator():
    raw = pinned('categorical_replay_validation.py', CAT_VALIDATOR_SHA256)
    module = types.ModuleType('_amapsim_rauh_lp23_categorical_validation'); module.__file__ = __file__
    exec(compile(raw, str(HERE / 'rauh_lp23_validation.derived.py'), 'exec'), module.__dict__)
    return module


cat = categorical_validator()


def is_lp23(row):
    return row.get('role_code') == 7 and row.get('lateral_production_index') in (2, 3)


def validate_lp23(rows):
    """Validate real source shortcut/semantic pairs without manufacturing calls."""
    pending = None; observed = []
    for row in rows:
        if not is_lp23(row):
            if pending is not None: raise ValueError('LP23 shortcut not followed by its semantic row')
            continue
        kind = row.get('record_kind')
        if kind not in ('categorical_deterministic', 'categorical_semantic'):
            raise ValueError('LP23 active law is outside zero-draw scope')
        normalized = dict(row, lateral_production_index=1)
        cat._scope(normalized, raw=True)
        if row.get('call_index') != 0 or row.get('uniform_count') != 0:
            raise ValueError('LP23 shortcut consumed or invented a uniform')
        if kind == 'categorical_deterministic':
            if pending is not None: raise ValueError('nested LP23 shortcut')
            cdf = row['cumulative_probabilities']
            result = 0 if cdf[0] == 1 else 1 if cdf[0] == 0 and cdf[1] == 1 else 2 if cdf[0] == 0 and cdf[1] == 0 and cdf[2] == 1 else None
            if result is None or row.get('result') != result or row.get('result_zero_based') != result:
                raise ValueError('LP23 native deterministic result differs')
            pending = row
        else:
            if pending is None or any(row.get(k) != pending.get(k) for k in cat.BINDING + cat.CATEGORICAL_CONTEXT + ('call_index',)):
                raise ValueError('LP23 semantic context differs')
            source = cat.semantic_state(row['categorical_old_state'], pending['result_zero_based'])
            if row.get('semantic_source_state') != source or row.get('semantic_result_one_based') != cat.semantic_index(source) or row.get('categorical_previous_family') != cat.previous_family(row['categorical_old_state']):
                raise ValueError('LP23 native semantic interpretation differs')
            observed.append((pending, row)); pending = None
    if pending is not None: raise ValueError('unfinished LP23 semantic pair')
    return observed


def active():
    global _LOADED
    if _LOADED is not None: return _LOADED
    header, metadata = derive_header()
    if (HERE / 'rauh_lp23_zero_replay.hpp').read_bytes() != header: raise ValueError('LP23 header differs')
    parent.derive_header = lambda: (header, metadata)
    ax = parent.active(); ax.ORACLE = ORACLE
    old_validate = ax.validate_rows
    def validate(rows, values, expected=None):
        validate_lp23(rows)
        return old_validate([row for row in rows if not is_lp23(row)], values, expected)
    ax.validate_rows = validate
    original = ax.provenance
    def provenance():
        result = original()
        result.update(oracle=ORACLE, header_sha256=digest(header),
            lp23_zero_observer=dict(parent_producer_sha256=PARENT_SHA256,
                parent_validator_sha256=VALIDATOR_SHA256, categorical_validator_sha256=CAT_VALIDATOR_SHA256,
                header=metadata, scope='testDelayedRamification1262 deterministic LP1/2/3 only; active LP2/3 forbidden; zero uniforms added'))
        return result
    ax.provenance = provenance; _LOADED = ax; return ax


def __getattr__(name): return getattr(active(), name)
def main(): return active().main()
if __name__ == '__main__': raise SystemExit(main())
