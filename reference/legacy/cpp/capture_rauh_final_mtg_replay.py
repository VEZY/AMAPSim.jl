#!/usr/bin/env python3
"""Supplementary final physical decomposition after the unchanged Rauh replay."""
from __future__ import annotations
import hashlib,types,shutil
from pathlib import Path
HERE=Path(__file__).resolve().parent
ORACLE='native_cpp_rauh_final_mtg_profile_source'
PARENT_SHA256='6ef7f7e3c0cfa20838627435bf56eaa91588cb0a55f38c0b96f2c365b4a2a4b5'
PARENT_EXTRACTOR_SHA256='df0e43cdb8181af2a05c88939a925fc4a6464518aa663dda789fd7e236286835'
_LOADED=None
def digest(raw):return hashlib.sha256(raw).hexdigest()
def load_parent():
    raw=(HERE/'capture_rauh_stage2_extended_profile_replay.py').read_bytes()
    if digest(raw)!=PARENT_SHA256 or digest((HERE/'extract_rauh_stage2_extended_profile_replay.py').read_bytes())!=PARENT_EXTRACTOR_SHA256:raise ValueError('immutable parent changed')
    module=types.ModuleType('_amapsim_rauh_final_mtg_parent');module.__file__=__file__
    exec(compile(raw,str(HERE/'rauh_final_mtg_parent.derived.py'),'exec'),module.__dict__)
    return module
parent=load_parent()
def patches(copied,original):
    edits=original(copied);path=copied/'gaspp.cpp';before=path.read_bytes();text=before.decode('latin1')
    changes=[('#include "PlotManager.h"','#include "PlotManager.h"\n#include "../rauh_final_mtg_snapshot.hpp"'),('        oracle_endpoint_finish();','        oracle_final_mtg_snapshot(plant);\n        oracle_endpoint_finish();')]
    for old,new in changes:
        if text.count(old)!=1:raise ValueError('postrun snapshot anchor differs')
        text=text.replace(old,new,1)
    path.write_bytes(text.encode('latin1'));shutil.copyfile(HERE/'rauh_final_mtg_snapshot.hpp',copied.parent/'rauh_final_mtg_snapshot.hpp')
    edits.append(dict(path='gaspp.cpp',kind='postrun_read_only_Ss_physical_decomposition_snapshot',before_sha256=digest(before),replay_sha256=digest(path.read_bytes()),edits=[dict(old=old,new=new,match_count=1)for old,new in changes]));return edits
def active():
    global _LOADED
    if _LOADED is not None:return _LOADED
    ax=parent.active();ax.ORACLE=ORACLE;original=ax.patches;ax.patches=lambda copied:patches(copied,original)
    original_provenance=ax.provenance
    def provenance():
        result=original_provenance();result.update(oracle=ORACLE,final_mtg_observer=dict(parent_producer_sha256=PARENT_SHA256,parent_extractor_sha256=PARENT_EXTRACTOR_SHA256,snapshot_header_sha256=digest((HERE/'rauh_final_mtg_snapshot.hpp').read_bytes()),scope='postrun direct Ss child decomposition; empty containers preserved; no cursor or RNG mutation; no GU birth or lengths inferred'))
        return result
    ax.provenance=provenance;original_capture=ax.capture
    def capture(args):
        if (args.build_root.resolve()/'rauh_final_mtg_snapshot.hpp').read_bytes()!=(HERE/'rauh_final_mtg_snapshot.hpp').read_bytes():raise ValueError('retained final snapshot header changed')
        return original_capture(args)
    ax.capture=capture;_LOADED=ax;return ax
def __getattr__(name):return getattr(active(),name)
def main():return active().main()
if __name__=='__main__':raise SystemExit(main())
