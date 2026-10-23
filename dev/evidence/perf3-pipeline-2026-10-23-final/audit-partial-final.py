#!/usr/bin/env python3
"""Independently audit partial PERF-3 artifacts; no Julia is started.

Passing this audit certifies consistency of incomplete evidence only, never the
requested two-profile 78-frame qualification.
"""
from pathlib import Path
import importlib.util,json,math,statistics
HERE=Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location('common',HERE/'audit-pipeline.py')
C=importlib.util.module_from_spec(spec);spec.loader.exec_module(C)

def main():
    a=C.Audit(); report=C.load(HERE/'final/pipeline.toml');baseline=C.load(HERE/'full/pipeline.toml')
    rows=report['frames'];warm=[r for r in rows if r['trajectory']>0];positive=[r for r in warm if r['horizon']>0]
    a.require(report['status']=='failed' and report['error']=='pipeline soft budget exhausted before frame','honest soft-deadline failure checkpoint')
    a.require(report['opt_level']==2 and report['inline_enabled']==1,'ordinary O2 inlining')
    a.require(report['thread_id']==report['threads']==1,'single-threaded main-thread graphics child')
    a.require(report['seed']==1 and report['geometry_seed']==0,'fixed architecture and reference geometry seeds')
    a.require(report['profile_order']==['rauh','merisier'] and report['targets']==list(C.HORIZONS),'original two-profile grid retained')
    a.require(report['warm_cycles_per_profile']==2,'original two-warm-cycle protocol retained')
    expected=[('rauh',cycle,h) for cycle in (0,1) for h in C.HORIZONS]+[('rauh',2,h) for h in C.HORIZONS[:10]]
    a.require([(r['profile'],r['trajectory'],r['horizon']) for r in rows]==expected,'exact accepted partial grid:13+13+10 Rauh frames')
    a.require(len(rows)==36 and len(warm)==23 and len(positive)==21,'36total/23warm/21positive counts')
    a.require(set(report['profiles'])=={'rauh'} and 'controls' not in report,'no Merisier or controls completion fabricated')
    before,after=report['source_sha256_before'],report['source_sha256_after']
    a.require(len(before)==11 and before==after and report['source_files_unchanged'] is True,'eleven source/input guards stable in final run')
    for path,digest in before.items():a.digest(digest,'source guard '+path);a.require(C.sha(path)==digest,'current guarded source '+path)
    frozen_path=next(p for p in before if p.endswith('frozen-inputs.bin.toml'))
    frozen_receipt=C.load(frozen_path);frozen={(r['profile'],r['horizon']):r for r in frozen_receipt['snapshots']}
    a.require(len(frozen)==26 and set(frozen)=={(p,h) for p in C.PROFILES for h in C.HORIZONS},'26 frozen scientific fixtures bound')
    oracle=report['oracle']
    a.require(oracle['frame_check_count']==36 and oracle['live_check_count']==39,'36frame+39live checks including3resets')
    a.require(oracle['independent_reference_reconstructions']==oracle['independent_runtime_checkpoints']==13,'13 actual independent mesh/runtime checkpoints')
    a.require(oracle['frozen_scene_count']==26 and oracle['prior_exact_pair_count']==104,'frozen/prior full-RNG qualification sizes')
    a.require(oracle['reference_cache_contains_scenes'] is False and oracle['independent_runtime_controllers']==0,'reference cache numerical only and controllers closed')
    a.require(oracle['frozen_metadata_sha256']==C.sha(frozen_path),'frozen receipt digest bound by oracle')
    frozen_binary=frozen_path[:-5];a.require(oracle['frozen_inputs_sha256']==C.sha(frozen_binary),'frozen binary digest bound by oracle')
    prior_path=next(p for p in before if p.endswith('comparison.toml'));a.require(oracle['preceding_comparison_sha256']==C.sha(prior_path),'preceding104-pair receipt bound')
    seen_live={};seen_mesh={}
    for r in rows:
        key=(r['profile'],r['horizon']);label=f'{key} cycle{r["trajectory"]}';w=r['trajectory']>0
        a.require(r['frame_index']==C.HORIZONS.index(r['horizon']),label+': frame index')
        a.require(r['retained_frames']==min(r['frame_index']+1,2) and r['retained_metric_records']==r['frame_index']+1,label+': bounded visible histories')
        for phase in C.CORE_PHASES:a.metric(r['core_phases'][phase],label+': '+phase,warm=w)
        for phase in C.OUTER_PHASES:a.metric(r[phase],label+': '+phase,warm=w)
        a.metric(r['validation_outside_frame_timers'],label+': separate validation timer')
        a.require(r['frame_pipeline_elapsed_seconds']>0,label+': finite positive frame wall')
        state=r['exact_live_state'];C.live(a,state,key,frozen)
        a.require(state['historical_raw_runtime_repr_observed'] is False and 'historical_raw_runtime_repr_matches' not in state,label+': redundant raw print explicitly unobserved')
        stable=tuple(state[k] for k in ('canonical_runtime_sha256','frozen_source_attributes_sha256','architecture_rng_serialized_hex','simulation_step'))
        a.require(key not in seen_live or seen_live[key]==stable,label+': repeated full runtime/source/RNG/step equal');seen_live[key]=stable
        g=r['exact_display_buffers'];a.require(g['status']=='exact_frame_match' and (g['profile'],g['horizon'])==key,label+': accepted exact geometry')
        C.rng(a,g,'reference_geometry_rng_',label+': full reference geometry RNG')
        a.digest(g['mesh_sha256'],label+': mesh digest')
        a.require(g['actual_capture_geometry_rng_directly_observed'] is False,label+': internal capture RNG limitation explicit')
        a.require(g['first_reference_for_horizon'] is (r['trajectory']==0),label+': reference cache reuse')
        a.require((r['node_count'],r['mesh_vertices'],r['mesh_faces'])==(g['node_count'],g['vertex_count'],g['triangle_count']),label+': mesh shape')
        stable=(g['mesh_sha256'],g['node_count'],g['vertex_count'],g['triangle_count'],g['reference_geometry_rng_serialized_hex'])
        a.require(key not in seen_mesh or seen_mesh[key]==stable,label+': repeated vertices/faces/owners/reference RNG equal');seen_mesh[key]=stable
    a.require(len(seen_live)==len(seen_mesh)==13,'13unique Rauh horizon states actually covered')
    baseline_rows=baseline['frames'];a.require([(r['profile'],r['trajectory'],r['horizon']) for r in baseline_rows]==[('rauh',0,h) for h in C.HORIZONS],'baseline13 accepted Rauh frames')
    a.require(baseline['status']=='failed' and 'evicted display buffers' in baseline['error'],'baseline failure remains a failed memory gate')
    for r in baseline_rows:
        key=(r['profile'],r['horizon']);s=r['exact_live_state'];C.live(a,s,key,frozen)
        stable=tuple(s[k] for k in ('canonical_runtime_sha256','frozen_source_attributes_sha256','architecture_rng_serialized_hex','simulation_step'))
        a.require(stable==seen_live[key],f'{key}: pre/post correction full state/RNG equal')
        g=r['exact_display_buffers'];stable=(g['mesh_sha256'],g['node_count'],g['vertex_count'],g['triangle_count'],g['reference_geometry_rng_serialized_hex'])
        a.require(stable==seen_mesh[key],f'{key}: pre/post geometry and reference RNG equal')
    info=report['profiles']['rauh'];cycles=info['cycles'];a.require([c['cycle'] for c in cycles]==[0,1],'exactly two completed strict memory cycles')
    a.require(info['frame_capacity']==2 and info['metric_capacity']==16,'controller memory capacities unchanged')
    for c in cycles:
        label=f'cycle{c["cycle"]}';C.memory(a,c['memory_after_cycle'],label,controller=True);C.live(a,c['initial_live_guard'],('rauh',0.),frozen)
        a.require(c['initial_live_guard']['canonical_runtime_sha256']==seen_live[('rauh',0.)][0],label+': exact reset runtime')
        lifetimes=c['buffer_lifetimes_after_gc'];a.require([(r['frame_index'],r['horizon']) for r in lifetimes]==list(enumerate(C.HORIZONS)),label+': thirteen lifetime observations')
        for index,r in enumerate(lifetimes):
            retired=index<11;a.require(r['retired'] is retired,label+f': retired{index}')
            a.require(r['vertices_mutable'] is True and r['owners_mutable'] is True,label+f': mutable weak targets{index}')
            if retired:a.require(r['vertices_retained'] is False and r['owners_retained'] is False,label+f': pair{index} collected')
        a.require(c['evicted_buffer_pairs_collected']==11 and c['retained_retired_vertex_vectors']==c['retained_retired_owner_vectors']==0,label+': all11 retired pairs collected')
        a.require(c['previous_live_scene_collected'] is True,label+': prior live source scene collectible')
    a.require([c['plot_count'] for c in cycles]==[1,1],'one persistent plot across two complete cycles')
    a.require('lifetimes_after_close' not in info and 'figure_replacement' not in info and 'closed_controller_scene_screen_collected' not in info,'main-profile delayed-GC Figure gates honestly not reached')
    a.require('diagnostic_png_outside_timers' not in info,'no final PNG claimed from interrupted profile')
    for field in ('controller_closed','listeners_disconnected','screen_destroyed','render_resources_released','unrelated_screen_registries_preserved'):a.require(info['cleanup'][field] is True,'finally native cleanup '+field)
    a.require(info['cleanup']['screens_after']==info['screens_before']==0,'finally screen registries restored')
    selected=positive;summary=report['warm_positive_horizon_summaries']['rauh']
    for p in C.CORE_PHASES:C.compare_summary(a,summary[p],[r['core_phases'][p] for r in selected],'partial summary '+p)
    for p in C.OUTER_PHASES:C.compare_summary(a,summary[p],[r[p] for r in selected],'partial summary '+p)
    values=[r['frame_pipeline_elapsed_seconds'] for r in selected];a.require(summary['frame_pipeline_elapsed_seconds']==dict(samples=21,median=statistics.median(values),min=min(values),max=max(values),p95_nearest_rank=sorted(values)[math.ceil(.95*len(values))-1]),'recomputed21sample total wall summary')
    figure=C.load(HERE/'figure-probe/figure-probe.toml');a.require(figure['status']=='passed_replacement_collection' and figure['opt_level']==0 and figure['threads']==1,'separate O0 Figure probe passed')
    a.require(figure['replacement_current_figure_preserved'] is True,'unrelated replacement Figure preserved')
    a.require([r['profile'] for r in figure['rows']]==['rauh','merisier'],'both bounded Figure cases')
    for i,r in enumerate(figure['rows']):
        b=r['after_close_current'];z=r['after_next_viewer' if i==0 else 'after_next_figure'];label=r['profile']+' Figure'
        a.require(all(r['cleanup'].values()) and len(r['cleanup'])==7,label+': seven native cleanup gates')
        a.require(all(b[k] is True for k in ('controller_collected','source_scene_collected','current_figure_is_closed_figure')),label+': live model released while latest Figure current')
        a.require(b['figure_collected'] is False and b['screen_collected'] is False,label+': latest Figure/Screen retained objects')
        a.require(all(z[k] is True for k in ('controller_collected','source_scene_collected','figure_collected','screen_collected')),label+': prior objects collect after replacement')
        a.require(z['current_figure_is_closed_figure'] is False and b['screen_registry_count']==z['screen_registry_count']==0,label+': no registry accumulation')
    history=C.load(HERE/'history-probe/history-probe.toml');a.require(history['length']==2 and history['retained_indices']==[7,8,11,12],'pre-fix hidden history retention reproduced')
    a.require([r['index'] for r in history['rows'] if r['owners_retained'] or r['vertices_retained']]==[7,8,11,12],'history weak-ref rows match retained indices')
    smoke=C.load(HERE/'correction-smoke/correction-smoke.toml');a.require(smoke['status']=='running','killed correction smoke never promoted complete')
    a.require([r['capacity'] for r in smoke['histories']]==[1,2,4,16],'four corrected synthetic capacities reached')
    for r in smoke['histories']:
        expected=list(range(max(0,13-r['capacity']),13));a.require(r['exact_order_and_identity'] is True and r['length']==len(expected) and r['retained_indices']==expected,f'corrected capacity{r["capacity"]}: exact retained order and identity')
    a.require(len(smoke['observer_equivalence'])==1,'exactly one observer equivalence row')
    row=smoke['observer_equivalence'][0];a.require(row['profile']=='rauh' and row['horizon']==0 and row['exact_source_parameters_rng_step_projection'] is True and row['full_canonical_runtime_unchanged'] is True,'partial Rauh0 observer equivalence only')
    names=('figure-probe','full','history-probe','correction-smoke','final');receipts={name:C.process_receipt(HERE/name/'close-result.json') for name in names}
    expected_exits={'figure-probe':(0,0,False),'full':(1,0,False),'history-probe':(0,0,False),'correction-smoke':(0,9,True),'final':(0,9,True)}
    for name,r in receipts.items():a.require(r['running'] is False and (r['exitcode'],r['termsignal'],r['timed_out'])==expected_exits[name],name+': actual exit/signal/timeout disposition')
    total=sum(r['elapsed_seconds'] for r in receipts.values());a.require(abs(total-595.265820041)<1e-8 and total<600,'allfive actual child clocks total595.265820041under600')
    snapshots={name:json.loads((HERE/name/'source-before.json').read_text()) for name in names}
    timeline=[]
    expected_changes=[{'pipeline-controls.jl','validate_pipeline.jl'},set(),{'engine.jl','pipeline-oracle.jl'},set()]
    for i,(old,new) in enumerate(zip(names,names[1:])):
        x,y=snapshots[old]['guard_sha256'],snapshots[new]['guard_sha256'];common=set(x)&set(y);changed=sorted(p for p in common if x[p]!=y[p]);a.require({Path(p).name for p in changed}==expected_changes[i],f'{old}->{new}: exact intentional source timeline')
        timeline.append(dict(before=old,after=new,shared_files=len(common),changed_files=changed,excluded_files=len(set(x)-set(y)),added_files=len(set(y)-set(x))))
    latest=snapshots['final'];a.require(len(latest['guard_sha256'])==287,'latest external287source guards')
    for name,snapshot in snapshots.items():
        a.require(C.sha(snapshot['driver'])==snapshot['driver_sha256'],name+': unchanged driver source')
        a.require('--threads=1' in snapshot['flags'] and '--gcthreads=1' in snapshot['flags'],name+': bounded serial launch flags')
    for p,digest in before.items():
        if p in latest['guard_sha256']:a.require(latest['guard_sha256'][p]==digest,'external/inprocess guard agreement '+p)
    source_paths=[p for p in latest['guard_sha256'] if '/src/' in p or p.endswith(('/Project.toml','/Manifest.toml'))]
    for p in source_paths:a.require(C.sha(p)==latest['guard_sha256'][p],'current scientific src/project unchanged '+p)
    result=dict(status='passed_partial_evidence_audit' if not a.failures else 'failed_partial_evidence_audit',full_qualified=False,checks=a.checks,failures=a.failures,accepted_frames=36,warm_frames=23,warm_positive_frames=21,independent_checkpoints=13,live_checks=39,completed_memory_cycles=2,partial_third_cycle_frames=10,missing_frames=42,missing_merisier_frames=39,controls_reached=False,main_profile_delayed_figure_gc_gates_reached=False,separate_figure_probe=dict(status=figure['status'],cases=2,opt_level=0),correction_smoke=dict(status=smoke['status'],passed_history_capacities=4,observer_equivalence_rows=1),baseline13_scientific_frames_unchanged=True,external_receipts=receipts,cumulative_child_seconds=total,authorized_budget_seconds=600,source_timeline=timeline,current_scientific_source_files_verified=len(source_paths),artifact_sha256={str(HERE/f):C.sha(HERE/f) for f in ('final/pipeline.toml','full/pipeline.toml','figure-probe/figure-probe.toml','history-probe/history-probe.toml','correction-smoke/correction-smoke.toml')},limits=['Passing audits internal consistency of incomplete evidence, not completion of the requested78-frame pilot.','All observed frame science/runtime/full architecture RNG comparisons are exact; no unobserved Merisier frames are inferred.','Geometry capture RNG is internal; only independent reference RNG and preceding104-pair source qualification are directly recorded.','Main-profile delayed Figure/Screen collectability gates were not reached; separate O0 replacement probes provide bounded evidence.','Allfive child start-to-termination clocks sum below600s; human/tool orchestration idle time is outside this child-runtime budget.','Correction smoke stopped bySIGKILL and remains running-status partial, despite four completed history capacity checks.'])
    output=HERE/'audit-partial-final.json';output.write_text(json.dumps(result,indent=2,sort_keys=True)+'\n');print(json.dumps(dict(status=result['status'],full_qualified=False,checks=a.checks,failures=a.failures,cumulative_child_seconds=total,output=str(output))))
    return 0 if not a.failures else 1
if __name__=='__main__':raise SystemExit(main())
