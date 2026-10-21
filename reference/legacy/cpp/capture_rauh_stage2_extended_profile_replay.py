#!/usr/bin/env python3
"""Opt-in 512-uniform continuation of the immutable Rauh source observer.

Only the native input capacity changes. Laws, source patches, event budget,
strict contexts and native transforms remain those of the pinned parent.
"""
from __future__ import annotations
import hashlib,types
from pathlib import Path

HERE=Path(__file__).resolve().parent
ORACLE='native_cpp_rauh_stage2_extended_profile_source'
PARENT_SHA256='451ea2d9587ecdac254b330ca5e51d35af16e8b862e6353c3d6c6da3845b679b'
PARENT_HEADER_SHA256='1e1a3dca9b5c14de3d7bb9368e51d08f388555291b7869c95c51139481bf076e'
PARENT_EXTRACTOR_SHA256='48c07cd9eabbfb55d536a2510ad932805d4ea909c0d6dc285cf9baea762690f6'
CAPACITY_HELPER_SHA256='0b4cc00fd1fa1b9659cd109b6988ea35c4bff5eb9f999db24b9f31de4f631707'
LIMIT=512
_LOADED=None

def digest(raw):return hashlib.sha256(raw).hexdigest()
def pinned(name,sha):
    raw=(HERE/name).read_bytes()
    if digest(raw)!=sha:raise ValueError('immutable parent changed '+name)
    return raw

def derive_header():
    raw=pinned('rauh_stage2_replay.hpp',PARENT_HEADER_SHA256)
    old=b'if(s.values.size()>=256)';new=b'if(s.values.size()>=512)'
    if raw.count(old)!=1:raise ValueError('uniform capacity anchor differs')
    changed=raw.replace(old,new,1)
    return changed,dict(parent_header_sha256=PARENT_HEADER_SHA256,derived_header_sha256=digest(changed),old=old.decode(),new=new.decode(),match_count=1,parent_uniform_capacity=256,uniform_capacity=512,event_capacity=512,column_count=20)

def load_parent():
    raw=pinned('capture_rauh_stage2_profile_replay.py',PARENT_SHA256)
    pinned('extract_rauh_stage2_profile_replay.py',PARENT_EXTRACTOR_SHA256)
    changes=[('native_cpp_rauh_stage2_profile_source',ORACLE,1),('rauh_stage2_replay.hpp','rauh_stage2_extended_replay.hpp',2),('import rauh_stage2_replay_validation as validation','import rauh_stage2_extended_replay_validation as validation',1)]
    text=raw.decode()
    for old,new,count in changes:
        if text.count(old)!=count:raise ValueError('parent derivation anchor differs '+old)
        text=text.replace(old,new)
    module=types.ModuleType('_amapsim_rauh_extended_parent');module.__file__=__file__
    exec(compile(text,str(HERE/'rauh_extended_parent.derived.py'),'exec'),module.__dict__)
    return module,dict(parent_producer_sha256=PARENT_SHA256,parent_extractor_sha256=PARENT_EXTRACTOR_SHA256,derived_parent_sha256=digest(text.encode()),edits=[dict(old=old,new=new,match_count=count)for old,new,count in changes])

def load_capacity():
    raw=pinned('capture_lateral_birth_replay.py',CAPACITY_HELPER_SHA256)
    old='LIMIT=256';new='LIMIT=512';text=raw.decode()
    if text.count(old)!=1:raise ValueError('capacity helper anchor differs')
    text=text.replace(old,new,1);module=types.ModuleType('_amapsim_rauh_extended_capacity');module.__file__=__file__
    exec(compile(text,str(HERE/'rauh_extended_capacity.derived.py'),'exec'),module.__dict__)
    return module,dict(parent_sha256=CAPACITY_HELPER_SHA256,derived_sha256=digest(text.encode()),old=old,new=new,match_count=1)

parent,PARENT_DERIVATION=load_parent()
base=parent.base

def active():
    global _LOADED
    if _LOADED is not None:return _LOADED
    header,metadata=derive_header()
    if(HERE/'rauh_stage2_extended_replay.hpp').read_bytes()!=header:raise ValueError('extended header differs')
    parent.derive_header=lambda:(header,metadata)
    ax=parent.active();ax.capacity,capacity_metadata=load_capacity();original=ax.provenance
    def provenance():
        result=original();result.update(uniform_capacity=512,event_capacity=512,scope='Rauh endpoint residences and Cycle135 rounded_n1 only; extended512U; source transforms unchanged',extended_uniform_capacity=dict(parent=PARENT_DERIVATION,header=metadata,capacity_reader=capacity_metadata))
        return result
    ax.provenance=provenance;_LOADED=ax;return ax

def __getattr__(name):return getattr(active(),name)
def main():return active().main()
if __name__=='__main__':raise SystemExit(main())
