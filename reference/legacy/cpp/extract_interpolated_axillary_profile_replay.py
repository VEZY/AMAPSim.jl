#!/usr/bin/env python3
"""Project new native interpolated stage2 observations through pinned pruning mapping."""
from __future__ import annotations
import argparse,types
from pathlib import Path
import capture_interpolated_axillary_profile_replay as producer

HERE=Path(__file__).resolve().parent
BASE_SHA256='9fe80b957570bd74c55978f9f03b00c8ce4ca7c7778b499630aab7c2d2934668'


def derived_extractor():
    raw=producer.pinned('extract_stage2_pruning_profile_replay.py',BASE_SHA256);text=raw.decode();edits=[]
    for old,new,count in [
      ('capture_stage2_lifetime_profile_replay','capture_interpolated_axillary_profile_replay',2),
      ("'native_cpp_stage2_profile_source'",repr(producer.ORACLE),1)]:
        if text.count(old)!=count:raise ValueError('interpolated projection anchor differs')
        text=text.replace(old,new);edits.append(dict(old=old,new=new,match_count=count))
    changed=text.encode();module=types.ModuleType('_amapsim_interpolated_pruning_extractor');module.__file__=__file__
    exec(compile(changed,str(HERE/'interpolated_pruning.derived.py'),'exec'),module.__dict__)
    return module,dict(parent_sha256=BASE_SHA256,derived_sha256=producer.digest(changed),edits=edits)


def extract(raw_path,capture_path,tape_path,values_path):
    module,metadata=derived_extractor();data=module.extract(raw_path,capture_path,tape_path,values_path)
    data['provenance']['interpolated_extractor_derivation']=metadata
    data['provenance']['scope']='RETARDE1 mechanism2 LP1 finite native Float32 0<p<1 and endpoint residences; actual source contexts and exact per-call p'
    return data


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ['raw','capture','tape','values','output']:p.add_argument('--'+name,type=Path,required=True)
    args=p.parse_args()
    try:
        if args.output.exists():raise ValueError('refuse overwrite')
        module,_=derived_extractor();native,_=module.derived_extractor();args.output.write_bytes(native.mechanisms.toml_bytes(extract(args.raw,args.capture,args.tape,args.values)))
    except(ValueError,OSError,KeyError)as error:p.exit(1,str(error)+'\n')
if __name__=='__main__':main()
