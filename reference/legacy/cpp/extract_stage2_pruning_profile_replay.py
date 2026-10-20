#!/usr/bin/env python3
"""Stage2 prefix projection with the existing native pruning event contract.

The immutable capture's event_count remains its count of growth-end rows.
Closed dispatches additionally count verified pruning effects, at their ORIGINAL
source event indices. No final architecture/completion is invented for a prefix.
"""
from __future__ import annotations
import argparse,json,types
from pathlib import Path
import capture_stage2_lifetime_profile_replay as producer

HERE=Path(__file__).resolve().parent
BASE_SHA256='950cb9a78965143dfbc6cc07cc0cfefee52d3bc428a6ebb9e22eb05108182914'


def derived_extractor():
    raw=(HERE/'extract_axillary_profile_replay.py').read_bytes()
    if producer.base.digest(raw)!=BASE_SHA256:raise ValueError('immutable extractor changed')
    text=raw.decode();edits=[]
    def replace(old,new):
        nonlocal text
        if text.count(old)!=1:raise ValueError('pruning projection anchor differs '+repr(old))
        text=text.replace(old,new,1);edits.append(dict(old=old,new=new,match_count=1))
    replace('import capture_axillary_profile_replay as producer','import capture_stage2_lifetime_profile_replay as producer')
    replace("pending=dict(begin=row,branches=[])","pending=dict(begin=row,branches=[],pruning=[])")
    replace("        elif kind=='bud_event_end':",'''        elif kind=='pruning_begin':
            if pending is None or pending['pruning'] or row['axis_id']!=pending['begin']['axis_id']or row['time']!=pending['begin']['time']:raise ValueError('unbound/duplicate pruning begin')
            if row['mode']not in(1,2):raise ValueError('unknown pruning mode')
            pending['pruning'].append(row)
        elif kind in('pruning_total','pruning_progressive'):
            if pending is None or len(pending['pruning'])!=1 or row['axis_id']!=pending['begin']['axis_id']or row['time']!=pending['begin']['time']or pending['begin']['death_before']!=1:raise ValueError('unbound pruning effect')
            begin=pending['begin'];mode=pending['pruning'][0]['mode']
            if mode==1 and kind=='pruning_progressive':raise ValueError('total pruning cannot have progressive effect')
            event=dict(record_kind='bud_event',event_index=begin['event_index'],time=begin['time'],axis_id=begin['axis_id'],parent_axis_id=begin['parent_axis_id'],pruning_event='total_pruning'if mode==1 else'progressive_pruning',pruning_action='total_axis_pruning'if kind=='pruning_total'else'remove_terminal_growth_unit')
            mechanisms.finish(event,mechanisms.EVENT_SEMANTICS)
            events.append(event);branches.extend(pending['branches']);pending=None
        elif kind=='bud_event_end':''')
    replace("cap['event_count']!=len(data['events'])","cap['event_count']!=len([r for r in rows if r['record_kind']=='bud_event_end'])")
    derived=text.encode();module=types.ModuleType('_amapsim_stage2_pruning_extractor');module.__file__=__file__
    exec(compile(derived,str(HERE/'extract_stage2_pruning.derived.py'),'exec'),module.__dict__)
    return module,dict(original_sha256=BASE_SHA256,derived_sha256=producer.base.digest(derived),edits=edits)


def extract(raw_path:Path,capture_path:Path,tape_path:Path,values_path:Path)->dict:
    cap=json.loads(capture_path.read_text())
    if cap.get('requested_stage')!=2 or cap.get('oracle')!='native_cpp_stage2_profile_source':raise ValueError('native stage2 request/oracle required')
    module,derivation=derived_extractor();data=module.extract(raw_path,capture_path,tape_path,values_path)
    if data['requested_stage']!=2 or data['terminal'].get('requested_stage')!=2:raise ValueError('native terminal stage differs')
    rows=[json.loads(line)for line in raw_path.read_text().splitlines()]
    growth_count=sum(r['record_kind']=='bud_event_end'for r in rows)
    pruning_count=sum(r['record_kind']in('pruning_total','pruning_progressive')for r in rows)
    if len(data['events'])!=growth_count+pruning_count:raise ValueError('closed growth/pruning dispatch count differs')
    if [r['event_index']for r in data['events']]!=list(range(1,len(data['events'])+1)):raise ValueError('source dispatch indices not contiguous')
    if 'pending_event'in data and data['pending_event']['event_index']!=len(data['events'])+1:raise ValueError('pending dispatch ordinal differs')
    data['growth_event_count']=growth_count;data['pruning_event_count']=pruning_count
    data['terminal']['closed_dispatch_count']=len(data['events']);data['terminal']['capture_growth_event_count']=cap['event_count']
    data['provenance']['stage2_pruning_extractor_derivation']=derivation
    data['provenance']['event_count_contract']='capture.event_count counts growth ends; expected events retain all growth/pruning source ordinals'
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
