#!/usr/bin/env python3
"""Read completed bounded pipeline evidence and produce descriptive statistics.

No Julia process is started. No raw evidence or source file is modified.
"""
from pathlib import Path
import argparse, json, math, re, statistics, tomllib

HERE = Path(__file__).resolve().parent
CORE = ('simulation','snapshot_copy','geometry','mesh','cpu_buffers')
OUTER = ('engine_call_including_nested_core_phases','publication_call','synchronized_render_and_readback')
METRICS = ('seconds','compile_seconds','recompile_seconds','allocated_bytes','allocation_count','gc_seconds')


def process_receipt(path,require_success=True):
    value=json.loads(path.read_text())
    body='\n'.join(item.get('text','') for item in value.get('result',{}).get('content',[]))
    found=re.search(r'elapsed_seconds\s*=\s*([0-9.eE+-]+).*?running\s*=\s*(true|false).*?exitcode\s*=\s*(-?\d+).*?termsignal\s*=\s*(-?\d+).*?timed_out\s*=\s*(true|false)',body,re.S)
    if not found:
        raise ValueError(f'Missing completed process receipt: {path}')
    elapsed,running,exitcode,termsignal,timed_out=found.groups()
    result=dict(elapsed_seconds=float(elapsed),running=running=='true',exitcode=int(exitcode),termsignal=int(termsignal),timed_out=timed_out=='true')
    if result['running'] or (require_success and (result['exitcode'] or result['termsignal'] or result['timed_out'])):
        raise ValueError(f'Process did not complete successfully: {path}: {result}')
    return result


def statistics_for(values):
    assert values
    ordered=sorted(values)
    return dict(samples=len(values),min=ordered[0],median=statistics.median(ordered),p95_nearest_rank=ordered[math.ceil(.95*len(ordered))-1],max=ordered[-1],sum=sum(values))


def phase_metrics(row,phase):
    return row['core_phases'][phase] if phase in CORE else row[phase]


def frame_summary(rows):
    result=dict(samples=len(rows))
    result['frame_pipeline_elapsed_seconds']=statistics_for([r['frame_pipeline_elapsed_seconds'] for r in rows])
    result['engine_pipeline_elapsed_seconds']=statistics_for([r['engine_pipeline_elapsed_seconds'] for r in rows])
    result['phases']={phase:{metric:statistics_for([phase_metrics(row,phase)[metric] for row in rows]) for metric in METRICS} for phase in CORE+OUTER}
    result['shape']={k:statistics_for([r[k] for r in rows]) for k in ('node_count','mesh_vertices','mesh_faces')}
    return result


def ms(value): return f'{1000*value:.3f}'
def mib(value): return f'{value/2**20:.3f}'


def markdown(result):
    lines=['# Final bounded PERF-3 pipeline measurements','',
        f"Completed O2 pipeline: {result['shape']['all_frames']} exact frames, {result['shape']['warm_frames_including_zero']} warm frames including zero, {result['shape']['warm_positive_frames']} positive-horizon warm frames. Two warm repetitions per horizon; descriptive statistics only.",'',
        f"Process budget: Figure probe {result['budget']['figure_probe']['elapsed_seconds']:.6f} s + prior attempts {sum(p['elapsed_seconds'] for p in result['budget']['prior_attempts'].values()):.6f} s + completed O2 full process {result['budget']['full']['elapsed_seconds']:.6f} s = {result['budget']['actual_cumulative_seconds']:.6f} s / 600 s (package imports, diagnostics, screenshot/report I/O and teardown included).",'',
        'Compilation counters overlap wall time and nested phase counters overlap engine counters. No subtraction or additive compilation total is claimed. Rendering below includes synchronization and pixel readback to CPU; it is not pure GPU time or input-to-screen latency.','',
        '## Startup and first profile trajectories','',
        '| Operation | Wall s | Compile s | Recompile s | Allocated MiB | Allocations |',
        '| --- | ---: | ---: | ---: | ---: | ---: |']
    for label,value in result['startup_and_priming']['operations'].items():
        lines.append(f"| {label} | {value['seconds']:.6f} | {value['compile_seconds']:.6f} | {value['recompile_seconds']:.6f} | {mib(value['allocated_bytes'])} | {value['allocation_count']} |")
    lines+=['','First trajectories below include first-use frame compilation; the second profile shares the already-loaded process. Each row sums one phase across its 13 first-trajectory frames. Core phases are nested in engine calls and compile counters may overlap; rows must not be added.','',
        '| Profile | Phase | Frames | Wall sum s | Compile-counter sum s | Recompile-counter sum s |',
        '| --- | --- | ---: | ---: | ---: | ---: |']
    for profile,g in result['startup_and_priming']['priming_frames_by_profile'].items():
        for phase,m in g['phases'].items():
            lines.append(f"| {profile} | {phase} | {g['samples']} | {m['seconds']['sum']:.6f} | {m['compile_seconds']['sum']:.6f} | {m['recompile_seconds']['sum']:.6f} |")
    lines+=['','## Positive-horizon warm frames','',
        'Frame pipeline wall time and core/outer phase wall times are measured independently. Engine includes nested core phases; do not add overlapping rows.','',
        '| Profile | Phase | n | Min ms | Median ms | p95 ms | Max ms | Median allocated MiB | Median allocations |',
        '| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |']
    for profile,group in result['warm_positive_by_profile'].items():
        v=group['frame_pipeline_elapsed_seconds']
        lines.append(f"| {profile} | complete measured frame | {v['samples']} | {ms(v['min'])} | {ms(v['median'])} | {ms(v['p95_nearest_rank'])} | {ms(v['max'])} | — | — |")
        for phase,metrics in group['phases'].items():
            v=metrics['seconds']
            lines.append(f"| {profile} | {phase} | {v['samples']} | {ms(v['min'])} | {ms(v['median'])} | {ms(v['p95_nearest_rank'])} | {ms(v['max'])} | {mib(metrics['allocated_bytes']['median'])} | {metrics['allocation_count']['median']:g} |")
    lines+=['','## Stage 3 warm frames','',
        '| Profile | n | Nodes | Vertices | Faces | Frame min ms | Frame median ms | Frame max ms |',
        '| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |']
    for profile,g in result['warm_stage3_by_profile'].items():
        t=g['frame_pipeline_elapsed_seconds']; s=g['shape']
        lines.append(f"| {profile} | {g['samples']} | {s['node_count']['median']:g} | {s['mesh_vertices']['median']:g} | {s['mesh_faces']['median']:g} | {ms(t['min'])} | {ms(t['median'])} | {ms(t['max'])} |")
    lines+=['','## Full-GC cycle memory','',
        'RSS is current process resident memory from macOS ps, not the cumulative peak. Both include the Julia compiler, validation fixtures and GL caches. VRAM and long-run leakage are not measured.','',
        '| Profile | Cycle | Current RSS MiB | GC live MiB | Controller MiB | Frames | Metrics | Retired pairs collected | Prior scene collected | Plots |',
        '| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- | ---: |']
    for r in result['cycle_memory']:
        m=r['memory']
        lines.append(f"| {r['profile']} | {r['cycle']} | {mib(m['current_rss_bytes'])} | {mib(m['julia_gc_live_bytes'])} | {mib(m['controller_summarysize_bytes'])} | {m['retained_frames']} | {m['retained_metric_records']} | {r['evicted_buffer_pairs_collected']} | {r['previous_live_scene_collected']} | {r['plot_count']} |")
    lines+=['','## Close and Figure replacement','',
        '| Profile | Observation | Current RSS MiB | GC live MiB | Figure scene collected | Screen collected | Controller collected | Source scene collected |',
        '| --- | --- | ---: | ---: | --- | --- | --- | --- |']
    for r in result['close_memory']:
        for suffix in ('before_figure_replacement','after_figure_replacement'):
            m=r[suffix]['memory']; w=r[suffix]['lifetimes']
            lines.append(f"| {r['profile']} | {suffix} | {mib(m['current_rss_bytes'])} | {mib(m['julia_gc_live_bytes'])} | {w['figure_scene_collected']} | {w['screen_collected']} | {w['controller_collected']} | {w['source_scene_collected']} |")
    lines+=['','## Real control callback reset memory','',
        '| Starting profile | Reset action | Active profile | RSS MiB | GC live MiB | Controller MiB | Frames | Metrics |',
        '| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |']
    for r in result['control_reset_memory']:
        lines.append(f"| {r['starting_profile']} | {r['label']} | {r['profile']} | {mib(r['current_process_rss_bytes'])} | {mib(r['julia_gc_live_bytes'])} | {mib(r['controller_summarysize_bytes'])} | {r['frames']} | {r['metrics']} |")
    lines+=['',f"Maximum recorded cumulative peak RSS: {mib(result['memory_maxima']['cumulative_peak_rss_bytes'])} MiB. Maximum recorded current RSS: {mib(result['memory_maxima']['current_rss_bytes'])} MiB. These are distinct observations.",'',
        '## Qualification boundaries','',
        'Architecture RNG is compared as full serialized state at all 78 frames. Actual capture geometry RNG remains internal: unchanged geometry-source qualification from the preceding 104-pair comparison plus independently rebuilt reference RNG checks are reported separately. Runtime, topology/attributes, vertices, faces and ordered owner buffers are exact comparisons. No visual approval, FPS guarantee, pure GPU timing, VRAM measurement or long-duration no-leak claim follows from this pilot.','']
    return '\n'.join(lines)


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--run',default='full')
    parser.add_argument('--prior-attempt',action='append',default=[])
    args=parser.parse_args()
    full_receipt=process_receipt(HERE/args.run/'close-result.json')
    prior_receipts={name:process_receipt(HERE/name/'close-result.json',require_success=False) for name in args.prior_attempt}
    probe_receipt=process_receipt(HERE/'figure-probe/close-result.json')
    raw=tomllib.loads((HERE/args.run/'pipeline.toml').read_text())
    assert raw['status']=='passed_complete_pipeline', raw['status']
    assert raw['opt_level']==2 and raw['inline_enabled']==1 and raw['source_files_unchanged']
    frames=raw['frames']
    assert len(frames)==78
    positive=[r for r in frames if r['trajectory']>0 and r['horizon']>0]
    warm=[r for r in frames if r['trajectory']>0]
    assert len(positive)==48 and len(warm)==52
    # All warm frames (including initial captures) must carry zero compiler counters.
    assert all(phase_metrics(r,p)[key]==0 for r in warm for p in CORE+OUTER for key in ('compile_seconds','recompile_seconds'))
    operations={'module_loading':raw['module_loading'],'independent_oracle_preparation':raw['oracle_preparation_outside_frame_timers']}
    cycle_memory=[]; close_memory=[]; control_memory=[]; all_memory=[]
    profiles=('rauh','merisier')
    for profile in profiles:
        p=raw['profiles'][profile]
        operations[f'{profile}:create_viewer']=p['create_viewer']
        for cycle in p['cycles']:
            if cycle['cycle']==0: operations[f'{profile}:priming_reset']=cycle['reset']
            m=cycle['memory_after_cycle']; all_memory.append(m)
            cycle_memory.append(dict(profile=profile,cycle=cycle['cycle'],memory=m,evicted_buffer_pairs_collected=cycle['evicted_buffer_pairs_collected'],retained_retired_vertex_vectors=cycle['retained_retired_vertex_vectors'],retained_retired_owner_vectors=cycle['retained_retired_owner_vectors'],previous_live_scene_collected=cycle['previous_live_scene_collected'],plot_count=cycle['plot_count']))
        close_memory.append(dict(profile=profile,before_figure_replacement=dict(memory=p['memory_after_close_before_figure_replacement'],lifetimes=p['lifetimes_after_close']),after_figure_replacement=dict(memory=p['memory_after_close_and_release'],lifetimes=p['lifetimes_after_figure_replacement']),replacement=p['figure_replacement'],cleanup=p['cleanup']))
        all_memory.extend((p['memory_after_close_before_figure_replacement'],p['memory_after_close_and_release']))
    assert len(cycle_memory)==6
    controls=raw['controls']
    for profile in controls['profiles']:
        for reset in profile['reset_memory']:
            row=dict(reset); row['starting_profile']=profile['profile'];control_memory.append(row)
    result=dict(schema_version=1,status='passed_complete_pipeline',julia_version=raw['julia_version'],execution=dict(opt_level=raw['opt_level'],inline_enabled=raw['inline_enabled'],threads=raw['threads'],thread_id=raw['thread_id'],scope=raw['execution_scope']),budget=dict(figure_probe=probe_receipt,full=full_receipt,prior_attempts=prior_receipts,actual_cumulative_seconds=probe_receipt['elapsed_seconds']+full_receipt['elapsed_seconds']+sum(p['elapsed_seconds'] for p in prior_receipts.values()),limit_seconds=600),shape=dict(all_frames=78,warm_frames_including_zero=52,warm_positive_frames=48,frames_per_profile=39,warm_positive_per_profile=24,warm_stage3_per_profile=2,cycle_memory_observations=6,control_check_count=controls.get('check_count',sum(p.get('check_count',0) for p in controls['profiles']))),startup_and_priming=dict(operations=operations,priming_frames_by_profile={p:frame_summary([r for r in frames if r['profile']==p and r['trajectory']==0]) for p in profiles}),warm_positive_all_profiles=frame_summary(positive),warm_positive_by_profile={p:frame_summary([r for r in positive if r['profile']==p]) for p in profiles},warm_stage3_by_profile={p:frame_summary([r for r in positive if r['profile']==p and r['horizon']==3.]) for p in profiles},cycle_memory=cycle_memory,close_memory=close_memory,control_reset_memory=control_memory,memory_after_controls=raw['memory_after_controls'],memory_after_oracle_load=raw['memory_after_oracle_load'],oracle=raw['oracle'],source_files_unchanged=raw['source_files_unchanged'],elapsed_seconds_including_module_load=raw['elapsed_seconds_including_module_load'],driver_elapsed_including_initial_imports=raw.get('driver_elapsed_including_initial_imports'),control_post_scope=[dict(profile=p['profile'],screen_collectible_after_scope=p['screen_collectible_after_scope'],controller_collectible_after_scope=p['controller_collectible_after_scope'],memory=p['post_scope_memory']) for p in controls['profiles']])
    assert result['budget']['actual_cumulative_seconds']<600
    all_memory.extend((raw['memory_after_controls'],raw['memory_after_oracle_load']))
    result['memory_maxima']={key:max(m[key] for m in all_memory) for key in ('current_rss_bytes','cumulative_peak_rss_bytes','julia_gc_live_bytes')}
    result['memory_maxima']['julia_gc_live_bytes']=max(result['memory_maxima']['julia_gc_live_bytes'],max(m['julia_gc_live_bytes'] for m in control_memory))
    result['memory_maxima']['control_current_rss_bytes']=max(m['current_process_rss_bytes'] for m in control_memory)
    result['memory_maxima']['control_cumulative_peak_rss_bytes']=max(m['process_cumulative_peak_rss_bytes'] for m in control_memory)
    result['memory_maxima']['current_rss_bytes']=max(result['memory_maxima']['current_rss_bytes'],result['memory_maxima']['control_current_rss_bytes'])
    result['memory_maxima']['cumulative_peak_rss_bytes']=max(result['memory_maxima']['cumulative_peak_rss_bytes'],result['memory_maxima']['control_cumulative_peak_rss_bytes'])
    (HERE/'summary.json').write_text(json.dumps(result,indent=2,sort_keys=True)+'\n')
    (HERE/'summary.md').write_text(markdown(result))
    print(json.dumps(dict(status=result['status'],frames=78,control_checks=result['shape']['control_check_count'],actual_cumulative_seconds=result['budget']['actual_cumulative_seconds'],summary=str(HERE/'summary.md'))))

if __name__=='__main__': main()
