"""Independent two-profile retained-data audit; no simulator or Julia process."""
from pathlib import Path
from collections import Counter
import argparse,datetime,hashlib,json,math,sys,tomllib
ROOT=Path('/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl')
ARCHIVE=ROOT.parent/'archive/validation/perf2-compilation-2026-10-21'
EVIDENCE=ROOT/'dev/evidence/perf2-compilation-2026-10-21'
TIME_ATOL=1e-12
FIELDS = {'axes': ['axis_id', 'parent_axis_id', 'nature', 'physiological_age_initial', 'growth_unit_count', 'test_count', 'realized_count'], 'growth_units': ['axis_id', 'gu_index_zero_based', 'physiological_age', 'cycle_count', 'zone_count', 'test_count', 'internode_count'], 'cycles': ['axis_id', 'gu_index_zero_based', 'cycle_index_zero_based', 'zone_count', 'test_count', 'internode_count'], 'zones': ['axis_id', 'gu_index_zero_based', 'cycle_index_zero_based', 'zone_index_zero_based', 'test_count', 'internode_count'], 'tests': ['axis_id', 'gu_index_zero_based', 'cycle_index_zero_based', 'zone_index_zero_based', 'test_index_within_zone_zero_based', 'test_index_within_cycle_zero_based', 'test_index_within_gu_zero_based', 'test_index_within_axis_zero_based', 'internode_count'], 'internodes': ['axis_id', 'gu_index_zero_based', 'cycle_index_zero_based', 'zone_index_zero_based', 'test_index_within_zone_zero_based', 'test_index_within_cycle_zero_based', 'test_index_within_gu_zero_based', 'test_index_within_axis_zero_based', 'internode_index_within_axis_zero_based', 'birth_time', 'physiological_age_inherited_from_growth_unit']}
CHILD = ['birth_time', 'bearer_test_index_zero_based', 'lateral_production_index_zero_based']
BIN_FIELDS = ['axis_id', 'current_reference_age', 'cycle_index_zero_based', 'd', 'event_index', 'growth_unit_test_count_before', 'gu_index_zero_based', 'initialization_cycle_index_zero_based', 'law_code', 'law_kind', 'n', 'p', 'preformation_callsite_code', 'preformation_max_test_count', 'preformation_two_zone', 'query_reference_age', 'result', 'result_before_shift', 'role_code', 'rounded_n', 'test_cursor_zero_based', 'time', 'trial_index', 'uniform_count', 'uniforms_before', 'zero_draw_index']
CAT_FIELDS = ['axis_id', 'bearer_reference_age', 'branching_position_zero_based', 'categorical_callsite_code', 'categorical_previous_family', 'cumulative_probabilities', 'current_reference_age', 'cycle_index_zero_based', 'd', 'direction', 'event_index', 'growth_unit_test_count', 'gu_index_zero_based', 'lateral_production_index', 'law_code', 'law_kind', 'n', 'p', 'probabilities', 'query_reference_age', 'result', 'result_zero_based', 'role_code', 'semantic_result_one_based', 'test_cursor_zero_based', 'time', 'trial_index', 'uniform_count', 'uniforms_before', 'whorl_size', 'whorl_slot', 'zero_draw_index', 'zone_index_zero_based']
CONFIG = {
    'merisier':dict(zero_root='test/fixtures/merisier_stage2_state_replay',index_sha='34c216590dc4ee2ae9e351ca6c65126e6fcbad71fba2e78e91a0ace2a27aa860',index_key='state_reference_index_sha256',native='test/fixtures/categorical_profile_replay/merisier_stage2/expected.toml',native_sha='74de34af88fa3b0d27a0e952a687eda44fac875cabdaf9c6b9297a7c1d71b10d',physical='test/fixtures/merisier_stage2_state_replay/final-expected.toml',physical_sha='3cbb29e7bf1b0cbe643f49f5aa959400eda9d649994b560718708be5fdd4523a',uniforms=229,events=123,zeros=108,binomial=53,categorical=55,lp_counts={'1':55},physical_rows=401,roles={4,5,6,7},uniform_capacity=256,helper_key='state_replay_helper_sha256',helper_path='dev/merisier_stage2_state_replay.jl'),
    'rauh':dict(zero_root='test/fixtures/rauh_lp23_zero_replay',index_sha='636f1d9de9d1d1a7e14ba0d126f439a8741d2ee30ede8f85ba0e659c14201a66',index_key='lp23_reference_index_sha256',native='test/fixtures/rauh_stage2_extended_profile_replay/rauh_stage2/expected.toml',native_sha='3eb593d25134335175ece4394fd8272378182d95778c79abb36ac4fe8c957b3c',physical='test/fixtures/rauh_final_mtg_replay/expected.toml',physical_sha='446bf954adedece04b918f27c99f30928617a0d5b3cfbd11541ef702735a170f',uniforms=414,events=219,zeros=308,binomial=80,categorical=228,lp_counts={'1':100,'2':53,'3':75},physical_rows=773,roles={4,5,8},uniform_capacity=512,helper_key='lp23_helper_sha256',helper_path='dev/rauh_lp23_zero_replay.jl'),
}

def sha(path):return hashlib.sha256(Path(path).read_bytes()).hexdigest()
def read(path):return tomllib.loads(Path(path).read_text())

def audit(profile,report_path,output):
    cfg=CONFIG[profile]
    if not report_path.exists():raise SystemExit('Report not available; no polling or simulation performed')
    root=ROOT/cfg['zero_root'];index=read(root/'index.toml')
    assert sha(root/'index.toml')==cfg['index_sha']
    pins={str(root/'index.toml'):cfg['index_sha']}
    for section,base in [('artifacts',root),('dependencies',ROOT),('tools',ROOT)]:
        for label,reference in index[section].items():
            path=base/reference['path'];digest=sha(path)
            assert digest==reference['sha256'],(section,label)
            pins[str(path)]=digest
    for key in ('native','physical'):
        path=ROOT/cfg[key];assert sha(path)==cfg[key+'_sha'];pins[str(path)]=sha(path)
    native,physical,zeros,actual=read(ROOT/cfg['native']),read(ROOT/cfg['physical']),read(root/'zero-draws.toml'),read(report_path)
    assert actual[cfg['index_key']]==cfg['index_sha'] and actual['compare_lp23']is True
    assert len(native['calls'])==cfg['uniforms'] and len(native['events'])==cfg['events'] and len(zeros['zero_draws'])==cfg['zeros']
    assert sum(len(physical[group])for group in FIELDS)==cfg['physical_rows']
    stats=Counter();deltas=[];mismatches=[]
    def equal(got,wanted,path,key):
        stats['scalar_comparisons']+=1
        if type(got)in(int,float)and type(wanted)in(int,float):
            assert math.isfinite(got)and math.isfinite(wanted),path
            if key in ('time','birth_time'):
                delta=abs(got-wanted);deltas.append(delta);stats['time_comparisons']+=1
                if delta>TIME_ATOL:mismatches.append(dict(path=path,actual=got,expected=wanted,absolute_delta=delta))
            elif got!=wanted:mismatches.append(dict(path=path,actual=got,expected=wanted))
        elif isinstance(got,list)and isinstance(wanted,list):
            if len(got)!=len(wanted):mismatches.append(dict(path=path,reason='length',actual=len(got),expected=len(wanted)))
            for i,(left,right)in enumerate(zip(got,wanted)):equal(left,right,f'{path}[{i}]',key)
        elif got!=wanted:mismatches.append(dict(path=path,actual=got,expected=wanted))

    observed=actual.get('zero_draw_observations',[]);assert len(observed)<=cfg['zeros']
    zero_counts=Counter();lp_counts=Counter()
    for i,(got,wanted)in enumerate(zip(observed,zeros['zero_draws']),1):
        fields=BIN_FIELDS if wanted['role_code']==8 else CAT_FIELDS
        assert set(got)==set(fields),(i,set(got)^set(fields))
        assert got['zero_draw_index']==i and got['uniform_count']==0
        for key in fields:equal(got[key],wanted[key],f'zero[{i}].{key}',key)
        zero_counts[wanted['law_kind']]+=1
        if wanted['role_code']==7:lp_counts[str(wanted['lateral_production_index'])]+=1
    for kind,fields in [('binomial_deterministic',BIN_FIELDS),('categorical_deterministic',CAT_FIELDS)]:
        assert actual[kind+'_compared_fields']==(fields if zero_counts[kind] else[])
    assert len(observed)==actual['matched_zero_draw_prefix']
    assert zero_counts['binomial_deterministic']==actual['matched_zero_draw_binomial_prefix']
    assert zero_counts['categorical_deterministic']==actual['matched_zero_draw_categorical_prefix']
    uncompared=actual.get('uncompared_zero_draw_observations',[])
    assert len(uncompared)==actual['uncompared_zero_draw_count']

    calls,draws=actual['calls'],actual['draws'];assert len(calls)<=len(draws)<=cfg['uniforms']
    roles=Counter();omitted={};call_fields=Counter();draw_fields=Counter()
    for i,(got,wanted)in enumerate(zip(calls,native['calls']),1):
        assert got['call_index']==wanted['call_index']==i and got['role_code']in cfg['roles']
        roles[str(got['role_code'])]+=1
        for field,value in got.items():
            assert field in wanted,(i,field)
            equal(value,wanted[field],f'call[{i}].{field}',field);call_fields[field]+=1
        omitted.setdefault(str(got['role_code']),set()).update(set(wanted)-set(got))
    for i,(draw,wanted)in enumerate(zip(draws,native['calls']),1):
        for field,value in draw.items():
            source_field='uniform_value'if field=='value'else field
            assert source_field in wanted,(i,field)
            equal(value,wanted[source_field],f'draw[{i}].{field}',field);draw_fields[field]+=1
            if i<=len(calls):equal(value,calls[i-1][source_field],f'draw_to_call[{i}].{field}',field)
    assert len(calls)==actual['matched_call_prefix']
    assert len(draws)==actual['matched_draw_prefix']==actual['consumed_uniform_count']
    assert actual['provided_uniform_count']==cfg['uniforms']
    for group,admitted in [('residences',{4,5}),('axillary_calls',{6}),('categorical_calls',{7}),('binomial_calls',{8})]:
        selected=[row for row in calls if row['role_code']in admitted]
        if group in actual:assert actual[group]==selected
        else:assert not selected

    final_receipt=dict(status='not_reached',actual_record_count=0,native_record_count=cfg['physical_rows'])
    if 'final_state'in actual:
        final=actual['final_state'];assert final['compared_fields']==FIELDS and final['additional_child_axis_fields']==CHILD
        sections={};field_counts={};extra={};missing={}
        for group,fields in FIELDS.items():
            keys=[key for key in fields if key in ('axis_id','gu_index_zero_based','cycle_index_zero_based','zone_index_zero_based','test_index_within_zone_zero_based')]
            got={tuple(row[k]for k in keys):row for row in final['actual'][group]};wanted={tuple(row[k]for k in keys):row for row in physical[group]}
            assert len(wanted)==len(physical[group]),('invalid native duplicates',group)
            if len(got)!=len(final['actual'][group]):mismatches.append(dict(path=group,reason='duplicate actual identity'))
            extra[group]=sorted(set(got)-set(wanted));missing[group]=sorted(set(wanted)-set(got))
            if extra[group]or missing[group]:mismatches.append(dict(path=group,reason='physical identity sets differ',extra=extra[group],missing=missing[group]))
            before=stats['scalar_comparisons']
            for identity in sorted(set(got)&set(wanted)):
                expected=wanted[identity];selected=fields+(CHILD if group=='axes'and expected['parent_axis_id']!=0 else[])
                if set(got[identity])!=set(selected):mismatches.append(dict(path=f'{group}{identity}',reason='actual field set differs',extra=sorted(set(got[identity])-set(selected)),missing=sorted(set(selected)-set(got[identity]))))
                for field in selected:
                    if field in got[identity]:equal(got[identity][field],expected[field],f'{group}{identity}.{field}',field)
            sections[group]=len(final['actual'][group]);field_counts[group]=stats['scalar_comparisons']-before
        if final['status']=='final_mtg_shared_state_matched':assert sections==final['matched_counts'] and sum(sections.values())==cfg['physical_rows']
        final_receipt=dict(status=final['status'],actual_record_count=sum(sections.values()),native_record_count=cfg['physical_rows'],sections=sections,scalar_field_counts=field_counts,compared_fields=FIELDS,additional_child_axis_fields=CHILD,missing_identities=missing,extra_identities=extra,source_only_fields_not_compared=final['additional_cpp_fields_not_compared'],julia_representation_excluded=final['excluded_julia_representation'])

    complete=actual.get('requested_stage_completed')is True
    assert actual['requested_stage']==2 and actual['completed']is False and actual['global_parity_claim']is False
    assert 0<=actual['matched_event_prefix']<=cfg['events']
    if complete:
        assert(actual['status'],actual['stop_kind'])==('bounded_stage_matched','requested_stage_reached')
        assert len(observed)==cfg['zeros'] and zero_counts=={'binomial_deterministic':cfg['binomial'],'categorical_deterministic':cfg['categorical']}and lp_counts==cfg['lp_counts']
        assert len(calls)==len(draws)==cfg['uniforms'] and actual['matched_event_prefix']==actual['processed_event_count']==cfg['events']
        assert actual['uncompared_zero_draw_count']==0 and final_receipt['status']=='final_mtg_shared_state_matched'
    helper_hashes={}
    for key,path in [('observation_helper_sha256','dev/residence_profile_replay.jl'),('zero_draw_helper_sha256','dev/rauh_stage2_state_replay.jl'),(cfg['helper_key'],cfg['helper_path'])]:
        helper_hashes[path]=sha(ROOT/path);assert actual[key]==helper_hashes[path]
    status='independent_retained_data_mismatch'if mismatches else'passed_independent_retained_data_comparison'if complete else'matched_retained_prefix_audited'
    receipt=dict(schema_version=1,status=status,profile=profile,audit_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),report=dict(path=str(report_path),sha256=sha(report_path),status=actual['status'],stop_kind=actual['stop_kind'],requested_stage_completed=complete,completed=False,global_parity_claim=False),reference_index_sha256=cfg['index_sha'],authenticated_reference_file_sha256=pins,
        zero_draw_comparison=dict(native_count=cfg['zeros'],matched_actual_count=len(observed),counts=dict(zero_counts),categorical_by_lateral_production=dict(lp_counts),compared_fields={'binomial_deterministic':BIN_FIELDS,'categorical_deterministic':CAT_FIELDS},uncompared_callback_count=len(uncompared),uniform_count_per_record=0,native_source_order_preserved=True,cpp_unshared_fields={kind:actual[kind+'_uncompared_cpp_fields']for kind in ('binomial_deterministic','categorical_deterministic')}),
        uniform_comparison=dict(native_count=cfg['uniforms'],closed_actual_call_count=len(calls),actual_draw_count=len(draws),role_counts=dict(roles),call_order_exact=not any(row['path'].startswith('call[')for row in mismatches),retained_call_field_counts=dict(call_fields),retained_draw_field_counts=dict(draw_fields),omitted_native_call_fields_by_role={key:sorted(values)for key,values in omitted.items()}),physical_comparison=final_receipt,
        event_comparison=dict(native_event_count=cfg['events'],report_matched_event_prefix=actual['matched_event_prefix'],report_processed_event_count=actual['processed_event_count'],native_growth_events=native['growth_event_count'],native_pruning_events=native['pruning_event_count'],independent_python_actual_event_field_reinspection=False,reason='Actual event/branch rows are not retained separately. The Kaimon report attests the streaming comparison; Python checks retained counters against native reference only.',declared_streaming_event_fields=actual['compared_event_fields'],declared_streaming_branch_fields=actual['compared_branch_fields']),
        numeric_contract=dict(time_atol=TIME_ATOL,time_rtol=0,maximum_absolute_time_delta=max(deltas,default=0),all_other_shared_values_exact=True),scope=dict(requested_stage=2,uniform_capacity=cfg['uniform_capacity'],event_capacity=512,requested_stage_completed=complete,generic_completed_flag=False,global_parity_claim=False,qualification='Only this profile/stage2 prescribed-uniform retained shared trajectory is audited; no other seeds, later stages, global AMAPsim or geometry equivalence.'),declared_first_mismatch=actual.get('first_mismatch',{}),statistics=dict(stats),helper_sha256=helper_hashes,mismatches=mismatches,
        method=dict(command=[sys.executable,str(Path(__file__)),'--profile',profile,'--report',str(report_path),'--output',str(output)],script_sha256=sha(Path(__file__)),execution='Python stdlib only; no Julia, simulator, capture, source/test/reference edits',selection='Hard-coded physical and zero-draw fields; report declarations checked; every retained actual call/draw field compared to native source; composite physical identities'))
    assert not output.exists(),'refuse receipt overwrite'
    assert output.resolve().is_relative_to(ARCHIVE.resolve()),'receipt must remain in external archive'
    output.write_text(json.dumps(receipt,indent=2,sort_keys=True)+'\n')
    print(json.dumps(dict(profile=profile,status=status,path=str(output),sha256=sha(output),zero_rows=len(observed),calls=len(calls),physical_rows=final_receipt['actual_record_count'],event_count_only=actual['matched_event_prefix'],maximum_time_delta=max(deltas,default=0),statistics=dict(stats)),indent=2))
    return 1 if mismatches else 0

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--profile',choices=tuple(CONFIG),required=True)
    parser.add_argument('--report',type=Path)
    parser.add_argument('--output',type=Path)
    args=parser.parse_args()
    report=args.report or EVIDENCE/(args.profile+'-report.toml')
    output=args.output or ARCHIVE/(args.profile+'-final-comparison-audit.json')
    return audit(args.profile,report,output)
if __name__=='__main__':raise SystemExit(main())
