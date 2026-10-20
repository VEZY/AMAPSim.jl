#!/usr/bin/env python3
"""Merisier stage2 observer with constructor-lifetime axis identities.

The existing stage2 producer/header remain immutable. Only actual role4 object
construction allocates a new observer ID; later callbacks reuse it. No model,
RNG transform, scheduling, parameters, scope or bound changes.
"""
from __future__ import annotations
import hashlib,json,shutil,types
from pathlib import Path

HERE=Path(__file__).resolve().parent
BASE_WRAPPER_SHA256='b97fcf425d65c3e3b704f03ea04ea873cb3d5315c78f2a2557ea6dfef68982d6'

def isolated_base():
    path=HERE/'capture_stage2_profile_replay.py';raw=path.read_bytes()
    if hashlib.sha256(raw).hexdigest()!=BASE_WRAPPER_SHA256:raise ValueError('immutable stage2 wrapper changed')
    module=types.ModuleType('_amapsim_lifetime_stage2_base');module.__file__=str(path)
    exec(compile(raw,str(path),'exec'),module.__dict__)
    return module

base=isolated_base()
BASE_HEADER_SHA256='b73ce0c2531ce3524ad3442a3a93dfc27330ec52159c70e326afa3ea5d5231a8'
_LOADED=None


def derive_header():
    raw=(HERE/'stage2_replay.hpp').read_bytes()
    if hashlib.sha256(raw).hexdigest()!=BASE_HEADER_SHA256:raise ValueError('immutable stage2 header changed')
    text=raw.decode();edits=[]
    for old,new in [
      ('if(role==4)s.constructing.insert(axis);','if(role==4&&!s.constructing.insert(axis).second)oracle_endpoint_fail("duplicate_constructor_context");'),
      ('s.actor=oracle_axis_id(axis);s.birth=birth;s.current=current;s.query=query;s.role=role;','s.actor=(role==4?oracle_new_axis_id(axis):oracle_axis_id(axis));s.birth=birth;s.current=current;s.query=query;s.role=role;')]:
        if text.count(old)!=1:raise ValueError('lifetime observer anchor differs')
        text=text.replace(old,new,1);edits.append(dict(old=old,new=new,match_count=1))
    derived=text.encode()
    return derived,dict(base_wrapper_sha256=BASE_WRAPPER_SHA256,base_header_sha256=BASE_HEADER_SHA256,derived_header_sha256=base.digest(derived),edits=edits,identity_contract='role4 actual constructor gets fresh monotone observer ID; role5 and branch_created reuse it')


def active():
    global _LOADED
    if _LOADED is not None:return _LOADED
    header,metadata=derive_header()
    if(HERE/'stage2_lifetime_replay.hpp').read_bytes()!=header:raise ValueError('lifetime header differs from reviewed derivation')
    ax=base.active();original_build=ax.build;original_capture=ax.capture;original_provenance=ax.provenance
    ax.__file__=__file__;ax.core.__file__=__file__
    def provenance():
        result=original_provenance();result['header_sha256']=metadata['derived_header_sha256'];result['lifetime_observer']=metadata;return result
    ax.provenance=provenance
    def prepare(path):
        if path.exists():raise ValueError('new lifetime tools directory required')
        path.mkdir(parents=True)
        for name in ['capture_negative_endpoint_replay.py','capture_mechanisms.py','oracle_trace.hpp','capture_replay.py']:shutil.copyfile(HERE/name,path/name)
        (path/'stage2_replay.hpp').write_bytes(header)
    def build(args):
        target=args.build_root.resolve();source=args.source_root.resolve()
        if target==source or target.is_relative_to(source)or target.exists():raise ValueError('new build outside original source required')
        tools=target.with_name(target.name+'-lifetime-source-tools');prepare(tools);ax.HERE=tools
        original_build(args);shutil.copytree(tools,target/'lifetime-tools')
    def capture(args):
        tools=args.build_root.resolve()/'lifetime-tools'
        for name in ['capture_negative_endpoint_replay.py','capture_mechanisms.py','oracle_trace.hpp','capture_replay.py']:
            if(tools/name).read_bytes()!=(HERE/name).read_bytes():raise ValueError('retained lifetime dependency changed')
        if(tools/'stage2_replay.hpp').read_bytes()!=header:raise ValueError('retained lifetime header changed')
        ax.HERE=tools;original_capture(args)
    ax.build=build;ax.capture=capture;_LOADED=ax;return ax


def __getattr__(name):return getattr(active(),name)
def main():return active().main()
if __name__=='__main__':raise SystemExit(main())
