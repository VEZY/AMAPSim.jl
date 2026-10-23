#!/usr/bin/env python3
"""Summarize explicitly incomplete evidence after all children have stopped."""
from pathlib import Path
import importlib.util,json,tomllib
HERE=Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location('descriptive',HERE/'summarize-pipeline.py')
M=importlib.util.module_from_spec(spec);spec.loader.exec_module(M)

def main():
    folders=('figure-probe','full','history-probe','correction-smoke','final')
    receipts={name:M.process_receipt(HERE/name/'close-result.json',require_success=False) for name in folders}
    raw=tomllib.loads((HERE/'final/pipeline.toml').read_text())
    rows=raw['frames']; warm=[r for r in rows if r['trajectory']>0]; positive=[r for r in warm if r['horizon']>0]
    profiles=sorted({r['profile'] for r in rows})
    result=dict(schema_version=1,status='partial_incomplete',experiment_status=raw['status'],error=raw.get('error'),expected_total_frames=78,observed_total_frames=len(rows),expected_positive_warm_frames=48,observed_positive_warm_frames=len(positive),observed_warm_frames_including_zero=len(warm),process_receipts=receipts,actual_cumulative_seconds=sum(r['elapsed_seconds'] for r in receipts.values()),limit_seconds=600,elapsed_seconds_including_module_load=raw['elapsed_seconds_including_module_load'],source_files_unchanged=raw['source_files_unchanged'],oracle=raw['oracle'],startup=dict(module_loading=raw['module_loading'],oracle_preparation=raw['oracle_preparation_outside_frame_timers']),profiles={})
    assert result['actual_cumulative_seconds']<600
    for profile in profiles:
        p=raw['profiles'][profile]
        group=dict(create_viewer=p['create_viewer'],priming=M.frame_summary([r for r in rows if r['profile']==profile and r['trajectory']==0]),warm_positive=M.frame_summary([r for r in positive if r['profile']==profile]),completed_cycles=p.get('cycles',[]),cleanup=p.get('cleanup'),stage3_warm_samples=sum(r['profile']==profile and r['horizon']==3. for r in positive))
        found=[r for r in positive if r['profile']==profile and r['horizon']==3.]
        if found: group['stage3_warm']=M.frame_summary(found)
        group['warm_compiler_counters_all_zero']=all(M.phase_metrics(r,phase)[key]==0 for r in warm if r['profile']==profile for phase in M.CORE+M.OUTER for key in ('compile_seconds','recompile_seconds'))
        result['profiles'][profile]=group
    lines=['# Incomplete bounded O2 pipeline measurements','',f"Status: {raw['status']}. {len(rows)}/78 frames; {len(positive)}/48 positive-horizon warm frames. Error: `{raw.get('error')}`.",'',f"Actual cumulative child elapsed: {result['actual_cumulative_seconds']:.9f} s /600 s. All children are stopped. This is not a completed pipeline validation.",'', '| Process | Elapsed s | Exit | Signal | Timeout |','| --- | ---: | ---: | ---: | --- |']
    for name,r in receipts.items(): lines.append(f"| {name} | {r['elapsed_seconds']:.9f} | {r['exitcode']} | {r['termsignal']} | {r['timed_out']} |")
    lines+=['','## Startup and first-use compilation','', '| Operation | Wall s | Compile s | Recompile s | Allocated MiB |','| --- | ---: | ---: | ---: | ---: |']
    operations=dict(module_loading=raw['module_loading'],oracle_preparation=raw['oracle_preparation_outside_frame_timers'])
    operations.update({p+':create_viewer':raw['profiles'][p]['create_viewer'] for p in profiles})
    for label,m in operations.items():lines.append(f"| {label} | {m['seconds']:.6f} | {m['compile_seconds']:.6f} | {m['recompile_seconds']:.6f} | {M.mib(m['allocated_bytes'])} |")
    lines+=['','Nested timers and compiler counters overlap; they must not be added or subtracted from wall time. Diagnostic/reference time remains outside frame timers.','', '## Observed positive-horizon warm frames','', '| Profile | Phase | n | Min ms | Median ms | p95 ms | Max ms | Median allocated MiB | Median allocations |','| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |']
    for profile,g in result['profiles'].items():
        v=g['warm_positive']['frame_pipeline_elapsed_seconds']
        lines.append(f"| {profile} | complete measured frame | {v['samples']} | {M.ms(v['min'])} | {M.ms(v['median'])} | {M.ms(v['p95_nearest_rank'])} | {M.ms(v['max'])} | — | — |")
        for phase,m in g['warm_positive']['phases'].items():
            v=m['seconds'];lines.append(f"| {profile} | {phase} | {v['samples']} | {M.ms(v['min'])} | {M.ms(v['median'])} | {M.ms(v['p95_nearest_rank'])} | {M.ms(v['max'])} | {M.mib(m['allocated_bytes']['median'])} | {m['allocation_count']['median']:g} |")
    lines+=['','Render timing includes synchronization and CPU pixel readback; it is not pure GPU time. Descriptive timings cover an incomplete Rauh trajectory sample and cannot stand for the requested two-profile pilot.','', '## Available full-GC cycle observations','', '| Profile | Cycle | Current RSS MiB | GC live MiB | Controller MiB | Frames | Metrics | Collected retired pairs | Prior scene collected |','| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |']
    for profile,g in result['profiles'].items():
        for c in g['completed_cycles']:
            m=c['memory_after_cycle'];lines.append(f"| {profile} | {c['cycle']} | {M.mib(m['current_rss_bytes'])} | {M.mib(m['julia_gc_live_bytes'])} | {M.mib(m['controller_summarysize_bytes'])} | {m['retained_frames']} | {m['retained_metric_records']} | {c['evicted_buffer_pairs_collected']} | {c['previous_live_scene_collected']} |")
    lines+=['','Current RSS, Julia live heap and cumulative peak RSS are distinct. These observations include compiler/oracle fixtures and do not qualify VRAM or long-term leakage. Figure/Screen collectability was qualified by the separate replacement probe; the incomplete O2 driver did not reach its post-profile replacement or real controls probes.','',
        'Exact scientific checks cover only the observed rows. Architecture RNG is compared directly as complete serialized state. Actual capture geometry RNG remains internal; reference geometry RNG plus unchanged-source preceding104-pair qualification are separate evidence. No new Merisier frames or controls are claimed.','']
    (HERE/'partial-summary.json').write_text(json.dumps(result,indent=2,sort_keys=True)+'\n')
    (HERE/'partial-summary.md').write_text('\n'.join(lines))
    print(json.dumps(dict(status=result['status'],frames=len(rows),warm_positive=len(positive),cumulative_seconds=result['actual_cumulative_seconds'],summary=str(HERE/'partial-summary.md'))))
if __name__=='__main__':main()
