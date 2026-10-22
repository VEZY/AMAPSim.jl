#!/usr/bin/env python3
"""Read-only retained-data audit of the bounded interactive-growth pilot.

No Julia, GL or benchmark execution. A successful receipt is written only after
its Kaimon child is closed cleanly and both measurement/UI reports are complete.
"""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import math
import os
import re
import statistics
import struct
import subprocess
import tomllib

ARCHIVE = Path(__file__).resolve().parent
REPO = Path('/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl')
BASELINE = '1ec8b1b1befba4554f8b26c146fef7ca156c53e7'
PROFILES = ('rauh', 'merisier')
HORIZONS = [i / 4 for i in range(13)]
METRICS = ('seconds', 'compile_seconds', 'recompile_seconds', 'allocated_bytes',
           'allocation_count', 'gc_seconds')
CORE_PHASES = ('simulation', 'snapshot_copy', 'geometry', 'mesh', 'cpu_buffers')
OTHER_PHASES = ('engine_call_including_nested_core_phases', 'publication_call',
                'publisher_reported_phase', 'synchronized_render_and_readback')
SUMMARY_PHASES = CORE_PHASES + ('publication_call', 'synchronized_render_and_readback')
ALLOWED_BASELINE_CHANGES = {'ROADMAP.md', 'docs/src/65-interactive-visualization.md'}
EXPECTED_UI_LABELS = [
    'Step button advances one complete target',
    'history selects published frame',
    'history does not rewind live model',
    'history preserves architecture RNG',
    'playback reuses one plot',
    'ten queued requests coalesce to latest',
    'stale generation cannot publish',
    *[f'reset {i} {label}' for i in range(1, 6)
      for label in ('keeps plot count', 'frame bound', 'metric bound')],
    'pause stops at completed boundary',
    'pause acknowledges playback flag',
    'worker terminates cleanly',
    'listeners disconnected',
    'screen closed without reuse',
]


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def js(path):
    return json.loads(Path(path).read_text())


def toml(path):
    return tomllib.loads(Path(path).read_text())


def rpc_text(path):
    return ' '.join(item.get('text', '') for item in js(path)['result']['content'])


def rpc_status(path):
    text = rpc_text(path)
    values = {}
    for field in ('running', 'exitcode', 'termsignal', 'timed_out'):
        match = re.search(r'\b' + field + r'\s*=\s*(true|false|-?\d+)\b', text)
        if match is None:
            raise ValueError((str(path), 'missing closure status', field, text))
        value = match[1]
        values[field] = value == 'true' if value in ('true', 'false') else int(value)
    return values


def png_dimensions(path):
    data = Path(path).read_bytes()
    if data[:8] != b'\x89PNG\r\n\x1a\n' or data[12:16] != b'IHDR':
        raise ValueError(('invalid PNG header', str(path)))
    return list(struct.unpack('>II', data[16:24]))


def phase(row, name):
    return row['core_phases'][name] if name in CORE_PHASES else row[name]


def metric_summary(rows):
    return {key: {'median': statistics.median(row[key] for row in rows),
                  'min': min(row[key] for row in rows),
                  'max': max(row[key] for row in rows)} for key in METRICS}


def seconds_summary(values):
    return {'median': statistics.median(values), 'min': min(values), 'max': max(values)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--run-dir', default='measurements-final',
                        help='Final current-source pilot folder inside this archive')
    parser.add_argument('--controller-run-dir', default='controller-tests-final',
                        help='Final current-source standalone controller-test folder')
    parser.add_argument('--expected-controller-tests', type=int,
                        help='Optional exact assertion count; otherwise parse successful summary, minimum 146')
    args = parser.parse_args()
    output = args.output.resolve()
    if not output.is_relative_to(ARCHIVE):
        raise ValueError('Audit receipt must remain in this external archive')
    if output.exists():
        raise FileExistsError(output)
    folder = (ARCHIVE / args.run_dir).resolve()
    test_folder = (ARCHIVE / args.controller_run_dir).resolve()
    if not folder.is_relative_to(ARCHIVE) or not test_folder.is_relative_to(ARCHIVE):
        raise ValueError('Run folders must remain inside this archive')
    required = ('source-before.json', 'launch-args.json', 'launch-result.json',
                'close-result.json', 'process.log', 'measurements.toml',
                'ui-validation.toml', 'rauh-stage3.png', 'merisier-stage3.png')
    missing = [name for name in required if not (folder / name).is_file()]
    if missing:
        raise SystemExit(f'PENDING: measurement child/evidence incomplete: {missing}; no receipt written')
    closed = rpc_status(folder / 'close-result.json')
    if closed != dict(running=False, exitcode=0, termsignal=0, timed_out=False):
        raise SystemExit(f'NOT ACCEPTED: child did not close cleanly: {closed}; no successful receipt written')
    report = toml(folder / 'measurements.toml')
    ui = toml(folder / 'ui-validation.toml')
    if report.get('status') != 'complete' or ui.get('status') != 'passed':
        raise SystemExit('PENDING/FAILED: measurement or UI report incomplete; no successful receipt written')

    checks, pins = [], {}

    def check(label, condition, detail=None):
        checks.append({'name': label, 'passed': bool(condition),
                       **({'detail': detail} if detail is not None else {})})
        if not condition:
            raise AssertionError((label, detail))

    def bind(path):
        path = Path(path)
        pins[str(path)] = sha(path)
        return pins[str(path)]

    def metric_check(value, label):
        check(label + '.finite_nonnegative_metrics', all(
            isinstance(value[key], (int, float)) and not isinstance(value[key], bool)
            and math.isfinite(value[key]) and value[key] >= 0 for key in METRICS))

    def clean(path, label):
        status = rpc_status(path)
        check(label + '.closed_clean', status == dict(
            running=False, exitcode=0, termsignal=0, timed_out=False), status)
        bind(path)
        return status

    for name in required:
        bind(folder / name)
    snapshot = js(folder / 'source-before.json')
    launch = js(folder / 'launch-args.json')['e']
    flags_match = re.search(r'Cmd\(vcat\(Base.julia_cmd\(\).exec,(\[[^\]]*\])\)\)', launch)
    check('measurement_flags_bound', flags_match is not None
          and json.loads(flags_match[1]) == snapshot['flags'])
    check('measurement_mode_optimized', all(flag in snapshot['flags'] for flag in (
        '--startup-file=no', '--threads=1', '--gcthreads=1', '--compile=yes', '-O2'))
          and '--inline=no' not in snapshot['flags'] and 'Timer(600)' in launch)
    check('wrapper_driver_unchanged', sha(snapshot['driver']) == snapshot['driver_sha256'])
    bind(snapshot['driver'])
    wrapper = Path(snapshot['driver']).read_text()
    helper = ARCHIVE / 'ui-validation.jl'
    check('wrapper_invokes_retained_ui_helper_after_measurement_complete',
          str(helper) in wrapper and wrapper.index('MEASUREMENT_COMPLETE')
          < wrapper.index(str(helper)) < wrapper.index('PERF3_DRIVER_COMPLETE'))
    bind(helper)
    external_pins = snapshot.get('external_helper_sha256', {})
    check('ui_validation_helper_prelaunch_hash_present', str(helper) in external_pins)
    for path, wanted in external_pins.items():
        check('external_helper_unchanged.' + path, sha(path) == wanted)
        bind(path)
    helper_binding = {
        'path': str(helper), 'sha256': sha(helper),
        'scope': 'External UI helper SHA recorded in the final prelaunch snapshot and independently verified after clean closure.',
        'all_prelaunch_external_helper_sha256': external_pins,
    }
    source_after = {}
    for relative, wanted in snapshot['sha256'].items():
        actual = sha(REPO / relative)
        check('source_unchanged.' + relative, actual == wanted)
        source_after[relative] = actual
    check('measurement_snapshot_pins_all_example_execution_inputs', all(
        relative in snapshot['sha256'] for relative in (
            'examples/interactive_growth/Project.toml', 'examples/interactive_growth/Manifest.toml',
            'examples/interactive_growth/engine.jl', 'examples/interactive_growth/viewer.jl',
            'examples/interactive_growth/measure.jl', 'examples/interactive_growth/test_controller.jl')))
    for name in ('source-verification.json', 'source-unchanged.json'):
        if (folder / name).is_file():
            bind(folder / name)

    check('exact_profiles_and_targets', report['profile_order'] == list(PROFILES)
          and set(report['profiles']) == set(PROFILES)
          and report['targets_excluding_initial_zero'] == HORIZONS[1:]
          and report['warm_trajectories_per_profile'] == 3)
    check('runtime_identity_and_mode', report['julia_version'] == '1.13.1'
          and report['glmakie_version'] == '0.13.16' and report['makie_version'] == '0.24.16'
          and report['plantgeom_version'] == '0.20.0' and report['amapsim_version'] == '0.1.0'
          and report['threads'] == report['thread_id'] == 1
          and report['opt_level'] == 2 and report['compile_enabled'] == report['inline_enabled'] == 1
          and report['amapsim_source'] == str(REPO / 'src/AMAPSim.jl')
          and report['active_project'] == str(REPO / 'examples/interactive_growth/Project.toml'))
    check('logical_figure_size_recorded', report['figure_size_in_logical_points'] == [1100, 820])
    check('cpu_machine_metadata_present', isinstance(report['machine'], str) and report['machine']
          and isinstance(report['cpu_model'], str) and report['cpu_model'])
    check('measurement_budgets_and_elapsed',
          report['hard_process_budget_seconds_including_driver_load'] == 600
          and report['soft_budget_seconds_after_run_begins'] == 500
          and 0 < report['elapsed_seconds_after_run_begins'] < 600
          and report['elapsed_seconds_after_run_begins']
          <= report['elapsed_seconds_including_driver_load'] < 600)
    metric_check(report['package_loading'], 'package_loading')
    metric_check(report['viewer_inclusion'], 'viewer_inclusion')
    check('peak_rss_is_monotonic_positive',
          0 < report['process_cumulative_peak_rss_bytes_at_start']
          <= report['process_cumulative_peak_rss_bytes_at_end'])
    manifest_path = REPO / 'examples/interactive_growth/Manifest.toml'
    manifest = toml(manifest_path)
    manifest_versions = {}
    for name, expected in (('PlantSimEngine', '0.15.1'), ('GLMakie', '0.13.16'),
                           ('Makie', '0.24.16'), ('PlantGeom', '0.20.0')):
        entries = manifest['deps'][name]
        check('pinned_manifest_version.' + name, len(entries) == 1 and entries[0]['version'] == expected)
        manifest_versions[name] = entries[0]['version']
    bind(manifest_path)

    rows = report['frames']
    warm = [row for row in rows if row['trajectory'] > 0]
    check('exact_104_total_and_78_warm_frames', len(rows) == 104 and len(warm) == 78)
    expected_order = [(profile, trajectory, index)
                      for profile in PROFILES for trajectory in range(4) for index in range(13)]
    check('serial_declared_profile_trajectory_frame_order',
          [(row['profile'], row['trajectory'], row['frame_index']) for row in rows] == expected_order)
    log = (folder / 'process.log').read_text()
    markers = re.findall(r'MEASURE_FRAME profile=(\w+) trajectory=(\d+) horizon=([0-9.]+)', log)
    check('all_104_frame_progress_markers', [(p, int(t), float(h)) for p, t, h in markers]
          == [(p, t, HORIZONS[i]) for p, t, i in expected_order])
    check('measurement_and_driver_completion_markers', 'MEASUREMENT_COMPLETE frames=104' in log
          and 'PERF3_DRIVER_COMPLETE seconds=' in log and 'UI_VALIDATION_COMPLETE checks=27' in log
          and log.index('MEASUREMENT_COMPLETE') < log.index('UI_VALIDATION_COMPLETE')
          < log.index('PERF3_DRIVER_COMPLETE'))
    driver_elapsed = re.search(r'PERF3_DRIVER_COMPLETE seconds=([0-9.eE+-]+)', log)
    check('entire_wrapper_including_ui_under_hard_cap', driver_elapsed is not None
          and 0 < float(driver_elapsed[1]) < 600)
    for row in rows:
        label = f'{row["profile"]}.trajectory{row["trajectory"]}.frame{row["frame_index"]}'
        index = row['frame_index']
        check(label + '.horizon_and_label', row['horizon'] == HORIZONS[index]
              and row['sample_kind'] == ('first_profile_trajectory' if row['trajectory'] == 0
                                         else 'warm_fresh_trajectory')
              and row['engine_call_scope'] == ('capture_initial_frame' if index == 0
                                                else 'advance_and_capture_frame'))
        check(label + '.physical_image_size', row['image_size'] == [820, 1100])
        check(label + '.bounded_caches_and_reset_history', row['retained_frames'] == min(index + 1, 4)
              and row['retained_metric_records'] == index + 1
              and row['retained_frames'] <= 4 and row['retained_metric_records'] <= 64)
        check(label + '.valid_counts', all(isinstance(row[key], int) and row[key] >= 0
              for key in ('node_count', 'mesh_vertices', 'mesh_faces')) and row['node_count'] > 0)
        if index == 0:
            check(label + '.empty_initial_frame', row['mesh_vertices'] == row['mesh_faces'] == 0)
        if index == 12:
            check(label + '.drawable_final_frame', row['mesh_vertices'] > 0 and row['mesh_faces'] > 0)
        check(label + '.all_core_phases', set(row['core_phases']) == set(CORE_PHASES))
        for name in CORE_PHASES + OTHER_PHASES:
            metric_check(phase(row, name), label + '.' + name)
        check(label + '.wall_durations_valid', all(
            isinstance(row[key], (int, float)) and math.isfinite(row[key]) and row[key] >= 0
            for key in ('engine_pipeline_elapsed_seconds', 'frame_pipeline_elapsed_seconds')))
        check(label + '.nested_timings_not_disjoint',
              row['engine_pipeline_elapsed_seconds'] <= row['engine_call_including_nested_core_phases']['seconds'] + 1e-6
              and row['publisher_reported_phase']['seconds'] <= row['publication_call']['seconds'] + 1e-6
              and (row['engine_call_including_nested_core_phases']['seconds']
                   + row['publication_call']['seconds'] + row['synchronized_render_and_readback']['seconds'])
              <= row['frame_pipeline_elapsed_seconds'] + 1e-6)

    independent_summaries, compilation, final_latencies, pngs = {}, {}, {}, {}
    nonzero_update_summaries, trajectory_costs = {}, {}
    for profile in PROFILES:
        metadata = report['profiles'][profile]
        selected = [row for row in rows if row['profile'] == profile]
        selected_warm = [row for row in selected if row['trajectory'] > 0]
        check(profile + '.contexts_and_capacities', metadata['frame_capacity'] == 4
              and metadata['metric_capacity'] == 64
              and metadata['first_trajectory_context'] == ('first_profile_after_package_and_viewer_loading'
                  if profile == 'rauh' else 'primed_after_prior_profile'))
        check(profile + '.observed_cache_maxima', metadata['maximum_retained_frames_observed']
              == max(row['retained_frames'] for row in selected) == 4
              and metadata['maximum_retained_metric_records_observed']
              == max(row['retained_metric_records'] for row in selected) == 13)
        metric_check(metadata['create_viewer'], profile + '.create_viewer')
        check(profile + '.opengl_context_metadata_present', set(metadata['opengl_context'])
              == {'vendor', 'renderer', 'version'} and all(
                  isinstance(value, str) and value for value in metadata['opengl_context'].values()))
        check(profile + '.four_fresh_trajectories',
              [row['trajectory'] for row in metadata['trajectories']] == list(range(4)))
        for trajectory in metadata['trajectories']:
            label = f'{profile}.trajectory{trajectory["trajectory"]}'
            check(label + '.thirteen_complete_frames', trajectory['frames_completed'] == 13)
            metric_check(trajectory['reset'], label + '.reset')
            retained = trajectory['retained_after_trajectory']
            check(label + '.retained_size_scope_and_bounds',
                  retained['controller_summarysize_bytes_including_owned_runtime'] > 0
                  and retained['retained_frames'] == 4 and retained['retained_metric_records'] == 13
                  and retained['process_cumulative_peak_rss_bytes'] > 0)
        cleanup = metadata['cleanup']
        check(profile + '.viewer_cleanup_completed', cleanup.get('viewer_close') == 'completed'
              and cleanup.get('worker_task_done') in ('unavailable', True)
              and not cleanup.get('worker_task_failed', False))
        diagnostic = metadata['diagnostic_stage3_png']
        image_path = Path(diagnostic['path']).resolve()
        check(profile + '.diagnostic_png_outside_frame_timers', image_path == folder / f'{profile}-stage3.png'
              and diagnostic['horizon'] == 3.0 and diagnostic['outside_all_frame_timers'] is True
              and 'may render again' in diagnostic['scope'])
        dimensions = png_dimensions(image_path)
        check(profile + '.valid_png_dimensions', all(value > 0 for value in dimensions))
        pngs[profile] = {'path': str(image_path), 'dimensions_width_height': dimensions,
                         'sha256': sha(image_path), 'scope': diagnostic['scope']}
        profile_summaries = {}
        for horizon in HORIZONS:
            current = [row for row in selected_warm if row['horizon'] == horizon]
            check(f'{profile}.horizon{horizon}.three_warm_trajectories', len(current) == 3)
            computed = {}
            for name in SUMMARY_PHASES:
                computed[name] = {'samples': 3, **metric_summary([phase(row, name) for row in current])}
                check(f'{profile}.horizon{horizon}.{name}.reported_summary_exact',
                      report['warm_summaries_by_profile_and_horizon'][profile][str(horizon)][name]
                      == computed[name])
            profile_summaries[str(horizon)] = computed
            # Count reproducibility is a consistency check, not a full state/RNG proof.
            check(f'{profile}.horizon{horizon}.repeat_counts_equal', len({
                (row['node_count'], row['mesh_vertices'], row['mesh_faces']) for row in current}) == 1)
        independent_summaries[profile] = profile_summaries
        compilation[profile] = {}
        for name in CORE_PHASES + OTHER_PHASES:
            records = [{key: row[key] for key in ('trajectory', 'frame_index', 'horizon')}
                       | {key: phase(row, name)[key] for key in ('compile_seconds', 'recompile_seconds')}
                       for row in selected_warm]
            compilation[profile][name] = {
                'samples': len(records),
                'compile_seconds_sum': sum(row['compile_seconds'] for row in records),
                'recompile_seconds_sum': sum(row['recompile_seconds'] for row in records),
                'nonzero_records': [row for row in records if row['compile_seconds'] or row['recompile_seconds']],
                'all_records': records,
            }
        last = [row for row in selected_warm if row['horizon'] == 3.0]
        final_latencies[profile] = {name: metric_summary([phase(row, name) for row in last])
                                    for name in SUMMARY_PHASES}
        final_latencies[profile]['frame_pipeline_elapsed_seconds'] = seconds_summary(
            [row['frame_pipeline_elapsed_seconds'] for row in last])
        final_latencies[profile]['counts'] = {key: last[0][key]
            for key in ('node_count', 'mesh_vertices', 'mesh_faces')}
        final_latencies[profile]['simulation_scope'] = {
            'from_horizon': 2.75, 'to_horizon': 3.0,
            'meaning': 'Only this last incremental advance; never the cost of generating a whole stage3 plant.',
        }
        updates = [row for row in selected_warm if row['frame_index'] > 0]
        check(profile + '.exact_36_warm_incremental_updates', len(updates) == 36)
        nonzero_update_summaries[profile] = {
            'samples': len(updates),
            'scope': 'All36 nonzero-target warm updates (three fresh trajectories,12 advances each), with no initial-zero captures; a mixture of declared horizons, not independent process replications.',
            'phases': {name: metric_summary([phase(row, name) for row in updates])
                       for name in SUMMARY_PHASES},
            'frame_pipeline_elapsed_seconds': seconds_summary(
                [row['frame_pipeline_elapsed_seconds'] for row in updates]),
        }
        trajectory_costs[profile] = []
        for trajectory in range(1, 4):
            current = [row for row in selected_warm if row['trajectory'] == trajectory]
            current_updates = [row for row in current if row['frame_index'] > 0]
            def sum_metrics(observations):
                return {name: {key: sum(phase(row, name)[key] for row in observations)
                               for key in METRICS} for name in SUMMARY_PHASES}
            trajectory_costs[profile].append({
                'trajectory': trajectory, 'from_horizon': 0.0, 'to_horizon': 3.0,
                'nonzero_update_count': len(current_updates), 'initial_capture_count': 1,
                'phase_sums_12_nonzero_updates': sum_metrics(current_updates),
                'phase_sums_13_frames_including_initial_capture': sum_metrics(current),
                'frame_pipeline_seconds_sum_12_nonzero_updates': sum(
                    row['frame_pipeline_elapsed_seconds'] for row in current_updates),
                'frame_pipeline_seconds_sum_13_frames_including_initial_capture': sum(
                    row['frame_pipeline_elapsed_seconds'] for row in current),
                'scope': 'Sums across a complete fresh0-to3 trajectory; exclude resets, checkpoint I/O, retained-size traversal, PNG export and deliberate UI pacing. Nested engine_call timings are not added to core phases.',
            })

    check('ui_report_passed_all_27_expected_checks', ui['status'] == 'passed'
          and ui['check_count'] == len(ui['checks']) == len(EXPECTED_UI_LABELS) == 27
          and ui['checks'] == EXPECTED_UI_LABELS)
    check('ui_short_reset_memory_observations', len(ui['reset_controller_summarysize_bytes']) == 5
          and all(isinstance(value, int) and value > 0 for value in ui['reset_controller_summarysize_bytes']))

    test_status = clean(test_folder / 'close-result.json', 'final_controller_tests')
    test_snapshot = js(test_folder / 'source-before.json')
    test_verification_path = test_folder / 'source-verification.json'
    test_verification = js(test_verification_path) if test_verification_path.is_file() else None
    test_log = (test_folder / 'process.log').read_text()
    test_summary = re.search(r'Interactive growth controller\s*\|\s*(\d+)\s+(\d+)\s+([0-9.]+)s', test_log)
    check('final_controller_successful_test_summary', test_summary is not None
          and test_summary[1] == test_summary[2] and int(test_summary[1]) >= 146
          and 'ERROR:' not in test_log and 'Test Failed' not in test_log)
    test_count = int(test_summary[1])
    if args.expected_controller_tests is not None:
        check('final_controller_exact_requested_assertion_count', test_count == args.expected_controller_tests)
    check('final_controller_driver_exists_and_bound', sha(test_snapshot['driver']) == test_snapshot['driver_sha256'])
    check('corrected_test_driver_bound', sha(test_snapshot['driver']) == test_snapshot['driver_sha256'])
    test_differences = sorted(relative for relative, wanted in test_snapshot['sha256'].items()
                              if sha(REPO / relative) != wanted)
    check('final_tests_loaded_inputs_stable', set(test_differences)
          <= {'examples/interactive_growth/measure.jl'}, test_differences)
    if test_verification is not None:
        check('final_tests_parent_source_guard', test_verification['tested_sources_unchanged'] is True
              and test_verification['driver_sha256'] == test_snapshot['driver_sha256'])
        bind(test_verification_path)
    final_test_guard_path = test_folder / 'source-unchanged.json'
    if final_test_guard_path.is_file():
        final_test_guard = js(final_test_guard_path)
        check('final_tests_closure_source_guard_bound', final_test_guard['status'] == 'unchanged'
              and final_test_guard['driver_unchanged'] is True
              and final_test_guard['input_count'] == len(test_snapshot['sha256'])
              and final_test_guard['before_sha256'] == sha(test_folder / 'source-before.json'))
        bind(final_test_guard_path)
    else:
        check('final_tests_have_parent_source_guard', test_verification is not None)
    for relative in ('examples/interactive_growth/engine.jl', 'examples/interactive_growth/test_controller.jl'):
        check('final_tests_match_final_measurement_source.' + relative,
              test_snapshot['sha256'][relative] == snapshot['sha256'][relative])
    for name in ('source-before.json', 'launch-args.json', 'launch-result.json', 'process.log'):
        bind(test_folder / name)

    prior_test_folder = ARCHIVE / 'controller-tests2'
    prior_test_status = clean(prior_test_folder / 'close-result.json', 'prior_146_controller_tests')
    prior_test_log = (prior_test_folder / 'process.log').read_text()
    prior_test_snapshot = js(prior_test_folder / 'source-before.json')
    check('prior_146_controller_summary_retained', re.search(
        r'Interactive growth controller\s*\|\s*146\s+146\s+[0-9.]+s', prior_test_log) is not None)
    for name in ('source-before.json', 'source-verification.json', 'launch-args.json',
                 'launch-result.json', 'process.log'):
        bind(prior_test_folder / name)

    failed_folder = ARCHIVE / 'controller-tests'
    failed_status = rpc_status(failed_folder / 'close-result.json')
    failed_snapshot = js(failed_folder / 'source-before.json')
    failed_log = (failed_folder / 'process.log').read_text()
    failed_driver = failed_folder / 'test_controller.jl'
    check('earlier_test_attempt_retained_as_failed', failed_status == dict(
        running=False, exitcode=1, termsignal=0, timed_out=False)
          and '140 passed, 0 failed, 2 errored, 0 broken' in failed_log
          and 'Expression evaluated to non-Boolean' in failed_log and 'Value: missing' in failed_log)
    check('earlier_test_driver_copy_bound', sha(failed_driver) == failed_snapshot['driver_sha256'])
    for name in ('source-before.json', 'launch-args.json', 'launch-result.json',
                 'close-result.json', 'process.log', 'test_controller.jl'):
        bind(failed_folder / name)

    smoke_folder = ARCHIVE / 'gl-smoke'
    clean(smoke_folder / 'close-result.json', 'gl_smoke')
    smoke_log = (smoke_folder / 'process.log').read_text()
    check('gl_smoke_actual_backend_provenance', all(token in smoke_log for token in (
        'PSE=0.15.1', 'GLMakie=0.13.16', 'Makie=0.24.16', 'thread=1',
        'GL_SMOKE_COMPLETE', 'image_size=(820, 1100)', 'triangles=352')))
    smoke_snapshot = js(smoke_folder / 'source-before.json')
    check('gl_smoke_driver_unchanged', sha(smoke_snapshot['driver']) == smoke_snapshot['driver_sha256'])
    # This was the earlier backend smoke, before the endpoint-grid patch.
    # Retain its actual source bindings without imposing final-source equality.
    smoke_source_scope = {relative: smoke_snapshot['sha256'][relative]
        for relative in ('examples/interactive_growth/engine.jl', 'examples/interactive_growth/viewer.jl')}
    for name in ('source-before.json', 'launch-args.json', 'launch-result.json', 'process.log', 'smoke.png'):
        bind(smoke_folder / name)
    bind(smoke_snapshot['driver'])

    tree = subprocess.check_output(['git', 'ls-tree', '-r', '-z', BASELINE], cwd=REPO)
    baseline_changes, baseline_count, baseline_modes = [], 0, {}
    for entry in tree.split(b'\0'):
        if not entry:
            continue
        header, raw_path = entry.split(b'\t', 1)
        mode, kind, expected_oid = header.decode().split()
        relative = os.fsdecode(raw_path)
        check('baseline_regular_blob.' + relative, kind == 'blob' and mode in ('100644', '100755', '120000'))
        path = REPO / relative
        if not path.exists() and not path.is_symlink():
            baseline_changes.append({'path': relative, 'kind': 'missing'})
            continue
        data = os.fsencode(os.readlink(path)) if mode == '120000' else path.read_bytes()
        actual_oid = hashlib.sha1(b'blob ' + str(len(data)).encode() + b'\0' + data).hexdigest()
        if actual_oid != expected_oid:
            baseline_changes.append({'path': relative, 'kind': 'content_changed',
                                     'baseline_git_blob': expected_oid, 'actual_git_blob': actual_oid})
        baseline_count += 1
        baseline_modes[mode] = baseline_modes.get(mode, 0) + 1
    check('baseline_preserved_except_authorized_documentation',
          {row['path'] for row in baseline_changes} <= ALLOWED_BASELINE_CHANGES
          and not any(row['kind'] == 'missing' for row in baseline_changes), baseline_changes)

    prior_pilot = None
    prior_folder = ARCHIVE / 'measurements'
    if folder != prior_folder and (prior_folder / 'source-before.json').is_file():
        prior_snapshot = js(prior_folder / 'source-before.json')
        prior_pilot = {
            'folder': str(prior_folder),
            'scope': 'Initial pre-endpoint-grid-fix verification, retained separately; never pooled with final pilot.',
            'included_in_final_timing_summaries': False,
            'source_sha256': prior_snapshot['sha256'],
        }
        if (prior_folder / 'close-result.json').is_file():
            prior_pilot['closure'] = rpc_status(prior_folder / 'close-result.json')
        if (prior_folder / 'measurements.toml').is_file():
            prior_report = toml(prior_folder / 'measurements.toml')
            prior_pilot['measurement_status'] = prior_report.get('status')
            prior_pilot['frame_count'] = len(prior_report.get('frames', []))
        if (prior_folder / 'ui-validation.toml').is_file():
            prior_ui = toml(prior_folder / 'ui-validation.toml')
            prior_pilot['ui_status'] = prior_ui.get('status')
            prior_pilot['ui_check_count'] = prior_ui.get('check_count')
        for filename, source_path in (
            ('engine-before-grid-fix.jl', 'examples/interactive_growth/engine.jl'),
            ('measure-before-metadata.jl', 'examples/interactive_growth/measure.jl'),
        ):
            archived_source = prior_folder / filename
            check('prior_pilot_old_source_copy_bound.' + filename,
                  sha(archived_source) == prior_snapshot['sha256'][source_path])
            bind(archived_source)
        for name in ('source-before.json', 'source-verification.json', 'source-unchanged.json',
                     'launch-args.json', 'launch-result.json', 'close-result.json', 'process.log',
                     'measurements.toml', 'ui-validation.toml', 'rauh-stage3.png', 'merisier-stage3.png'):
            if (prior_folder / name).is_file():
                bind(prior_folder / name)
    result = {
        'schema_version': 1, 'status': 'passed_independent_perf3_pilot_audit',
        'final_run_folder': str(folder), 'final_controller_test_folder': str(test_folder),
        'prior_pre_grid_fix_pilot': prior_pilot,
        'prior_gl_smoke_source_scope': smoke_source_scope,
        'created_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(),
        'executed_julia': False, 'modified_project_files': False,
        'measurement_closure': closed, 'entire_wrapper_seconds': float(driver_elapsed[1]),
        'measurement_elapsed_seconds_including_driver_load': report['elapsed_seconds_including_driver_load'],
        'measurement_elapsed_seconds_after_run_begins': report['elapsed_seconds_after_run_begins'],
        'source_snapshot_file_count': len(snapshot['sha256']),
        'post_run_source_sha256': source_after, 'external_ui_helper_binding': helper_binding,
        'manifest_versions': manifest_versions,
        'machine': report['machine'], 'cpu_model': report['cpu_model'],
        'opengl_contexts': {profile: {
            'reported': report['profiles'][profile]['opengl_context'],
            'all_query_fields_available': all(value != 'unavailable' for value
                in report['profiles'][profile]['opengl_context'].values()),
        } for profile in PROFILES},
        'frame_count': len(rows), 'warm_frame_count': len(warm),
        'independent_warm_summaries_by_profile_and_horizon': independent_summaries,
        'warm_compilation_all_phases_reported_without_zero_assumption': compilation,
        'final_horizon_3_warm_latencies': final_latencies,
        'all_36_nonzero_target_warm_update_latencies': nonzero_update_summaries,
        'three_warm_trajectory_phase_sums': trajectory_costs,
        'diagnostic_pngs': pngs,
        'ui_check_count': ui['check_count'], 'ui_checks': ui['checks'],
        'ui_reset_controller_summarysize_bytes': ui['reset_controller_summarysize_bytes'],
        'final_controller_tests': {'status': test_status, 'passed': test_count, 'failed': 0, 'errored': 0,
            'ignored_snapshot_differences_not_loaded_by_tests': test_differences},
        'prior_146_controller_tests': {'status': prior_test_status, 'passed': 146,
            'source_sha256': prior_test_snapshot['sha256'],
            'scope': 'Earlier corrected test run before endpoint-grid patch; retained historical evidence, not a claim about final source.'},
        'earlier_failed_controller_attempt': {'status': failed_status, 'passed': 140, 'failed': 0,
            'errored': 2, 'reason': 'Two non-Boolean event-table equality checks returned missing; the retained corrected test uses isequal.',
            'counted_as_success': False},
        'baseline_preservation': {'revision': BASELINE, 'existing_blobs_checked': baseline_count,
            'git_modes_observed': baseline_modes, 'authorized_changed_files': baseline_changes,
            'all_other_existing_blobs_unchanged': True},
        'artifact_sha256': pins, 'script_sha256': sha(__file__),
        'check_count': len(checks), 'all_checks_passed': True, 'checks': checks,
        'limits': [
            'This is one serial process, three warm fresh trajectories per profile after one declared first trajectory; no independent process ensemble, confidence interval or portable frame-rate guarantee.',
            'The second profile and its first trajectory are primed by earlier work; first calls do not estimate filesystem-cold or uncached startup variability.',
            'Core phases are nested inside engine_call. Publication includes synchronous callbacks, label updates, auto fit and host transfer. colorbuffer polls, renders, synchronizes and reads pixels; it is not isolated GPU time or readback-only. Nested timings are not summed as disjoint components.',
            'Final horizon3 simulation is only the 2.75-to-3 incremental step, not whole-plant generation. All 36 nonzero warm update distributions and complete 0-to-3 per-trajectory phase sums are retained alongside per-horizon tables, to expose growth bursts and geometry costs.',
            'All warm compilation/recompilation observations are retained explicitly. A nonzero counter is reported rather than silently discarded or subtracted.',
            'Measured image size is physical pixels; UI figure size is logical points. Diagnostic PNG export may render again outside measured frame scopes.',
            'Count equality across repeated frames is a consistency check only. Scientific/RNG and direct-versus-incremental geometry claims come from the separate final controller tests at their tested horizons, not all 104 measured frames. Earlier 146-assertion run and first pilot are pre-grid-fix evidence retained separately and never pooled with final timings.',
            'The UI lifecycle report exercises registered Observable callbacks with a short reset/coalescing/pause/cleanup sequence, not manual usability, long-term leak or VRAM validation. Cancellation is cooperative at completed step boundaries.',
            'Controller summarysize includes its architecture runtime. Allocation bytes are churn and Sys.maxrss is cumulative process peak, not current retained memory or GPU allocation.',
            'The final external UI validation helper is pinned separately in the prelaunch snapshot and verified after clean closure. The wrapper path and execution order are bound by the unchanged launch driver. Earlier pre-grid evidence retains its original bindings and is not recast as final-source validation.',
            'No core Julia simulation/geometry function was changed by this example; baseline preservation checks existing Git blob contents, permitting only specified documentation edits. New example/evidence additions are outside that baseline set.',
        ],
    }
    output.write_text(json.dumps(result, indent=2, sort_keys=True) + '\n')
    print(json.dumps({'path': str(output), 'sha256': sha(output), 'status': result['status'],
                      'checks': len(checks), 'frames': len(rows), 'warm_frames': len(warm),
                      'ui_checks': ui['check_count'], 'controller_tests': test_count,
                      'baseline_blobs': baseline_count,
                      'baseline_changed_files': baseline_changes}, indent=2))
    for profile, phases in final_latencies.items():
        print(profile + ' horizon3 warm median [min,max] ms:')
        for name in SUMMARY_PHASES:
            values = phases[name]['seconds']
            print(f'  {name}: {values["median"]*1000:.3f} '
                  f'[{values["min"]*1000:.3f},{values["max"]*1000:.3f}]')
        values = phases['frame_pipeline_elapsed_seconds']
        print(f'  end_to_end: {values["median"]*1000:.3f} '
              f'[{values["min"]*1000:.3f},{values["max"]*1000:.3f}]')
        nonzero = {name: len(value['nonzero_records']) for name, value in compilation[profile].items()}
        print('  warm_nonzero_compilation_records:', nonzero)
        print(profile + ' all 36 warm incremental updates median [min,max] ms:')
        for name, value in nonzero_update_summaries[profile]['phases'].items():
            values = value['seconds']
            print(f'  {name}: {values["median"]*1000:.3f} '
                  f'[{values["min"]*1000:.3f},{values["max"]*1000:.3f}]')
        print(profile + ' three complete 0-to-3 trajectory phase seconds (updates only):')
        for trajectory in trajectory_costs[profile]:
            print(' ', trajectory['trajectory'], {name: value['seconds']
                for name, value in trajectory['phase_sums_12_nonzero_updates'].items()})


if __name__ == '__main__':
    main()
