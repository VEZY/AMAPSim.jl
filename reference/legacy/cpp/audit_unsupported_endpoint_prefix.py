#!/usr/bin/env python3
"""Extract a closed observation prefix ending BEFORE an unsupported random call.

This separate extractor preserves the earlier tape-exhaustion auditor's bytes.
No final architecture is inferred from an unfinished dispatch.
"""
from __future__ import annotations
import argparse,json,math
from pathlib import Path
import capture_negative_endpoint_replay as producer
from extract_mechanisms import MECHANISMS,toml_bytes


def inspect_prefix(raw:bytes,values:list[float],tape:list[dict])->dict:
    rows=[json.loads(line)for line in raw.splitlines()if line.strip()]
    if not rows or any(r.get('schema_version')!=1 for r in rows):raise ValueError('invalid schema')
    projected=producer.validate_rows(rows,values,tape)
    terminal=rows[-1]
    if terminal.get('record_kind')!='endpoint_terminal' or terminal.get('stop_kind')!='unsupported_random' or terminal.get('profile_completed')is not False:raise ValueError('not an unsupported-law stop')
    residences=[];events=[];branches=[];law=None;pending=None;last_event=0
    for row in rows[:-1]:
        kind=row['record_kind']
        if kind=='negative_binomial_begin':
            if law is not None:raise ValueError('nested law')
            law=dict(begin=row)
        elif kind=='residence_draw':
            if law is None or 'draw'in law:raise ValueError('unbound draw')
            law['draw']=row
        elif kind=='residence_end':
            if law is None or 'draw'not in law:raise ValueError('unbound residence end')
            draw=law['draw'];begin=law['begin']
            for key in ['event_index','axis_id','time','gu_index_zero_based','cycle_index_zero_based','test_cursor_zero_based','role_code','query_reference_age','current_reference_age','birth_time','law_code','n','p','d']:
                if row[key]!=draw[key] or row[key]!=begin[key]:raise ValueError('residence binding mismatch')
            res={k:v for k,v in row.items()if k not in ('record_kind','schema_version')}
            res.update(trial_index=draw['trial_index'],uniform_value=draw['value'],phase='initial_nondifferentiation'if row['role_code']==4 else'vigor_transition_residence')
            residences.append(res);law=None
        elif kind=='bud_event_begin':
            if pending is not None or row['event_index']!=last_event+1:raise ValueError('event sequence differs')
            pending=dict(begin=row,branches=[]);last_event=row['event_index']
        elif kind=='branch_created':
            if pending is None or row['time']!=pending['begin']['time']or row['parent_axis_id']!=pending['begin']['axis_id']:raise ValueError('unbound branch')
            b={k:v for k,v in row.items()if k not in ('schema_version','record_kind')}
            b.update(event_index=last_event,mechanism=MECHANISMS[row['mechanism_source_code']],lateral_production_index=row['lateral_production_index_zero_based']+1,whorl_slot=row['whorl_slot_one_based'],bearer_test_index=row['bearer_axis_test_index_zero_based']+1)
            pending['branches'].append(b)
        elif kind=='bud_event_end':
            if pending is None or any(row[k]!=pending['begin'][k]for k in ['event_index','axis_id','parent_axis_id','time']):raise ValueError('unbound event end')
            e={k:v for k,v in row.items()if k not in ('schema_version','record_kind')}
            e.update(bud_died=bool(row['death_after_growth']),survived=not bool(row['death_after_growth']),realized=row['realized_after']>row['realized_before'],axis_ended=bool(row['end_unit_after_growth']&1),growth_unit_ended=bool(row['end_unit_after_growth']&2))
            if row['growth_unit_index_zero_based']>=0:
                e.update(growth_unit_index=row['growth_unit_index_zero_based']+1,cycle_index=row['cycle_index_zero_based']+1,cycle_ended=bool(row['intrinsic_cycle_ended']))
                if row['main_test_created']:e['growth_unit_test_index']=row['main_growth_unit_test_index_zero_based']+1
            for name,codes in [('immediate',{1}),('delayed',{2,3}),('cycle_delayed',{6}),('traumatic',{4})]:e[name+'_branch_count']=sum(b['mechanism_source_code']in codes for b in pending['branches'])
            events.append(e);branches.extend(pending['branches']);pending=None
        elif kind not in ['residence_context','constructor_complete','polycycle_observation']:raise ValueError('unexpected raw record')
    if law is not None or pending is None or len(residences)!=len(projected):raise ValueError('unsupported stop must have no active supported law and one pending event')
    if terminal['event_index']!=pending['begin']['event_index']or terminal['time']!=pending['begin']['time']or terminal['axis_id']!=pending['begin']['axis_id']:raise ValueError('terminal owner differs')
    t={k:v for k,v in terminal.items()if k not in ['schema_version','record_kind']}
    t.update(event_count=len(events),pending_event_index=last_event,requested_stage_completed=False,process_exitcode=88,harness_exitcode=0,qualification='closed_observation_prefix_only; unsupported_law_not_consumed')
    return dict(residences=residences,events=events,branches=branches,pending_event=pending['begin'],terminal=t)


def extract(raw_path:Path,capture_path:Path,tape_path:Path,values_path:Path)->dict:
    raw=raw_path.read_bytes();capture=json.loads(capture_path.read_text());tape=producer.tape_rows(tape_path);values=producer.record_values(values_path)
    for key,value in [('oracle','native_cpp_negative_endpoint_profile_source'),('source_tree_sha256',producer.SOURCE_TREE_SHA256),('image_sha256',producer.legacy.IMAGE),('operation','replay'),('stop_kind','unsupported_random'),('process_exitcode',88),('termsignal',0),('harness_exitcode',0),('profile_completed',False),('prefix_validated',True),('topology_simplification',0),('geometry_simplification',0)]:
        if capture.get(key)!=value:raise ValueError('capture contract differs '+key)
    if capture['raw_sha256']!=producer.legacy.digest(raw)or capture['uniform_tape_sha256']!=producer.legacy.digest(tape_path.read_bytes()):raise ValueError('capture artifacts changed')
    data=inspect_prefix(raw,values,tape)
    if capture['uniform_count']!=len(data['residences'])or capture['event_count']!=len(data['events']):raise ValueError('capture counters differ')
    return data


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ['raw','capture','tape','values','output']:p.add_argument('--'+name,type=Path,required=True)
    args=p.parse_args()
    try:
        if args.output.exists():raise ValueError('refuse overwrite')
        args.output.write_bytes(toml_bytes(extract(args.raw,args.capture,args.tape,args.values)))
    except (ValueError,OSError,KeyError)as error:p.exit(1,str(error)+'\n')
if __name__=='__main__':main()
