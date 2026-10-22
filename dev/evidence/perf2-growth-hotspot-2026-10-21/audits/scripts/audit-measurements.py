#!/usr/bin/env python3
"""Independently audit retained PERF-2 growth-hotspot measurements; no Julia.

Run after the four Kaimon-controlled children close and source snapshots are
verified. A complete timed measurement lot may be usable despite an explicitly
recorded 360 s timeout in trailing profiling. Such a process is never called clean
or fully profiled. Reads repo/artifacts only. The JSON receipt must be new, in this archive.
A precise candidate hash is read from receipts rather than supplied in advance.
"""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import math
import re
import statistics
import tomllib

ARCHIVE = Path(__file__).resolve().parent
REPO = Path('/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl')
INPUTS = {
    'rauh': 'd6579b1543f80fe5be360996e776699c2397776dca85a3a574a3e0d7e903ff56',
    'merisier': 'cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a',
}
METRICS = ('seconds', 'compile_seconds', 'recompile_seconds', 'allocated_bytes',
           'allocation_count', 'gc_seconds')
PHASES = ('public_generate_plant', 'parameter_parsing', 'topology_initialization',
          'model_construction', 'simulation', 'observation_tables', 'manifest')
REQUIRED = ('close-result.json', 'source-before.json', 'source-unchanged.json',
            'launch-args.json', 'metadata.toml', 'stage2.toml', 'stage3.toml',
            'stage2-diagnostic.toml', 'stage3-diagnostic.toml', 'stage2-buds.txt',
            'stage3-buds.txt', 'process.log',
            'profile/cpu-flat.txt', 'profile/cpu-tree.txt')


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def parse(path):
    return tomllib.loads(Path(path).read_text())


def js(path):
    return json.loads(Path(path).read_text())


def closure_text(value):
    return ' '.join(v.get('text', '') for v in value['result']['content'])


def summary(rows):
    return {metric: {
        'median': statistics.median(row[metric] for row in rows),
        'min': min(row[metric] for row in rows),
        'max': max(row[metric] for row in rows),
        'samples': [row[metric] for row in rows],
    } for metric in METRICS}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    output = args.output.resolve()
    if not output.is_relative_to(ARCHIVE):
        raise ValueError('Receipt must remain in the external archive')
    if output.exists():
        raise FileExistsError(output)
    for phase in ('before', 'after'):
        for profile in INPUTS:
            folder = ARCHIVE / f'{phase}-{profile}'
            missing = [name for name in REQUIRED if not (folder / name).is_file()]
            if missing:
                raise SystemExit(f'PENDING: {folder.name} missing {missing}; no receipt written')

    checks, pins, processes, loaded, differences = [], {}, {}, {}, {}

    def check(label, value, detail=None):
        checks.append({'name': label, 'passed': bool(value),
                       **({'detail': detail} if detail is not None else {})})
        if not value:
            raise AssertionError((label, detail))

    def bind(path):
        path = Path(path)
        pins[str(path)] = sha(path)
        return pins[str(path)]

    def check_rng(state, label):
        record = state['rng_state']
        raw = bytes.fromhex(record['serialized_hex'])
        check(label + '.full_rng_serialization_digest',
              hashlib.sha256(raw).hexdigest() == record['sha256']
              and len(raw) == record['byte_count'])
        check(label + '.ordinary_xoshiro', record['type'] == 'Random.Xoshiro'
              and record['julia_version'] == '1.13.1')

    for phase in ('before', 'after'):
        for profile in INPUTS:
            name = f'{phase}-{profile}'
            folder = ARCHIVE / name
            snap = js(folder / 'source-before.json')
            stable = js(folder / 'source-unchanged.json')
            closed = closure_text(js(folder / 'close-result.json'))
            metadata = parse(folder / 'metadata.toml')
            log = (folder / 'process.log').read_text()
            clean_exit = all(re.search(pattern, closed) for pattern in (
                r'\brunning = false\b', r'\bexitcode = 0\b',
                r'\btermsignal = 0\b', r'\btimed_out = false\b'))
            trailing_profile_timeout = all(re.search(pattern, closed) for pattern in (
                r'\brunning = false\b', r'\bexitcode = 0\b',
                r'\btermsignal = 15\b', r'\btimed_out = true\b'))
            check(name + '.closed_or_explicit_bounded_trailing_profile_timeout',
                  clean_exit or trailing_profile_timeout, closed)
            check(name + '.all_uninstrumented_stages_finished', all(
                f'MEASURE_COMPLETE profile={profile} stage={stage}' in log for stage in (2, 3)))
            if clean_exit:
                check(name + '.clean_driver_finished', 'DRIVER_COMPLETE' in log
                      and (folder / 'profile/profile.toml').is_file())
            else:
                check(name + '.timeout_has_no_complete_driver_claim', 'DRIVER_COMPLETE' not in log)
                check(name + '.timeout_after_complete_measurement_metadata',
                      metadata['status'] == 'complete'
                      and set(metadata['cases']) == {'stage2', 'stage3'})
                check(name + '.timeout_after_cpu_profile_retained', all(
                    (folder / f'profile/cpu-{kind}.txt').stat().st_size > 0
                    for kind in ('flat', 'tree')))
            check(name + '.source_snapshot_stable', stable['status'] == 'unchanged'
                  and stable['driver_unchanged'] is True
                  and stable['file_count'] == len(snap['sha256'])
                  and stable['before_sha256'] == sha(folder / 'source-before.json'))
            check(name + '.driver_bound', sha(snap['driver']) == snap['driver_sha256'])
            launch = js(folder / 'launch-args.json')['e']
            check(name + '.bounded_launch_timer', 'Timer(360)' in launch)
            match = re.search(r'Cmd\(vcat\(Base.julia_cmd\(\).exec,(\[[^\]]*\])\)\)', launch)
            check(name + '.actual_flags_bound', match is not None
                  and json.loads(match[1]) == snap['flags'])
            check(name + '.optimized_mode', all(flag in snap['flags'] for flag in (
                '--startup-file=no', '--threads=1', '--gcthreads=1', '--compile=yes', '-O2'))
                  and '--inline=no' not in snap['flags'])
            check(name + '.metadata_complete', metadata['status'] == 'complete'
                  and metadata['profile'] == profile and set(metadata['cases']) == {'stage2', 'stage3'}
                  and metadata['julia'] == '1.13.1' and metadata['hard_budget_seconds'] == 360
                  and metadata['soft_budget_seconds_after_include'] == 330
                  and metadata['project'] == str(REPO / 'test/Project.toml')
                  and metadata['source'] == str(REPO / 'src/AMAPSim.jl'))
            check(name + '.metadata_measurements_finite', all(
                isinstance(record[key], (int, float)) and math.isfinite(record[key]) and record[key] >= 0
                for record in (metadata['package_load'], metadata['harness_include'],
                               *metadata['cases'].values()) for key in METRICS))
            profile_record_path = folder / 'profile/profile.toml'
            cpu_text_status = {}
            for cpu_format in ('flat', 'tree'):
                cpu_path = folder / f'profile/cpu-{cpu_format}.txt'
                cpu_text = cpu_path.read_text()
                footer = re.search(r'Total snapshots: (\d+)\. Utilization: ([0-9.]+)%', cpu_text)
                cpu_text_status[cpu_format] = {
                    'status': 'footer_complete' if footer else 'partial_no_total_snapshots_footer',
                    'bytes': cpu_path.stat().st_size,
                    'total_snapshots': int(footer[1]) if footer else None,
                    'utilization_percent': float(footer[2]) if footer else None,
                    'use': ('sampled_diagnostic_only' if footer
                            else 'retain_partial_text_only_do_not_derive_tree_figures'),
                }
            if trailing_profile_timeout:
                check(name + '.timeout_retains_complete_flat_cpu_text',
                      cpu_text_status['flat']['status'] == 'footer_complete')
            processes[name] = {'closure': closed, 'snapshot': snap, 'metadata': metadata,
                               'process_status': ('closed_clean_driver_complete' if clean_exit
                                                  else 'bounded_timeout_in_trailing_profile'),
                               'measurement_status': 'all_uninstrumented_stages_and_diagnostics_complete',
                               'profiling_status': ('cpu_and_allocation_profile_retained' if profile_record_path.is_file()
                                                    else 'cpu_text_retained_allocation_profile_not_retained'),
                               'trailing_profile_hard_timeout': bool(trailing_profile_timeout),
                               'cpu_text_status': cpu_text_status,
                               'snapshot_files': len(snap['sha256']),
                               'snapshot_sha256': bind(folder / 'source-before.json'),
                               'driver_sha256': snap['driver_sha256'], 'flags': snap['flags']}
            for relative in REQUIRED:
                bind(folder / relative)
            bind(Path(snap['driver']))
            for stage in (2, 3):
                label = f'{name}.stage{stage}'
                report = parse(folder / f'stage{stage}.toml')
                diagnostic = parse(folder / f'stage{stage}-diagnostic.toml')
                projection = folder / f'stage{stage}-buds.txt'
                check(label + '.complete_case', report['status'] == 'complete'
                      and report['profile'] == profile and report['stage'] == stage
                      and report['seed'] == 1 and report['warm_samples_requested'] == 5)
                check(label + '.timer_scopes', report['engine_phases_requested'] is True
                      and report['outputs_requested'] is True and report['geometry_requested'] is False
                      and report['mesh_requested'] is False and report['scientific_parity_claim'] is False
                      and report['first_call_label'] == ('process_first_case' if stage == 2
                                                       else 'priming_after_prior_case'))
                provenance = report['provenance']
                check(label + '.runtime_identity', provenance['julia_version'] == '1.13.1'
                      and provenance['threads'] == provenance['blas_threads'] == 1
                      and provenance['opt_level'] == 2 and provenance['inline_enabled'] == 1
                      and provenance['compile_enabled'] == 1
                      and provenance['package_root'] == str(REPO)
                      and provenance['active_project'] == metadata['project'])
                check(label + '.input_bound', report['input_sha256'] == INPUTS[profile]
                      and sha(REPO / report['input_path']) == INPUTS[profile])
                check(label + '.harness_bound', sha(REPO / 'benchmark/perf2_compilation.jl')
                      == provenance['harness_sha256']
                      and sha(REPO / 'benchmark/perf1_baseline.jl')
                      == provenance['parent_harness_sha256'])
                check(label + '.source_metadata_bound', all(
                    snap['sha256'][key] == value for key, value in provenance['source_files'].items()))
                public, phased = report['public_repetitions'], report['phase_repetitions']
                check(label + '.six_fresh_public_and_phase_results', len(public) == len(phased) == 6
                      and [row['iteration'] for row in public] == list(range(6))
                      and [row['iteration'] for row in phased] == list(range(6)))
                baseline, output_sha = public[0]['state'], public[0]['output_sha256']
                for kind, rows in (('public', public), ('phase', phased)):
                    for row in rows:
                        row_label = f'{label}.{kind}{row["iteration"]}'
                        check_rng(row['state'], row_label)
                        check(row_label + '.semantic_equal', row['state'] == baseline
                              and row['output_sha256'] == output_sha
                              and row['output_nonmutation_checked'] is True)
                        check(row_label + '.fresh_equality_asserted', row[
                            'equal_to_first' if kind == 'public' else 'equal_to_public'] is True)
                check(label + '.full_bud_projection_bound', sha(projection)
                      == diagnostic['bud_projection_sha256'] and projection.stat().st_size > 0)
                check(label + '.extra_fresh_diagnostic_equal', diagnostic['state'] == baseline
                      and diagnostic['output_sha256'] == output_sha and diagnostic['bud_count'] > 0)
                measurements = report['measurements']
                check(label + '.expected_timer_phases', set(row['phase'] for row in measurements)
                      == set(PHASES), sorted(set(row['phase'] for row in measurements)))
                timings = {}
                for timer_phase in PHASES:
                    rows = [row for row in measurements if row['phase'] == timer_phase]
                    check(label + '.six_timings.' + timer_phase, len(rows) == 6
                          and [row['iteration'] for row in rows] == list(range(6)))
                    check(label + '.finite_timings.' + timer_phase, all(
                        isinstance(row[key], (int, float)) and math.isfinite(row[key]) and row[key] >= 0
                        for row in rows for key in METRICS))
                    timings[timer_phase] = {'first': rows[0], 'warm': summary(rows[1:])}
                loaded[(phase, profile, stage)] = {
                    'report': report, 'diagnostic': diagnostic, 'projection': projection, 'timings': timings}
            if profile_record_path.is_file():
                bind(profile_record_path)
                sampled = parse(profile_record_path)
                state = loaded[(phase, profile, 3)]['report']['public_repetitions'][0]['state']
                check(name + '.profile_same_stage3_state', sampled['state_sha256'] == state['state_sha256']
                      and sampled['state_counts'] == state['counts'] and sampled['stage'] == 3
                      and sampled['seed'] == 1 and sampled['profile'] == profile
                      and sampled['allocation_state_equal'] is True)
                check(name + '.three_cpu_sample_repetitions', len(sampled['cpu_repetitions']) == 3
                      and all(row['state_equal'] is True for row in sampled['cpu_repetitions']))
            else:
                check(name + '.missing_allocation_profile_only_on_explicit_timeout',
                      trailing_profile_timeout)
                processes[name]['profiling_limitation'] = (
                    '360 s hard cap fired after complete uninstrumented timings, complete fresh diagnostics '
                    'and retained complete flat CPU text, before profile.toml/DRIVER_COMPLETE. '
                    'Tree text is classified separately and may be partial; no tree figures are derived. '
                    'Process was terminated by signal 15; allocation-profile completion/equality is unverified. '
                    'Retained CPU text has no full sampled-profile equality receipt; absent allocation data is not used.')

    cases = []
    for profile in INPUTS:
        before = processes[f'before-{profile}']['snapshot']
        after = processes[f'after-{profile}']['snapshot']
        common = set(before['sha256']) & set(after['sha256'])
        changed = sorted(path for path in common if before['sha256'][path] != after['sha256'][path])
        src_changed = [path for path in changed if path.startswith('src/')]
        extra_changed = [path for path in changed if not path.startswith('src/')]
        added = sorted(set(after['sha256']) - set(before['sha256']))
        removed = sorted(set(before['sha256']) - set(after['sha256']))
        check(profile + '.exactly_one_production_source_change', len(src_changed) == 1, src_changed)
        differences[profile] = {
            'common_source_changes': {path: {'before': before['sha256'][path],
                                            'after': after['sha256'][path]} for path in src_changed},
            'other_common_input_changes': extra_changed, 'added_snapshot_inputs': added,
            'removed_snapshot_inputs': removed}
        check(profile + '.harness_parameters_dependencies_unchanged', all(
            not path.startswith(('benchmark/', 'src/parameters/', 'test/fixtures/', 'reference/'))
            and not path.endswith(('Project.toml', 'Manifest.toml')) for path in extra_changed)
              and not removed, differences[profile])
        check(profile + '.same_driver_and_flags', before['driver_sha256'] == after['driver_sha256']
              and before['flags'] == after['flags'])
        for stage in (2, 3):
            label = f'{profile}.stage{stage}'
            a, b = loaded[('before', profile, stage)], loaded[('after', profile, stage)]
            check(label + '.full_rng_and_selected_state_exact',
                  a['report']['public_repetitions'][0]['state'] == b['report']['public_repetitions'][0]['state'])
            check(label + '.public_outputs_exact', a['diagnostic']['output_sha256']
                  == b['diagnostic']['output_sha256'])
            check(label + '.every_bud_field_projection_exact',
                  a['projection'].read_bytes() == b['projection'].read_bytes())
            check(label + '.bud_count_exact', a['diagnostic']['bud_count'] == b['diagnostic']['bud_count'])
            record = {'profile': profile, 'stage': stage, 'bud_count': b['diagnostic']['bud_count'],
                      'bud_projection_sha256': sha(b['projection']),
                      'bud_projection_bytes': b['projection'].stat().st_size,
                      'exact_rng_selected_state_outputs_and_full_bud_projection': True,
                      'before_timings': a['timings'], 'after_timings': b['timings']}
            for timer in ('simulation', 'public_generate_plant'):
                old, new = a['timings'][timer]['warm'], b['timings'][timer]['warm']
                record[timer + '_warm_median_change_percent'] = {
                    key: 100 * (new[key]['median'] / old[key]['median'] - 1)
                    if old[key]['median'] else None for key in METRICS}
            cases.append(record)

    for phase in ('before', 'after'):
        a = processes[f'{phase}-rauh']['snapshot']
        b = processes[f'{phase}-merisier']['snapshot']
        check(phase + '.identical_source_across_profiles',
              {key: value for key, value in a['sha256'].items() if key.startswith('src/')}
              == {key: value for key, value in b['sha256'].items() if key.startswith('src/')})
        check(phase + '.identical_driver_across_profiles', a['driver_sha256'] == b['driver_sha256'])
    for process in processes.values():
        del process['snapshot']
    timeouts = [name for name, process in processes.items()
                if process['trailing_profile_hard_timeout']]
    result = {
        'schema_version': 1,
        'status': ('passed_independent_growth_hotspot_measurements_with_bounded_trailing_profile_timeout'
                   if timeouts else 'passed_independent_growth_hotspot_measurements'),
        'measurement_comparisons_status': 'all_exact_comparisons_passed',
        'trailing_profile_timeout_processes': timeouts,
        'all_children_closed_clean': not bool(timeouts),
        'all_trailing_profiles_complete': all(process['profiling_status']
            == 'cpu_and_allocation_profile_retained' for process in processes.values()),
        'created_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(),
        'executed_julia': False, 'modified_project_files': False,
        'method': 'Retained JSON/TOML/SHA256 only; four closed Kaimon-controlled children; six fresh public and phase results per case; exact full serialized RNG, selected state and output hashes, extra fresh all-bud projection bytes.',
        'source_snapshot_differences': differences, 'processes': processes, 'cases': cases,
        'artifact_sha256': pins, 'check_count': len(checks), 'all_checks_passed': True,
        'checks': checks, 'script_sha256': sha(__file__),
        'limits': [
            ('Bounded trailing profiling timeout recorded for: ' + ', '.join(timeouts)
             + '. Timed cases and diagnostic records were complete and exactly compared. '
             'These children are NOT clean completed runs. Missing allocation profiling is not inferred '
             'successful from timings or CPU text; a separate profile-only continuation remains separate evidence.'
             if timeouts else 'No trailing profiling timeout was recorded.'),
            'One serial process per profile/revision; five warm fresh states each. No confidence intervals or portable statistical speedup guarantee.',
            'Stage2 public first call is process-first after package/harness loading; stage3 follows stage2 and is primed. Compilation counters are reported directly, never subtracted from wall time.',
            'RNG comparison is complete same-version Julia Serialization of copied ordinary Xoshiro, not the native prescribed-uniform replay gate.',
            'Bud projection compares field values, not heap alias graphs or independently proves all historical/deleted-node identities.',
            'Optional full geometry/mesh construction disabled; ordinary engine dimensional work remains in growth.',
            'Post-measurement CPU/allocation sampled diagnostics are outside uninstrumented timings; inclusive stacks overlap and sampled allocation bytes are not exact totals.',
            'Source-stability receipts assert unchanged files across each child; before source bytes are bound by snapshot hashes, not reconstructed by this audit.',
            'No global test-suite result or biological validation is inferred from this benchmark audit.',
        ],
    }
    output.write_text(json.dumps(result, indent=2, sort_keys=True) + '\n')
    print(json.dumps({'path': str(output), 'sha256': sha(output), 'checks': len(checks),
                      'cases': len(cases), 'status': result['status'],
                      'source_snapshot_differences': differences,
                      'all_children_closed_clean': result['all_children_closed_clean'],
                      'trailing_profile_timeout_processes': timeouts,
                      'profiling_statuses': {name: process['profiling_status']
                                            for name, process in processes.items()}}, indent=2))
    for case in cases:
        print(f'{case["profile"]} stage{case["stage"]}:')
        for timer in ('simulation', 'public_generate_plant'):
            a, b = case['before_timings'][timer]['warm'], case['after_timings'][timer]['warm']
            print('  ' + timer + ': ' + ' -> '.join(
                f'{x["seconds"]["median"]*1000:.3f} ms [{x["seconds"]["min"]*1000:.3f},{x["seconds"]["max"]*1000:.3f}], '
                f'{x["allocated_bytes"]["median"]:,.0f} bytes, {x["allocation_count"]["median"]:,.0f} allocs, '
                f'compile [{x["compile_seconds"]["min"]:.6g},{x["compile_seconds"]["max"]:.6g}] s'
                for x in (a, b)))


if __name__ == '__main__':
    main()
