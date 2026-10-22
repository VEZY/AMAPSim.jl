"""Read-only independent audit of the recorded local extrusion probe."""
import collections
import hashlib
import json
import pathlib
import statistics
import tomllib

arc = pathlib.Path(__file__).parent
report_path = arc / 'local-mesh-probe/local-mesh-probe.toml'
previous_path = pathlib.Path('/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/dev/evidence/perf3-upstream-2026-10-22/runs/amap-geometry-candidate/comparison.toml')
report = tomllib.loads(report_path.read_text())
previous = tomllib.loads(previous_path.read_text())
receipt = json.loads((arc / 'local-mesh-probe/source-before.json').read_text())
checks = []
def check(name, condition):
    checks.append({'name': name, 'passed': bool(condition)})
    if not condition:
        raise AssertionError(name)
def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
def compile_counts(rows, metric):
    return {
        'count': len(rows),
        'nonzero_compile': sum(r[metric]['compile_seconds'] > 0 for r in rows),
        'compile_seconds': sum(r[metric]['compile_seconds'] for r in rows),
        'nonzero_recompile': sum(r[metric]['recompile_seconds'] > 0 for r in rows),
        'recompile_seconds': sum(r[metric]['recompile_seconds'] for r in rows),
    }

check('probe completed', report['status'] == 'passed_probe')
check('26 scenes', len(report['scenes']) == 26)
check('216 exact mesh records', len(report['samples']) == 216 and all(s['exact_ordered_mesh'] for s in report['samples']))
check('source guard stable during run', report['source_sha256_before'] == report['source_sha256_after'])
check('110 source guards', len(report['source_sha256_before']) == 110)
check('driver matches launch receipt', sha(arc / 'local-mesh-probe.jl') == receipt['driver_sha256'])
check('driver bound to internal guards', report['source_sha256_before'][str(arc / 'local-mesh-probe.jl')] == receipt['driver_sha256'])
check('all frozen sources unchanged', all(s['frozen_source_unchanged'] for s in report['scenes']))
check('one thread optimized', report['threads'] == 1 and report['opt_level'] == 2)
check('run under soft and hard budget', report['elapsed_seconds_excluding_imports'] < 140 and report['elapsed_seconds_since_include'] < 180)
for filename in ('status-result.json', 'close-result.json'):
    contents = json.loads((arc / 'local-mesh-probe' / filename).read_text())['result']['content']
    status = ' '.join(c.get('text', '') for c in contents)
    check(filename + ' successful exit', 'running = false' in status and 'exitcode = 0' in status and 'timed_out = false' in status)

profiles = []
for profile in ('rauh', 'merisier'):
    scenes = [s for s in report['scenes'] if s['profile'] == profile]
    samples = [s for s in report['samples'] if s['profile'] == profile]
    summary = next(p for p in report['profiles'] if p['profile'] == profile)
    check(profile + ' complete horizon grid', [s['horizon'] for s in scenes] == [i / 4 for i in range(13)])
    check(profile + ' eligibility count', sum(s['eligible_count'] for s in scenes) == summary['eligible_count'])
    check(profile + ' all reported geometry eligible', all(s['geometry_count'] == s['eligible_count'] for s in scenes))
    check(profile + ' unbounded hits arithmetic', summary['unbounded_maximum_hits'] == summary['eligible_count'] - summary['unique_local_shapes'])
    check(profile + ' sample partition', len(samples) == 108 and len({s['sample_index'] for s in samples}) == 12)
    for index in {s['sample_index'] for s in samples}:
        partition = [s for s in samples if s['sample_index'] == index]
        check(profile + ' sample ' + str(index) + ' poses/repetitions', {(s['pose'], s['repetition']) for s in partition} == {(pose, rep) for pose in ('original', 'translation', 'rotation') for rep in (1, 2, 3)})
    for s in scenes:
        before = [p for p in previous['pairs'] if p['profile'] == profile and p['horizon'] == s['horizon']]
        check(profile + ' RNG digest horizon ' + str(s['horizon']), len(before) == 4 and all(p['candidate']['geometry_rng_sha256'] == s['full_geometry_rng_sha256'] for p in before))
    for metric in ('key', 'original', 'reused_local_mesh'):
        check(profile + ' warm ' + metric + ' compilation counters', all(s[metric]['compile_seconds'] == 0 and s[metric]['recompile_seconds'] == 0 for s in samples))
    median_us = {metric: statistics.median(s[metric]['seconds'] for s in samples) * 1e6 for metric in ('key', 'original', 'reused_local_mesh')}
    paired_savings = [s['original']['seconds'] - s['reused_local_mesh']['seconds'] for s in samples]
    net_before_lookup = [saving - s['key']['seconds'] for saving, s in zip(paired_savings, samples)]
    profiles.append({
        'profile': profile,
        'eligible_count': summary['eligible_count'],
        'unique_local_shapes': summary['unique_local_shapes'],
        'matches_any_earlier_scene_occurrences': sum(s['matches_previous_scenes'] for s in scenes),
        'lru_entry_count_only': summary['lru_entry_count_only'],
        'warm_sample_count': len(samples),
        'distinct_sample_geometries': 12,
        'median_microseconds': median_us,
        'difference_of_medians_saved_microseconds': median_us['original'] - median_us['reused_local_mesh'],
        'median_paired_saved_microseconds': statistics.median(paired_savings) * 1e6,
        'median_paired_net_saved_after_key_before_lookup_microseconds': statistics.median(net_before_lookup) * 1e6,
    })

result = {
    'kind': 'independent_local_mesh_probe_audit',
    'status': 'passed',
    'decision': 'Reject production local extrusion cache in this lot: measured key cost exceeds the typical avoided extrusion before lookup, eviction and retention overhead.',
    'inputs': {
        'probe_report': str(report_path), 'probe_report_sha256': sha(report_path),
        'driver_sha256': receipt['driver_sha256'],
        'previous_candidate_report': str(previous_path), 'previous_candidate_report_sha256': sha(previous_path),
    },
    'elapsed_seconds_since_include': report['elapsed_seconds_since_include'],
    'source_guard_count': len(report['source_sha256_before']),
    'checks': checks,
    'check_count': len(checks),
    'profiles': profiles,
    'compilation': {
        'scene_geometry_build': compile_counts(report['scenes'], 'geometry_build'),
        'scene_key_scan': compile_counts(report['scenes'], 'key_scan'),
        'warm_key': compile_counts(report['samples'], 'key'),
        'warm_original': compile_counts(report['samples'], 'original'),
        'warm_reused': compile_counts(report['samples'], 'reused_local_mesh'),
    },
    'limits': [
        'matches_previous_scenes uses a cumulative union of every earlier scene in the same profile. It is not the number matching the immediately preceding scene, and repeated organ occurrences are counted.',
        'LRU hits include repeated shapes within a scene and across scenes. They simulate entry-count capacity only, not cache byte/vertex budgets, actual lookups, eviction costs or an implemented cache.',
        'The paired savings median differs from subtracting independent medians: Rauh 0.458 us versus 0.417 us; Merisier 0.375 us versus 0.417 us. Both paired net medians after key cost are negative before lookup.',
        'The transform-only reused timing is an optimistic kernel bound. Local mesh construction is outside that timer. It is not a delivered end-to-end cache speedup.',
        'Scene geometry-build/key-scan records include cold compilation and must not be pooled into a warm performance claim. All 216 sample records have zero reported compile/recompile counters.',
        'Exact ordered-mesh assertions cover 24 selected default two-point tubes, each under 3 poses and 3 warm repetitions. They do not qualify all 4586 organs, caps/curved tubes, mutation invalidation, custom hooks, generic geometry or VPalm.',
        'Full geometry RNG is serialized and hashed after each build; those 26 digests match all 104 corresponding previous candidate records. This probe does not retain RNG bytes for a new direct byte comparison, does not compare cache-versus-uncached rebuild RNG and does not instrument custom RNG hooks.',
        'Frozen scene and parameter serialization are checked unchanged during each build; source hashes are stable within the run. This is not a new test of biological simulation, live session/runtime RNG or long-duration memory stability.',
        'No production cache or package methods were installed/replaced. Cache correctness beyond the sampled local kernel remains unimplemented and is not claimed.',
    ],
}
(arc / 'local-mesh-independent.json').write_text(json.dumps(result, indent=2) + '\n')
print(json.dumps({'status': result['status'], 'check_count': len(checks), 'output': str(arc / 'local-mesh-independent.json')}, indent=2))
