#!/usr/bin/env python3
"""Project genuine source calls/events; never read Julia or invent final rows."""
from __future__ import annotations
import argparse,json
from pathlib import Path
import capture_axillary_profile_replay as producer
import extract_mechanisms as mechanisms


def partial_events(rows):
    events=[];branches=[];pending=None
    for row in rows:
        kind=row['record_kind']
        if kind=='bud_event_begin':
            if pending is not None:raise ValueError('nested dispatch')
            pending=dict(begin=row,branches=[])
        elif kind=='branch_created':
            if pending is None or row['parent_axis_id']!=pending['begin']['axis_id']or row['time']!=pending['begin']['time']:raise ValueError('unbound branch')
            b={k:v for k,v in row.items()if k not in ['schema_version','record_kind']}
            b.update(event_index=pending['begin']['event_index'],mechanism=mechanisms.MECHANISMS[row['mechanism_source_code']],lateral_production_index=row['lateral_production_index_zero_based']+1,whorl_slot=row['whorl_slot_one_based'],bearer_test_index=row['bearer_axis_test_index_zero_based']+1)
            pending['branches'].append(b)
        elif kind=='bud_event_end':
            if pending is None or any(row[k]!=pending['begin'][k]for k in ['event_index','axis_id','parent_axis_id','time']):raise ValueError('unbound event end')
            e={k:v for k,v in row.items()if k not in ['schema_version','record_kind']}
            e.update(bud_died=bool(row['death_after_growth']),survived=not bool(row['death_after_growth']),realized=row['realized_after']>row['realized_before'],axis_ended=bool(row['end_unit_after_growth']&1),growth_unit_ended=bool(row['end_unit_after_growth']&2))
            if row['growth_unit_index_zero_based']>=0:
                e.update(growth_unit_index=row['growth_unit_index_zero_based']+1,cycle_index=row['cycle_index_zero_based']+1,cycle_ended=bool(row['intrinsic_cycle_ended']))
                if row['main_test_created']:e['growth_unit_test_index']=row['main_growth_unit_test_index_zero_based']+1
            for name,codes in [('immediate',{1}),('delayed',{2,3}),('cycle_delayed',{6}),('traumatic',{4})]:e[name+'_branch_count']=sum(b['mechanism_source_code']in codes for b in pending['branches'])
            events.append(e);branches.extend(pending['branches']);pending=None
    return events,branches,pending


def extract(raw_path:Path,capture_path:Path,tape_path:Path,values_path:Path)->dict:
    raw=raw_path.read_bytes();cap=json.loads(capture_path.read_text());legacy=producer.core.legacy
    for key,wanted in [('oracle',producer.ORACLE),('source_tree_sha256',producer.core.SOURCE_TREE_SHA256),('image_sha256',legacy.IMAGE),('operation','replay'),('termsignal',0),('harness_exitcode',0),('prefix_validated',True),('topology_simplification',0),('geometry_simplification',0)]:
        if cap.get(key)!=wanted:raise ValueError('capture contract differs '+key)
    if cap['axillary_extension']!=producer.provenance()or cap['producer_sha256']!=legacy.digest(Path(producer.__file__).read_bytes()):raise ValueError('new observer identity differs')
    if cap['raw_sha256']!=legacy.digest(raw)or cap['uniform_tape_sha256']!=legacy.digest(tape_path.read_bytes()):raise ValueError('retained raw/tape changed')
    values=producer.capacity.chunked(values_path,producer.capacity._original_record);tape=producer.tape_rows(tape_path)
    rows=[json.loads(line)for line in raw.splitlines()if line.strip()];producer.validate_rows(rows,values,tape)
    terminal=next(r for r in rows if r['record_kind']=='endpoint_terminal')
    calls=[];draw=None
    for row in rows:
        if row['record_kind']in ['residence_draw','axillary_draw']:draw=row
        elif row['record_kind']in ['residence_end','axillary_end']:
            if draw is None:raise ValueError('missing source draw')
            call={k:v for k,v in row.items()if k not in ['schema_version','record_kind']}
            kind='residence'if row['record_kind']=='residence_end'else'axillary_bernoulli'
            call.update(call_kind=kind,call_index=draw['call_index'],trial_index=draw['trial_index'],uniform_value=draw['value'],phase=('initial_nondifferentiation'if row['role_code']==4 else'vigor_transition_residence')if kind=='residence'else'axillary_slot')
            calls.append(call);draw=None
    if len(calls)!=len(tape):raise ValueError('call/tape count differs')
    data=dict(schema_version=1,requested_stage=cap['requested_stage'],seed=cap['seed'],calls=calls,residences=[c for c in calls if c['call_kind']=='residence'],axillary_calls=[c for c in calls if c['call_kind']=='axillary_bernoulli'])
    completed=terminal['stop_kind']=='stage_complete';data['profile_completed']=completed
    t={k:v for k,v in terminal.items()if k not in ['schema_version','record_kind']};t.update(requested_stage_completed=completed,process_exitcode=cap['process_exitcode'],harness_exitcode=0)
    if completed:
        if cap['process_exitcode']!=1 or not cap['profile_completed']:raise ValueError('source completion differs')
        selected=[r for r in rows if r['record_kind']in mechanisms.KINDS];projected=b''.join((json.dumps(r,sort_keys=True,separators=(',',':'))+'\n').encode()for r in selected)
        adapter=dict(schema_version=1,oracle='native_cpp_instrumented_source',stage=cap['requested_stage'],seed=cap['seed'],geometry=False,parameter_sha256=cap['parameter_sha256'],source_raw_sha256=legacy.digest(raw),runs=[dict(sha256=legacy.digest(projected),harness_exit_status=0,gaspp_exit_status=1,sanitizer_status='not_run',record_count=len(selected))])
        common=mechanisms.extract(projected,json.dumps(adapter).encode(),input_kind='unclassified');data.update(events=common['events'],branches=common['branches'],manifest=common['manifest'],axes=[r for r in rows if r['record_kind']=='axis_snapshot']);projection_sha=legacy.digest(projected)
    else:
        wanted={'unsupported_random':88,'uniform_budget':89,'event_budget':89}.get(terminal['stop_kind'])
        if cap['process_exitcode']!=wanted or cap['profile_completed']:raise ValueError('bounded stop differs')
        events,branches,pending=partial_events(rows);data.update(events=events,branches=branches)
        if pending is not None:data['pending_event']=pending['begin'];t['pending_event_index']=pending['begin']['event_index']
        begins=[r for r in rows if r['record_kind']in ['negative_binomial_begin','axillary_begin']]
        if len(begins)>len(calls):data['pending_call']=begins[-1]
        t['event_count']=len(events);projection_sha='not_applicable_incomplete_source'
    if cap['uniform_count']!=len(calls)or cap['event_count']!=len(data['events']):raise ValueError('capture counters differ')
    data['terminal']=t
    data['provenance']=dict(expected_data_origin=producer.ORACLE,input_sha256=cap['parameter_sha256'],uniform_tape_sha256=legacy.digest(tape_path.read_bytes()),raw_sha256=legacy.digest(raw),capture_manifest_sha256=legacy.digest(capture_path.read_bytes()),extractor_sha256=legacy.digest(Path(__file__).read_bytes()),mechanism_extractor_sha256=legacy.digest(Path(mechanisms.__file__).read_bytes()),mechanism_projected_stream_sha256=projection_sha,scope='RETARDE1 mechanism2 LP1 Float32(.4) axillary calls and endpoint residences; actual source contexts')
    return data


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ['raw','capture','tape','values','output']:p.add_argument('--'+name,type=Path,required=True)
    args=p.parse_args()
    try:
        if args.output.exists():raise ValueError('refuse overwrite')
        args.output.write_bytes(mechanisms.toml_bytes(extract(args.raw,args.capture,args.tape,args.values)))
    except(ValueError,OSError,KeyError)as error:p.exit(1,str(error)+'\n')
if __name__=='__main__':main()
