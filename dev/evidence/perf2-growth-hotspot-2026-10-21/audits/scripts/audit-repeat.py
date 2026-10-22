#!/usr/bin/env python3
"""Read-only audit of supplemental Merisier stage2 warm-only process pair.

No Julia execution. Keeps the original mixed measurement pair visible, compares
all fresh repeated semantic/RNG/output records, and writes one new archive JSON.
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
SOURCE = 'src/models/architecture_development.jl'
INPUT = 'test/fixtures/categorical_profile_replay/merisier_stage2/input.fpa'
INPUT_SHA = 'cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a'
METRICS = ('seconds', 'compile_seconds', 'recompile_seconds', 'allocated_bytes',
           'allocation_count', 'gc_seconds')
SCOPES = ('public_generate_plant', 'simulation')


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def js(path):
    return json.loads(Path(path).read_text())


def toml(path):
    return tomllib.loads(Path(path).read_text())


def summary(rows):
    return {key: {'median': statistics.median(row[key] for row in rows),
                  'min': min(row[key] for row in rows),
                  'max': max(row[key] for row in rows),
                  'samples': [row[key] for row in rows]} for key in METRICS}


def percent_change(before, after):
    return {key: 100 * (after[key]['median'] / before[key]['median'] - 1)
            if before[key]['median'] else None for key in METRICS}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--run-prefix', default='repeat2',
                        help='Run folder prefix, default repeat2; the failed original repeat is retained separately')
    args = parser.parse_args()
    if not re.fullmatch(r'repeat[0-9]*', args.run_prefix):
        raise ValueError('Run prefix must be repeat followed optionally by decimal digits')
    run_prefix = args.run_prefix
    output = args.output.resolve()
    if not output.is_relative_to(ARCHIVE):
        raise ValueError('Receipt must remain in external archive')
    if output.exists():
        raise FileExistsError(output)
    required = ('source-before.json', 'source-unchanged.json', 'launch-args.json',
                'close-result.json', 'process.log', 'repeat.toml')
    for phase in ('before', 'after'):
        folder = ARCHIVE / f'{run_prefix}-{phase}-merisier'
        missing = [name for name in required if not (folder / name).is_file()]
        if missing:
            raise SystemExit(f'PENDING {folder.name}: {missing}; no receipt written')
    checks, pins, processes, loaded, original = [], {}, {}, {}, {}

    def check(label, passed, detail=None):
        checks.append({'name': label, 'passed': bool(passed),
                       **({'detail': detail} if detail is not None else {})})
        if not passed:
            raise AssertionError((label, detail))

    def bind(path):
        pins[str(path)] = sha(path)
        return pins[str(path)]

    def verify_rng(state, label):
        rng = state['rng_state']
        raw = bytes.fromhex(rng['serialized_hex'])
        check(label + '.exact_rng_serialization_valid', hashlib.sha256(raw).hexdigest()
              == rng['sha256'] and len(raw) == rng['byte_count']
              and rng['julia_version'] == '1.13.1' and rng['type'] == 'Random.Xoshiro')

    driver_change = None
    driver_change_path = ARCHIVE / 'resume-driver-change.json'
    if run_prefix == 'repeat2':
        driver_change = js(driver_change_path)
        old_driver_path = ARCHIVE / 'repeat-interrupted-driver.jl'
        old_snapshot = js(ARCHIVE / 'repeat-before-merisier/source-before.json')
        check('interrupted_driver_bytes_preserved', sha(old_driver_path)
              == driver_change['old_sha256'] == old_snapshot['driver_sha256'])
        check('repaired_driver_differs_from_interrupted',
              driver_change['old_sha256'] != driver_change['new_sha256'])
        bind(driver_change_path)
        bind(old_driver_path)

    original_receipt_path = ARCHIVE / 'measurements-independent.json'
    main_receipt = js(original_receipt_path)
    check('original_measurement_audit_passed', main_receipt['all_checks_passed'] is True
          and main_receipt['measurement_comparisons_status'] == 'all_exact_comparisons_passed')
    bind(original_receipt_path)
    check('performance_input_still_pinned', sha(REPO / INPUT) == INPUT_SHA)
    bind(REPO / INPUT)

    for phase in ('before', 'after'):
        name = f'{run_prefix}-{phase}-merisier'
        folder = ARCHIVE / name
        snap = js(folder / 'source-before.json')
        stable = js(folder / 'source-unchanged.json')
        closed = js(folder / 'close-result.json')
        text = ' '.join(row.get('text', '') for row in closed['result']['content'])
        report = toml(folder / 'repeat.toml')
        log = (folder / 'process.log').read_text()
        check(name + '.closed_clean', all(re.search(pattern, text) for pattern in (
            r'\brunning = false\b', r'\bexitcode = 0\b',
            r'\btermsignal = 0\b', r'\btimed_out = false\b')))
        check(name + '.driver_finished', 'REPEAT_COMPLETE elapsed_seconds=' in log)
        elapsed_match = re.search(r'REPEAT_COMPLETE elapsed_seconds=([0-9.eE+-]+)', log)
        check(name + '.driver_elapsed_within_hard_budget', elapsed_match is not None
              and 0 < float(elapsed_match[1]) < 240)
        check(name + '.snapshot_stable', stable['status'] == 'unchanged'
              and stable['driver_unchanged'] is True
              and stable['file_count'] == len(snap['sha256'])
              and stable['before_sha256'] == sha(folder / 'source-before.json'))
        check(name + '.driver_bytes_bound', sha(snap['driver']) == snap['driver_sha256'])
        if driver_change is not None:
            check(name + '.repaired_driver_matches_recorded_change',
                  snap['driver_sha256'] == driver_change['new_sha256'])
        launch = js(folder / 'launch-args.json')['e']
        flags_match = re.search(r'Cmd\(vcat\(Base.julia_cmd\(\).exec,(\[[^\]]*\])\)\)', launch)
        check(name + '.actual_flags_bound', flags_match is not None
              and json.loads(flags_match[1]) == snap['flags'] and 'Timer(240)' in launch)
        check(name + '.optimized_single_thread_mode', all(flag in snap['flags'] for flag in (
            '--startup-file=no', '--threads=1', '--gcthreads=1', '--compile=yes', '-O2'))
              and '--inline=no' not in snap['flags'])
        check(name + '.complete_case', report['status'] == 'complete'
              and report['profile'] == 'merisier' and report['stage'] == 2 and report['seed'] == 1
              and report['warm_samples_per_scope'] == 11
              and report['hard_seconds'] == 240 and report['soft_seconds_after_include'] == 210)
        provenance = report['provenance']
        check(name + '.runtime_identity', provenance['julia_version'] == '1.13.1'
              and provenance['threads'] == provenance['blas_threads'] == 1
              and provenance['opt_level'] == 2 and provenance['inline_enabled'] == 1
              and provenance['compile_enabled'] == 1
              and provenance['package_root'] == str(REPO)
              and provenance['active_project'] == str(REPO / 'test/Project.toml'))
        check(name + '.provenance_files_bound', all(snap['sha256'][key] == value
              for key, value in provenance['source_files'].items()))
        check(name + '.harness_and_project_bound',
              sha(REPO / 'benchmark/perf1_baseline.jl') == provenance['harness_sha256']
              and snap['sha256']['test/Project.toml'] == provenance['active_project_sha256'])

        main_folder = ARCHIVE / f'{phase}-merisier'
        main_snapshot = js(main_folder / 'source-before.json')
        main_report_path = main_folder / 'stage2.toml'
        main_report = toml(main_report_path)
        check(name + '.original_report_bound_by_main_audit', main_receipt['artifact_sha256'][
            str(main_report_path)] == sha(main_report_path))
        check(name + '.source_matches_original_revision',
              {key: value for key, value in snap['sha256'].items() if key.startswith('src/')}
              == {key: value for key, value in main_snapshot['sha256'].items() if key.startswith('src/')})
        check(name + '.same_package_versions_as_original',
              provenance['package_versions'] == main_report['provenance']['package_versions'])
        check(name + '.same_machine_as_original', provenance['machine']
              == main_report['provenance']['machine'] and provenance['cpu']
              == main_report['provenance']['cpu'])
        check(name + '.original_input_matches', main_report['input_path'] == INPUT
              and main_report['input_sha256'] == INPUT_SHA)
        check(name + '.harness_and_dependency_inputs_match_original', all(
            snap['sha256'][key] == value for key, value in main_snapshot['sha256'].items()
            if key.startswith('benchmark/') or key.endswith(('Project.toml', 'Manifest.toml'))))
        baseline = main_report['public_repetitions'][0]['state']
        output_sha = main_report['public_repetitions'][0]['output_sha256']
        rows = report['measurements']
        if run_prefix == 'repeat2':
            partial_path = folder / 'repeat.partial.toml'
            partial = toml(partial_path)
            check(name + '.last_checkpoint_matches_completed_rows',
                  partial['status'] == 'running' and partial['measurements'] == rows)
            bind(partial_path)
            markers = re.findall(r'REPEAT_SAMPLE_COMPLETE scope=([^ ]+) iteration=(\d+)', log)
            check(name + '.all_twenty_four_progress_markers',
                  markers == [(scope, str(i)) for scope in SCOPES for i in range(12)])
        check(name + '.twenty_four_rows', len(rows) == 24
              and set(row['scope'] for row in rows) == set(SCOPES))
        timings, originals = {}, {}
        for scope in SCOPES:
            selected = [row for row in rows if row['scope'] == scope]
            check(name + '.' + scope + '.iterations_and_labels',
                  [row['iteration'] for row in selected] == list(range(12))
                  and selected[0]['sample_kind'] == 'discarded_warmup'
                  and all(row['sample_kind'] == 'warm_fresh_state' for row in selected[1:]))
            for row in selected:
                label = f'{name}.{scope}.{row["iteration"]}'
                verify_rng(row['state'], label)
                check(label + '.state_and_outputs_exactly_match_original',
                      row['state'] == baseline and row['output_sha256'] == output_sha)
                check(label + '.metrics_finite_nonnegative', all(
                    isinstance(row[key], (int, float)) and math.isfinite(row[key]) and row[key] >= 0
                    for key in METRICS))
                if row['iteration'] > 0:
                    check(label + '.warm_compile_and_recompile_zero',
                          row['compile_seconds'] == row['recompile_seconds'] == 0)
            timings[scope] = {'discarded_warmup': selected[0], 'warm': summary(selected[1:])}
            original_rows = [row for row in main_report['measurements']
                             if row['phase'] == scope and row['iteration'] > 0]
            check(name + '.' + scope + '.original_five_warm_samples_retained', len(original_rows) == 5)
            originals[scope] = summary(original_rows)
        original[phase] = originals
        loaded[phase] = {'report': report, 'snapshot': snap, 'timings': timings}
        processes[name] = {'closure': text, 'status': 'closed_clean_complete',
                           'driver_sha256': snap['driver_sha256'], 'flags': snap['flags'],
                           'source_sha256': snap['sha256'][SOURCE],
                           'snapshot_file_count': len(snap['sha256']),
                           'elapsed_seconds_after_include': float(elapsed_match[1]),
                           'provenance': provenance, 'timings': timings}
        for relative in required:
            bind(folder / relative)
        for relative in ('source-before.json', 'stage2.toml'):
            bind(main_folder / relative)
        bind(snap['driver'])

    a, b = loaded['before'], loaded['after']
    check('repeat_driver_and_flags_identical', a['snapshot']['driver_sha256']
          == b['snapshot']['driver_sha256'] and a['snapshot']['flags'] == b['snapshot']['flags'])
    common = set(a['snapshot']['sha256']) & set(b['snapshot']['sha256'])
    changed = sorted(key for key in common if a['snapshot']['sha256'][key]
                     != b['snapshot']['sha256'][key])
    added = sorted(set(b['snapshot']['sha256']) - set(a['snapshot']['sha256']))
    removed = sorted(set(a['snapshot']['sha256']) - set(b['snapshot']['sha256']))
    check('repeat_only_architecture_source_changed', changed == [SOURCE], changed)
    check('repeat_no_removed_snapshot_inputs', not removed, removed)
    check('repeat_cross_revision_every_state_and_output_exact', all(
        left['state'] == right['state'] and left['output_sha256'] == right['output_sha256']
        for left, right in zip(a['report']['measurements'], b['report']['measurements'])))
    comparisons = {}
    for scope in SCOPES:
        old, new = a['timings'][scope]['warm'], b['timings'][scope]['warm']
        comparisons[scope] = {'repeat_before': old, 'repeat_after': new,
                             'repeat_median_change_percent': percent_change(old, new),
                             'original_before': original['before'][scope],
                             'original_after': original['after'][scope],
                             'original_median_change_percent': percent_change(
                                 original['before'][scope], original['after'][scope])}
    failed_attempt = None
    failed_folder = ARCHIVE / 'repeat-before-merisier'
    if run_prefix != 'repeat' and (failed_folder / 'process.log').is_file():
        failed_log = (failed_folder / 'process.log').read_text()
        failed_attempt = {
            'folder': str(failed_folder),
            'status': ('signal15_no_completed_measurement_receipt'
                       if 'signal 15' in failed_log and not (failed_folder / 'repeat.toml').exists()
                       else 'retained_prior_attempt_read_raw_receipts'),
            'completed_measurement_report_present': (failed_folder / 'repeat.toml').exists(),
            'completion_marker_present': 'REPEAT_COMPLETE' in failed_log,
            'source_guard_present': (failed_folder / 'source-unchanged.json').exists(),
            'closure_present': (failed_folder / 'close-result.json').exists(),
            'included_in_timing_summaries': False,
            'limitation': 'Signal-time stack contains compiler inlining/type inference. No complete timed result is available; this attempt is neither a successful repeat nor evidence of a growth runtime regression.',
        }
        if failed_attempt['closure_present']:
            failed_attempt['closure'] = js(failed_folder / 'close-result.json')
        for relative in ('process.log', 'source-before.json', 'launch-args.json',
                         'launch-result.json', 'source-unchanged.json', 'close-result.json'):
            if (failed_folder / relative).is_file():
                bind(failed_folder / relative)
    result = {
        'schema_version': 1, 'status': 'passed_independent_merisier_stage2_repeat',
        'run_prefix': run_prefix,
        'driver_change': driver_change,
        'failed_original_supplemental_attempt': failed_attempt,
        'created_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(),
        'executed_julia': False, 'modified_project_files': False,
        'method': 'Retained JSON/TOML/SHA256 only; one supplemental bounded clean process pair; 24 records per revision: one discarded warmup and 11 fresh timed repetitions per public/growth scope. All copied full RNG/state/output records compare exactly against the original main measurement records.',
        'original_results_retained_separately': True,
        'comparisons': comparisons, 'processes': processes,
        'source_snapshot_differences': {'changed': changed, 'added': added, 'removed': removed},
        'artifact_sha256': pins, 'check_count': len(checks), 'all_checks_passed': True,
        'checks': checks, 'script_sha256': sha(__file__),
        'limits': [
            'This supplemental pair was selected after the original five-sample pair showed a Merisier stage2 growth regression. Both original and repeat distributions remain visible; no pooled favorable-only conclusion is authorized.',
            'One additional successful serial process pair after a failed orchestration attempt, pre-existing package caches, no confidence intervals or portable performance guarantee. The incomplete attempt is retained and excluded because it produced no complete result, not because its timings were unfavorable.',
            'All 11 warm rows per scope are included; the declared first row per scope is discarded regardless of timing. No profiler or retained-size traversal in the supplemental driver. Repaired driver uses Base.invokelatest barriers to avoid driver compilation; identical dispatch overhead is included for both supplemental revisions, while original main timings used their original harness. These are separate descriptive process pairs, not pooled interchangeable samples.',
            'Growth timer covers advance_to! on a newly built model; public timer includes parameter parsing/build/growth. State/output/RNG controls and explicit pre-operation GC are outside timers; GC during operation remains inside.',
            'Same-version serialized ordinary Xoshiro and selected semantic/output hashes are checked. Supplemental run does not add all-bud projection or heap-alias comparisons; main run owns complete bud projection evidence.',
            'Source-stability receipts assert files unchanged during each child. Original candidate/baseline source bindings come from original source snapshots; source bytes are not reconstructed by this audit.',
            'No native prescribed-uniform replay, global-test or scientific parity conclusion is inferred from these timing records.',
        ],
    }
    output.write_text(json.dumps(result, indent=2, sort_keys=True) + '\n')
    print(json.dumps({'path': str(output), 'sha256': sha(output), 'checks': len(checks),
                      'status': result['status'], 'run_prefix': run_prefix,
                      'failed_original_supplemental_attempt': failed_attempt,
                      'original_results_retained_separately': True}, indent=2))
    for scope, comparison in comparisons.items():
        print(scope + ':')
        for pair in ('original', 'repeat'):
            before, after = comparison[pair + '_before'], comparison[pair + '_after']
            print('  ' + pair + ': ' + ' -> '.join(
                f'{x["seconds"]["median"]*1000:.3f} ms [{x["seconds"]["min"]*1000:.3f},{x["seconds"]["max"]*1000:.3f}], '
                f'{x["allocated_bytes"]["median"]:,.0f} bytes, {x["allocation_count"]["median"]:,.0f} allocations, '
                f'compile [{x["compile_seconds"]["min"]:.6g},{x["compile_seconds"]["max"]:.6g}] s'
                for x in (before, after)))


if __name__ == '__main__':
    main()
