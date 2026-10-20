#!/usr/bin/env python3
"""Authenticate/publish a bounded tape-exhaustion prefix, never a completed plant.

The capture driver intentionally rejects process86. This separate offline audit
retains that failure and qualifies ONLY the fully observed prefix, after an
identical strict C++ replay. It reads no Julia result or prior expectations.
"""
from __future__ import annotations
import argparse,json,math,shutil,struct
from pathlib import Path
import capture_negative_endpoint_replay as producer
from extract_mechanisms import toml_bytes,MECHANISMS
legacy=producer.legacy
HERE=Path(__file__).resolve().parent


def inspect_prefix(raw: bytes,values: list[float],tape: list[dict]) -> dict:
    rows=[json.loads(line) for line in raw.splitlines() if line.strip()]
    if not rows or any(r.get('schema_version')!=1 for r in rows):raise ValueError('invalid raw schema')
    if any(any(isinstance(v,float) and not math.isfinite(v) for v in r.values()) for r in rows):raise ValueError('nonfinite raw value')
    if rows[-1]!={'schema_version':1,'record_kind':'endpoint_replay_error','reason':'tape_exhausted'}:raise ValueError('not the explicit tape bound')
    if len(values)!=64 or len(tape)!=64:raise ValueError('prescribed budget must be64')
    active=None;residences=[];events=[];branches=[];pending=None;last_event=0
    for row in rows[:-1]:
        kind=row['record_kind']
        if kind=='negative_binomial_begin':
            if active is not None:raise ValueError('nested negative law')
            active=dict(begin=row)
        elif kind=='residence_draw':
            if active is None or 'draw' in active:raise ValueError('draw without begin')
            i=len(residences); projected={k:row[k] for k in producer.COLUMNS}
            if i>=64 or projected!=tape[i] or row['draw_index']!=i+1 or row['value']!=values[i]:raise ValueError('context/value replay mismatch')
            active['draw']=row
        elif kind=='residence_end':
            if active is None or 'draw' not in active:raise ValueError('end without draw')
            draw=active['draw']; begin=active['begin']
            fields=['event_index','axis_id','time','gu_index_zero_based','cycle_index_zero_based','test_cursor_zero_based','role_code','query_reference_age','current_reference_age','birth_time','law_code','n','p','d']
            if any(row[k]!=draw[k] or row[k]!=begin[k] for k in fields):raise ValueError('residence binding differs')
            if row['result']!=0 or row['uniform_count']!=1 or row['cumulative_uniform_count']!=len(residences)+1 or row['uniform_float']!=struct.unpack('f',struct.pack('f',draw['value']))[0]:raise ValueError('endpoint result differs')
            res={k:v for k,v in row.items() if k not in ('schema_version','record_kind')}
            res.update(trial_index=draw['trial_index'],uniform_value=draw['value'],phase='initial_nondifferentiation' if row['role_code']==4 else 'vigor_transition_residence')
            residences.append(res);active=None
        elif kind=='bud_event_begin':
            if pending is not None or row['event_index']!=last_event+1:raise ValueError('event sequence not contiguous')
            pending=dict(begin=row,branches=[]);last_event=row['event_index']
        elif kind=='branch_created':
            if pending is None or row['time']!=pending['begin']['time'] or row['parent_axis_id']!=pending['begin']['axis_id']:raise ValueError('unbound child')
            branch={k:v for k,v in row.items() if k not in ('schema_version','record_kind')}
            branch.update(event_index=last_event,mechanism=MECHANISMS[row['mechanism_source_code']],lateral_production_index=row['lateral_production_index_zero_based']+1,whorl_slot=row['whorl_slot_one_based'],bearer_test_index=row['bearer_axis_test_index_zero_based']+1)
            pending['branches'].append(branch)
        elif kind=='bud_event_end':
            if pending is None or any(row[k]!=pending['begin'][k] for k in ('event_index','time','axis_id','parent_axis_id')):raise ValueError('event end mismatch')
            e={k:v for k,v in row.items() if k not in ('schema_version','record_kind')}
            e.update(bud_died=bool(row['death_after_growth']),survived=not bool(row['death_after_growth']),realized=row['realized_after']>row['realized_before'],axis_ended=bool(row['end_unit_after_growth']&1),growth_unit_ended=bool(row['end_unit_after_growth']&2))
            if row['growth_unit_index_zero_based']>=0:
                e.update(growth_unit_index=row['growth_unit_index_zero_based']+1,cycle_index=row['cycle_index_zero_based']+1,cycle_ended=bool(row['intrinsic_cycle_ended']))
                if row['main_test_created']:e['growth_unit_test_index']=row['main_growth_unit_test_index_zero_based']+1
            for name,codes in [('immediate',{1}),('delayed',{2,3}),('cycle_delayed',{6}),('traumatic',{4})]:e[name+'_branch_count']=sum(b['mechanism_source_code']in codes for b in pending['branches'])
            events.append(e);branches.extend(pending['branches']);pending=None
        elif kind not in ('residence_context','polycycle_observation','constructor_complete'):raise ValueError('unsupported raw record '+kind)
    if len(residences)!=64 or active is None or 'draw'in active or pending is None:raise ValueError('not a complete-prefix plus one untouched pending law')
    if any(active['begin'][k]!=v for k,v in dict(law_code=3,n=-1,p=1,d=0).items()):raise ValueError('pending law differs')
    return dict(residences=residences,events=events,branches=branches,pending_event=pending['begin'],pending_residence=active['begin'],terminal=dict(stop_kind='tape_exhausted',profile_completed=False,requested_stage_completed=False,uniform_count=64,event_count=len(events),pending_event_index=last_event,process_exitcode=86,harness_exitcode=1,qualification='closed_observation_prefix_only'))


def publish(args):
    root=args.build_root.resolve(); build_path=root/'build-manifest.json';build=json.loads(build_path.read_text())
    if build['source_tree_sha256']!=producer.SOURCE_TREE_SHA256 or build['image_sha256']!=legacy.IMAGE:raise ValueError('source/image pin differs')
    for key,path in [('producer_sha256',HERE/'capture_negative_endpoint_replay.py'),('replay_header_sha256',HERE/'negative_endpoint_replay.hpp'),('historical_producer_sha256',HERE/'capture_mechanisms.py'),('historical_header_sha256',HERE/'oracle_trace.hpp'),('helper_producer_sha256',HERE/'capture_replay.py'),('binary_sha256',root/'gaspp-negative-endpoint')]:
        if legacy.digest(path.read_bytes())!=build[key]:raise ValueError('build artifact differs '+key)
    if legacy.source_inventory(root/'src')!=build['observed_source_inventory'] or legacy.tree_hash(legacy.source_inventory(Path(build['source_root'])))!=producer.SOURCE_TREE_SHA256:raise ValueError('source inventory changed')
    parameter=args.input.resolve();input_sha=legacy.digest(parameter.read_bytes())
    if input_sha not in producer.INPUT_SHA256.values():raise ValueError('authentic input pin differs')
    profile=next(k for k,v in producer.INPUT_SHA256.items()if v==input_sha)
    rec=args.record.resolve();rep=args.replay.resolve(); raw=(rec/'raw.jsonl').read_bytes()
    if raw!=(rep/'raw.jsonl').read_bytes():raise ValueError('record/replay raw bytes differ')
    values=producer.record_values(rec/'values.txt');tape=producer.tape_rows(rec/'uniforms.txt')
    if (rec/'uniforms.txt').read_bytes()!=(rep/'uniforms.txt').read_bytes():raise ValueError('tapes differ')
    data=inspect_prefix(raw,values,tape)
    destination=args.output_root.resolve()
    if destination.exists():raise ValueError('destination must be new')
    if any(destination.is_relative_to(p) or p.is_relative_to(destination) for p in (root,rec,rep)):raise ValueError('overlapping source/destination')
    statuses=[]
    for directory,mode in [(rec,'record'),(rep,'replay')]:
        status=json.loads((directory/'process-status.json').read_text())
        if status['process_exitcode']!=86 or status['termsignal']!=0 or status['prefix_validated'] is not False:raise ValueError('capture failure status changed')
        if (directory/'stderr.log').read_bytes()!=b'endpoint replay error: tape_exhausted\n':raise ValueError('unexpected stderr')
        command=status['command']
        if command[-8:]!=['1','1','-S0','-s0','-o/output/unused'][-8:]:
            if command[-5:]!=['1','1','-S0','-s0','-o/output/unused']:raise ValueError('capture stage/flags differ')
        if f'AMAPSIM_ENDPOINT_MODE={mode}'not in command or legacy.IMAGE not in command:raise ValueError('capture mode/image differ')
        statuses.append(status)
    destination.mkdir(parents=True)
    mappings=[(parameter,'input.fpa'),(rec/'values.txt','values.txt'),(rec/'uniforms.txt','uniforms.txt'),(rec/'raw.jsonl','record.jsonl'),(rep/'raw.jsonl','raw.jsonl'),(rec/'process-status.json','record-process-status.json'),(rep/'process-status.json','process-status.json')]
    for source,name in mappings:shutil.copyfile(source,destination/name)
    captures=[]
    for directory,mode,status in zip((rec,rep),('record','replay'),statuses):
        cap={k:build[k] for k in ('oracle','producer_sha256','replay_header_sha256','source_tree_sha256','instrumented_source_tree_sha256','binary_sha256','image_sha256','compiler','platform')}
        cap.update(schema_version=1,operation=mode,profile=profile,parameter_sha256=input_sha,build_manifest_sha256=legacy.digest(build_path.read_bytes()),raw_sha256=legacy.digest(raw),uniform_tape_sha256=legacy.digest((rec/'uniforms.txt').read_bytes()),audit_producer_sha256=legacy.digest(Path(__file__).read_bytes()),process_exitcode=86,termsignal=0,harness_exitcode=1,prefix_audit_status='validated_closed_prefix_before_explicit_tape_exhaustion',profile_completed=False,requested_stage=1,geometry=False,topology_simplification=0,geometry_simplification=0,uniform_count=64,event_count=len(data['events']),pending_event_index=data['terminal']['pending_event_index'],process_status_sha256=legacy.digest((directory/'process-status.json').read_bytes()),stdout_sha256=legacy.digest((directory/'stdout.log').read_bytes()),stderr_sha256=legacy.digest((directory/'stderr.log').read_bytes()))
        name='record-capture-manifest.json'if mode=='record'else'capture-manifest.json';legacy.write_json(destination/name,cap);captures.append(cap)
    expected=dict(schema_version=1,requested_stage=1,seed=1,profile_completed=False,**data)
    expected['provenance']=dict(expected_data_origin='native_cpp_negative_endpoint_profile_source',input_sha256=input_sha,uniform_tape_sha256=legacy.digest((destination/'uniforms.txt').read_bytes()),raw_sha256=legacy.digest(raw),capture_manifest_sha256=legacy.digest((destination/'capture-manifest.json').read_bytes()),record_raw_sha256=legacy.digest(raw),record_capture_manifest_sha256=legacy.digest((destination/'record-capture-manifest.json').read_bytes()),audit_producer_sha256=legacy.digest(Path(__file__).read_bytes()),observation_contract='closed_bud_dispatches_post_growth_before_pruning_overload; no_final_plant')
    (destination/'expected.toml').write_bytes(toml_bytes(expected))
    print(json.dumps(dict(profile=profile,case_root=str(destination),event_count=len(data['events']),uniform_count=64,profile_completed=False)))


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('build-root','input','record','replay','output-root'):p.add_argument('--'+name,type=Path,required=True)
    try:publish(p.parse_args())
    except (ValueError,OSError,KeyError)as error:p.exit(1,str(error)+'\n')
if __name__=='__main__':main()
