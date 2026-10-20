#!/usr/bin/env python3
"""Hash-pinned horizon2 derivation of the immutable axillary source observer.

Only horizon admission/argv/receipts/validators and a pre-init horizon observation
change. Laws, scope, uniform capacity256, event capacity512 and30s stay intact.
Every textual derivation is counted and identified by before/after content SHA.
"""
from __future__ import annotations
import hashlib,json,sys,types
from pathlib import Path

HERE=Path(__file__).resolve().parent
PINS={
 'capture_negative_endpoint_replay.py':'397e661414e677d14ce3bc1394d2037188d1044efbdce708f3e6c77191d61dd3',
 'capture_axillary_profile_replay.py':'94047e85a28d97eea15b822655b6b3db7351927ab5c5e7f879dc511bd71d3d10',
 'axillary_replay.hpp':'1b244f143f89350bf9c226d18af0e4593d607bffdc1ec9392410742f7bff376c'}
_LOADED=None


def digest(data):return hashlib.sha256(data).hexdigest()


def derive(name,edits):
    raw=(HERE/name).read_bytes()
    if digest(raw)!=PINS[name]:raise ValueError('immutable stage1 dependency changed '+name)
    text=raw.decode();records=[]
    for old,new,count in edits:
        if text.count(old)!=count:raise ValueError('nonunique horizon derivation '+repr(old))
        text=text.replace(old,new);records.append(dict(old=old,new=new,match_count=count))
    changed=text.encode()
    return changed,dict(path='reference/legacy/cpp/'+name,original_sha256=digest(raw),derived_sha256=digest(changed),edits=records)


def derived_sources():
    core,core_meta=derive('capture_negative_endpoint_replay.py',[
      ('args.stage != 1','args.stage != 2',1),
      ('requested stage1 and seed1 required','requested stage2 and seed1 required',1),
      ('f"/input/{parameter.name}", "1", "1", "-S0"','f"/input/{parameter.name}", "2", "1", "-S0"',1),
      ('requested_stage=1,seed=1','requested_stage=2,seed=1',1),
      ('legacy.validate_capture_rows(rows,1,False)','legacy.validate_capture_rows(rows,2,False)',1),
      ('source stage1','source stage2',2)])
    axillary,ax_meta=derive('capture_axillary_profile_replay.py',[
      ('import capture_negative_endpoint_replay as core','import _amapsim_stage2_core as core',1),
      ("ORACLE='native_cpp_axillary_profile_source'","ORACLE='native_cpp_stage2_profile_source'",1),
      ("HERE/'axillary_replay.hpp'","HERE/'stage2_replay.hpp'",3),
      ('core.legacy.validate_capture_rows(rows,1,False)','core.legacy.validate_capture_rows(rows,2,False)',1)])
    header,header_meta=derive('axillary_replay.hpp',[
      ('\\"requested_stage\\":1','\\"requested_stage\\":2',1),
      ('\\"stop_kind\\":\\"event_budget\\"','\\"requested_stage\\":2,\\"stop_kind\\":\\"event_budget\\"',1),
      ('\\"stop_kind\\":\\"unsupported_random\\"','\\"requested_stage\\":2,\\"stop_kind\\":\\"unsupported_random\\"',1),
      ('\\"stop_kind\\":\\"uniform_budget\\"','\\"requested_stage\\":2,\\"stop_kind\\":\\"uniform_budget\\"',1)])
    return core,axillary,header,dict(requested_stage=2,uniform_capacity=256,event_capacity=512,changes=[core_meta,ax_meta,header_meta])


def load_module(name,source):
    module=types.ModuleType(name);module.__file__=__file__;sys.modules[name]=module
    exec(compile(source,str(HERE/(name+'.derived.py')),'exec'),module.__dict__)
    return module


def active():
    global _LOADED
    if _LOADED is not None:return _LOADED
    core_source,ax_source,header,metadata=derived_sources()
    if(HERE/'stage2_replay.hpp').read_bytes()!=header:raise ValueError('tracked stage2 header differs from reviewed derivation')
    core=load_module('_amapsim_stage2_core',core_source)
    axillary=load_module('_amapsim_stage2_axillary',ax_source)
    original_patches=axillary.patches
    def observe_horizon(copied):
        edits=original_patches(copied);path=copied/'gaspp.cpp';raw=path.read_bytes()
        anchor='plt->init();'
        observation=r'''oracle_write("stage2_configuration",",\"requested_stage\":2,\"horizon\":%.17g,\"topology_simplification\":%d,\"geometry_simplification\":%d",Scheduler::instance()->getHotStop(),int(plt->getConfigData().cfg_topoSimp),int(plt->getConfigData().cfg_geoSimp));
        '''
        changed=core.legacy.replace_once(raw.decode('latin1'),anchor,observation+anchor).encode('latin1');path.write_bytes(changed)
        edits.append(dict(path='gaspp.cpp',kind='actual_pre_initialization_horizon',before_sha256=digest(raw),replay_sha256=digest(changed)))
        return edits
    axillary.patches=observe_horizon
    original_provenance=axillary.provenance
    def provenance():
        result=original_provenance();result['stage2_derivation']=metadata;return result
    axillary.provenance=provenance
    original_validate=axillary.validate_rows
    def validate(rows,values,expected=None):
        actual=original_validate(rows,values,expected)
        configs=[r for r in rows if r['record_kind']=='stage2_configuration']
        if len(configs)!=1 or rows[0]is not configs[0]:raise ValueError('one actual pre-initialization configuration required')
        if any(configs[0].get(k)!=v for k,v in dict(requested_stage=2,horizon=2,topology_simplification=0,geometry_simplification=0).items()):raise ValueError('native horizon/flags differ')
        terminal=next(r for r in rows if r['record_kind']=='endpoint_terminal')
        if terminal.get('requested_stage')!=2:raise ValueError('native terminal stage differs')
        return actual
    axillary.validate_rows=validate
    _LOADED=axillary
    return axillary


def __getattr__(name):return getattr(active(),name)

def main():return active().main()
if __name__=='__main__':raise SystemExit(main())
