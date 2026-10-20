#!/usr/bin/env python3
"""Bounded stage2 RETARDE1/LP1 replay admitting the native probability at one verified callsite.

A pinned isolated lifetime observer is reused. The native Bernoulli transform,
actual callsite/context and constructor identity rule remain unchanged. Only the RETARDE1/LP1 callsite admits finite native Float32 probabilities
strictly between zero and one; each actual p remains part of the replay context.
"""
from __future__ import annotations
import hashlib,struct,types
from pathlib import Path

HERE=Path(__file__).resolve().parent
ORACLE='native_cpp_interpolated_axillary_profile_source'
PARENT_SHA256='8c75bbcde138c78996e25bc2ee8e207edf99d1c6665f21da747c7b0c10b489cc'
PARENT_HEADER_SHA256='af754cc96c14646d650190ae7030e47fe9ea407957eb44df16cedbd09287bef8'
PARENT_EXTRACTOR_SHA256='9fe80b957570bd74c55978f9f03b00c8ce4ca7c7778b499630aab7c2d2934668'
PROBABILITY_CONTRACT='finite native Float32 0<p<1 at RETARDE1 mechanism2 LP1 only'
_LOADED=None


def digest(raw):return hashlib.sha256(raw).hexdigest()
def pinned(name,expected):
    raw=(HERE/name).read_bytes()
    if digest(raw)!=expected:raise ValueError('immutable parent changed '+name)
    return raw

def derive_header():
    raw=pinned('stage2_lifetime_replay.hpp',PARENT_HEADER_SHA256)
    old='p!=float(.4)';new='(!std::isfinite(p)||p<=0||p>=1)'
    text=raw.decode()
    if text.count(old)!=1:raise ValueError('probability observer anchor differs')
    changed=text.replace(old,new,1).encode()
    return changed,dict(parent_header_sha256=PARENT_HEADER_SHA256,derived_header_sha256=digest(changed),edits=[dict(old=old,new=new,match_count=1)],probability_contract=PROBABILITY_CONTRACT)


def load_parent():
    raw=pinned('capture_stage2_lifetime_profile_replay.py',PARENT_SHA256)
    pinned('extract_stage2_pruning_profile_replay.py',PARENT_EXTRACTOR_SHA256)
    text=raw.decode();old="HERE/'stage2_lifetime_replay.hpp'";new="HERE/'interpolated_axillary_replay.hpp'"
    if text.count(old)!=1:raise ValueError('parent header binding anchor differs')
    changed=text.replace(old,new,1).encode()
    module=types.ModuleType('_amapsim_interpolated_lifetime_parent');module.__file__=__file__
    exec(compile(changed,str(HERE/'interpolated_lifetime.derived.py'),'exec'),module.__dict__)
    return module,dict(parent_producer_sha256=PARENT_SHA256,parent_extractor_sha256=PARENT_EXTRACTOR_SHA256,derived_parent_sha256=digest(changed),edits=[dict(old=old,new=new,match_count=1)])

parent,PARENT_DERIVATION=load_parent()
# The source-only pruning projector uses this digest helper. This is an isolated
# stage2 instance: no globally imported historical producer cache is modified.
base=parent.base


def derive_validator(raw):
    text=raw.decode();edits=[]
    pairs=[
      ("ORACLE='native_cpp_stage2_profile_source'",f'ORACLE={ORACLE!r}'),
      ("expected=dict(law_code=2,n=1,p=P,d=0,trial_index=1)","expected=dict(law_code=2,n=1,p=row['p'],d=0,trial_index=1)\n            if not 0<row['p']<1 or struct.unpack('f',struct.pack('f',row['p']))[0]!=row['p']:raise ValueError('invalid native Float32 probability')"),
      ("required=dict(law_code=2,n=1,p=P,d=0,lateral_production_index=1,mechanism_source_code=2)","required=dict(law_code=2,n=1,p=row['p'],d=0,lateral_production_index=1,mechanism_source_code=2)\n            if not 0<row['p']<1 or struct.unpack('f',struct.pack('f',row['p']))[0]!=row['p']:raise ValueError('invalid native Float32 probability')")]
    for old,new in pairs:
        if text.count(old)!=1:raise ValueError('validator probability anchor differs '+old)
        text=text.replace(old,new,1);edits.append(dict(old=old,new=new,match_count=1))
    changed=text.encode();return changed,dict(before_sha256=digest(raw),derived_sha256=digest(changed),edits=edits)


def active():
    global _LOADED
    if _LOADED is not None:return _LOADED
    header,header_metadata=derive_header()
    if(HERE/'interpolated_axillary_replay.hpp').read_bytes()!=header:raise ValueError('new header differs from reviewed derivation')
    original_sources=base.derived_sources
    def sources():
        core,axillary,old_header,metadata=original_sources();axillary,validator_metadata=derive_validator(axillary)
        metadata['interpolated_validator_derivation']=validator_metadata
        return core,axillary,old_header,metadata
    base.derived_sources=sources
    original_header=parent.derive_header
    def extended_header():
        _,lifetime_metadata=original_header()
        lifetime_metadata['derived_header_sha256']=digest(header)
        lifetime_metadata['interpolated_axillary_observer']=dict(parent_derivation=PARENT_DERIVATION,header_derivation=header_metadata,scope='RETARDE1 mechanism2 LP1; finite native Float32 0<p<1 with exact per-call p; endpoint residences unchanged')
        return header,lifetime_metadata
    parent.derive_header=extended_header
    ax=parent.active();original_provenance=ax.provenance
    def provenance():
        result=original_provenance()
        result['scope']='delayed_type1_mechanism2_lp1_finite_native_float32_open_unit_probability; negative_endpoint_residences'
        return result
    ax.provenance=provenance;_LOADED=ax;return ax


def __getattr__(name):return getattr(active(),name)
def main():return active().main()
if __name__=='__main__':raise SystemExit(main())
