#!/usr/bin/env python3
"""Stage2-only wrapper of the immutable raw-only axillary expectation extractor."""
from __future__ import annotations
import argparse,json,types
from pathlib import Path
import capture_stage2_profile_replay as producer

HERE=Path(__file__).resolve().parent
BASE_SHA256='950cb9a78965143dfbc6cc07cc0cfefee52d3bc428a6ebb9e22eb05108182914'


def derived_extractor():
    raw=(HERE/'extract_axillary_profile_replay.py').read_bytes()
    if producer.digest(raw)!=BASE_SHA256:raise ValueError('immutable extractor changed')
    old='import capture_axillary_profile_replay as producer';new='import capture_stage2_profile_replay as producer'
    text=raw.decode()
    if text.count(old)!=1:raise ValueError('extractor adapter anchor differs')
    derived=text.replace(old,new,1).encode();module=types.ModuleType('_amapsim_stage2_extractor');module.__file__=__file__
    exec(compile(derived,str(HERE/'extract_stage2.derived.py'),'exec'),module.__dict__)
    return module,dict(original_sha256=BASE_SHA256,derived_sha256=producer.digest(derived),old=old,new=new,match_count=1)


def extract(raw_path:Path,capture_path:Path,tape_path:Path,values_path:Path)->dict:
    cap=json.loads(capture_path.read_text())
    if cap.get('requested_stage')!=2 or cap.get('oracle')!='native_cpp_stage2_profile_source':raise ValueError('stage2 native request/oracle required')
    module,derivation=derived_extractor();data=module.extract(raw_path,capture_path,tape_path,values_path)
    if data['requested_stage']!=2 or data['terminal'].get('requested_stage')!=2:raise ValueError('stage2 observed request/terminal differs')
    data['provenance']['stage2_extractor_derivation']=derivation
    return data


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ['raw','capture','tape','values','output']:p.add_argument('--'+name,type=Path,required=True)
    args=p.parse_args()
    try:
        if args.output.exists():raise ValueError('refuse overwrite')
        module,_=derived_extractor();args.output.write_bytes(module.mechanisms.toml_bytes(extract(args.raw,args.capture,args.tape,args.values)))
    except(ValueError,OSError,KeyError)as error:p.exit(1,str(error)+'\n')
if __name__=='__main__':main()
