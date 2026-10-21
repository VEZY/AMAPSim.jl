#!/usr/bin/env python3
"""Supplement Merisier's frozen stage2 native trajectory with zero-U and MTG observations."""
from __future__ import annotations
import hashlib, math, shutil, types
from pathlib import Path
HERE = Path(__file__).resolve().parent
ORACLE = 'native_cpp_merisier_stage2_state_profile_source'
PARENT_SHA256 = '955a3cc28529541166ec9b4e5607a496d1883b74ba913c6e80c19a0d6e82a33f'
PARENT_HEADER_SHA256 = 'a8c899b3eb479f10303a0171f69342d8f2b002e648129d04c8f0c36508e1724f'
PARENT_EXTRACTOR_SHA256 = '1f7b019f73faba401fc603d7a96b0b9533cbf6dbc34d6321adbb186aed14fec9'
VALIDATOR_SHA256 = '1a74e1244dd39039db945446dbca1be3b9e670be3fb280009bb64187e7fcc8f8'
SNAPSHOT_HEADER_SHA256 = 'effaee522baf876847089a551e5ec64ee1041094e11ab343765b33e39f9905d3'
INPUT_SHA256 = 'cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a'
_LOADED = None


def digest(raw): return hashlib.sha256(raw).hexdigest()
def pinned(name, expected):
    raw = (HERE / name).read_bytes()
    if digest(raw) != expected: raise ValueError('immutable parent changed ' + name)
    return raw

def derive_header():
    raw = pinned('categorical_replay.hpp', PARENT_HEADER_SHA256)
    old = b'if(!oracle_categorical_load(probabilities,cdf,count)||s.lp!=1)return;'
    new = b'if(!oracle_categorical_load(probabilities,cdf,count)||(s.lp<1||s.lp>2))return;'
    if raw.count(old) != 1 or raw.count(b'#endif') != 1: raise ValueError('native zero observer anchor differs')
    support = (HERE / 'merisier_stage2_zero_support.hpp').read_bytes()
    changed = raw.replace(old,new,1).replace(b'#endif',support + b'\n#endif',1)
    return changed, dict(parent_header_sha256=PARENT_HEADER_SHA256,support_sha256=digest(support),derived_header_sha256=digest(changed),zero_scope_old=old.decode(),zero_scope_new=new.decode(),column_count=20,uniform_capacity=256,event_capacity=512)

def load_parent():
    raw = pinned('capture_categorical_profile_replay.py',PARENT_SHA256)
    pinned('extract_categorical_profile_replay.py',PARENT_EXTRACTOR_SHA256)
    old,new = 'categorical_replay.hpp','merisier_stage2_state_replay.hpp'
    if raw.decode().count(old) != 2: raise ValueError('parent header binding differs')
    module = types.ModuleType('_amapsim_merisier_state_parent'); module.__file__ = __file__
    exec(compile(raw.decode().replace(old,new),str(HERE/'merisier_state_parent.derived.py'),'exec'),module.__dict__)
    return module
parent = load_parent()

def load_validator():
    raw = pinned('categorical_replay_validation.py',VALIDATOR_SHA256)
    module = types.ModuleType('_amapsim_merisier_state_validation');module.__file__ = __file__
    exec(compile(raw,str(HERE/'merisier_state_validation.derived.py'),'exec'),module.__dict__)
    return module
validation = load_validator()


def is_added(row):
    kind = row.get('record_kind','')
    return kind.startswith('final_mtg_') or kind == 'preformation_binomial_deterministic' or (row.get('role_code') == 7 and row.get('lateral_production_index') == 2)

def validate_added_rows(rows):
    pending = None
    for row in rows:
        kind = row.get('record_kind')
        if pending is not None and kind != 'categorical_semantic': raise ValueError('unbound added categorical semantics')
        if kind == 'preformation_binomial_deterministic':
            n,p,d = row.get('n'),row.get('p'),row.get('d')
            if any(type(v) not in (int,float) or not math.isfinite(v) or validation.f32(v) != v for v in (n,p)) or n < 0 or not 0 <= p <= 1 or type(d) is not int: raise ValueError('invalid deterministic preformation parameters')
            rounded = math.floor(n+.5)
            if rounded != 0 and p not in (0,1): raise ValueError('stochastic preformation misclassified as zero')
            required = dict(role_code=8,law_code=1,trial_index=1,uniform_count=0,call_index=0,lateral_production_index=0,whorl_slot=0,whorl_size=0,mechanism_source_code=0,bearer_reference_age=-1,probability_0=0,probability_1=0,probability_2=0,categorical_old_state=-1,rounded_n=rounded,preformation_callsite_code=1,result_before_shift=rounded if p == 1 else 0,result=(rounded if p == 1 else 0)+d)
            if any(row.get(k) != v for k,v in required.items()): raise ValueError('deterministic preformation context or result differs')
            for key in ('event_index','axis_id','gu_index_zero_based','cycle_index_zero_based','test_cursor_zero_based','initialization_cycle_index_zero_based','preformation_max_test_count','preformation_two_zone','growth_unit_test_count_before'):
                if type(row.get(key)) is not int: raise ValueError('noninteger zero preformation context')
            if row['axis_id'] < 1 or row['event_index'] < 1 or row['time'] < 0 or row['preformation_two_zone'] not in (0,1) or any(row[k] < -1 for k in ('gu_index_zero_based','cycle_index_zero_based','test_cursor_zero_based')): raise ValueError('invalid actual preformation position')
        elif row.get('role_code') == 7 and row.get('lateral_production_index') == 2:
            if kind not in ('categorical_deterministic','categorical_semantic'): raise ValueError('new active categorical scope forbidden')
            validation._scope(dict(row,lateral_production_index=1),raw=True)
            if row.get('uniform_count') != 0 or row.get('call_index') != 0: raise ValueError('new categorical shortcut consumed U')
            if kind == 'categorical_deterministic':
                cdf = row['cumulative_probabilities']; expected = 0 if cdf[0] == 1 else 1 if cdf[0] == 0 and cdf[1] == 1 else 2 if cdf[0] == cdf[1] == 0 and cdf[2] == 1 else None
                if expected is None or row.get('result') != expected or row.get('result_zero_based') != expected: raise ValueError('new native shortcut result differs')
                pending = row
            else:
                if pending is None or any(row.get(k) != pending.get(k) for k in validation.BINDING + validation.CATEGORICAL_CONTEXT + ('call_index',)): raise ValueError('new categorical result binding differs')
                state = validation.semantic_state(row['categorical_old_state'],pending['result_zero_based'])
                if row.get('semantic_source_state') != state or row.get('semantic_result_one_based') != validation.semantic_index(state) or row.get('categorical_previous_family') != validation.previous_family(row['categorical_old_state']): raise ValueError('new native semantic result differs')
                pending = None
    if pending is not None: raise ValueError('unfinished added categorical semantics')


def once(text,old,new):
    if text.count(old) != 1: raise ValueError('new observation anchor differs ' + old)
    return text.replace(old,new,1)

def patches(copied,original):
    edits = original(copied)
    for name in ('VitisModels/AmapSimMod/CycleAMAP.cpp','VitisCore/randomFct.cpp','gaspp.cpp'):
        path = copied/name; before = path.read_bytes(); text = before.decode('latin1')
        if name.endswith('CycleAMAP.cpp'):
            anchor = 'PreformEntnNumber = binodec ((Plant*)theBranc->getPlant(), prefn, prefp, prefd);'
            context = 'oracle_merisier_preform_context(theBranc,Scheduler::instance()->getTopClock(),theBranc->getBud()->birthTime,theBranc->getBud()->groEngine->phyAgeRef,phyAgeLoc,theBranc->getCurrentGuIndex(),index,theBranc->getTestIndexWithinGu(),index,maxTest,int(okZ2),theBranc->getTestNumberWithinGu(),prefn,prefp,prefd);\n '
            text = once(text,anchor,context+anchor+'\n oracle_merisier_preform_clear();')
        elif name.endswith('randomFct.cpp'):
            text = once(text,'succes = t = 0;','const float oracle_merisier_requested_n=n;\n succes = t = 0;')
            text = once(text,'for (i=0; i<n; i++)','oracle_merisier_preform_begin(oracle_merisier_requested_n,n,p,d);\n for (i=0; i<n; i++)')
            text = once(text,'return (t+d);','oracle_merisier_preform_end((long)n,t,t+d);\n return (t+d);')
        else:
            text = once(text,'#include "PlotManager.h"','#include "PlotManager.h"\n#include "../rauh_final_mtg_snapshot.hpp"')
            text = once(text,'        oracle_endpoint_finish();','        oracle_final_mtg_snapshot(plant);\n        oracle_endpoint_finish();')
            pinned('rauh_final_mtg_snapshot.hpp',SNAPSHOT_HEADER_SHA256)
            shutil.copyfile(HERE/'rauh_final_mtg_snapshot.hpp',copied.parent/'rauh_final_mtg_snapshot.hpp')
        path.write_bytes(text.encode('latin1')); edits.append(dict(path=name,kind='zero_draw_or_postrun_Ss_observer_no_native_transform_change',before_sha256=digest(before),replay_sha256=digest(path.read_bytes())))
    return edits


def active():
    global _LOADED
    if _LOADED is not None: return _LOADED
    header,metadata = derive_header()
    if (HERE/'merisier_stage2_state_replay.hpp').read_bytes() != header: raise ValueError('new combined header differs')
    parent.derive_header = lambda:(header,metadata)
    ax = parent.active(); ax.ORACLE = ORACLE
    old_patches,old_validate,old_provenance,old_capture = ax.patches,ax.validate_rows,ax.provenance,ax.capture
    ax.patches = lambda copied:patches(copied,old_patches)
    def validate(rows,values,expected=None):
        validate_added_rows(rows)
        return old_validate([row for row in rows if not is_added(row)],values,expected)
    ax.validate_rows = validate
    def provenance():
        result = old_provenance();result.update(oracle=ORACLE,header_sha256=digest(header),merisier_state_observer=dict(parent_producer_sha256=PARENT_SHA256,parent_extractor_sha256=PARENT_EXTRACTOR_SHA256,parent_validator_sha256=VALIDATOR_SHA256,header=metadata,snapshot_header_sha256=SNAPSHOT_HEADER_SHA256,scope='Cycle135 zero-U endpoint preformation; delayed1262 zero-U LP1/2; postrun direct Ss physical hierarchy; all existing native transforms unchanged'))
        return result
    ax.provenance = provenance
    def capture(args):
        if digest(args.input.resolve().read_bytes()) != INPUT_SHA256: raise ValueError('new observer accepts authentic Merisier only')
        snapshot = args.build_root.resolve()/'rauh_final_mtg_snapshot.hpp'
        if digest(snapshot.read_bytes()) != SNAPSHOT_HEADER_SHA256: raise ValueError('retained physical observer differs')
        return old_capture(args)
    ax.capture = capture; _LOADED = ax; return ax


def __getattr__(name): return getattr(active(),name)
def main(): return active().main()
if __name__ == '__main__': raise SystemExit(main())
