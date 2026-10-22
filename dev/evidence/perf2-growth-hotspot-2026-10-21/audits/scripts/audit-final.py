#!/usr/bin/env python3
"""Independently audit closed Kaimon functional evidence; never run Julia.

This audit requires every final functional process to be closed successfully.
Missing/incomplete evidence is a hard failure and never produces a success
receipt. The only writes are receipts under this external validation archive.
"""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import math
import re
import subprocess
import tomllib
import types

ARC = Path(__file__).resolve().parent
REPO = Path('/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl')
PUBLIC = REPO / 'dev/evidence/perf2-growth-hotspot-2026-10-21'
SOURCE = 'src/models/architecture_development.jl'
CANDIDATE_SHA = 'e97fe3c0a07dbc5123b086b4cd7a7ad11866083017ff99d9dadaefc96c91d907'
INITIAL_HEAD = 'b9cebd1a18d21bf2fa4e243e1f2fc43de37a78a3'
PARENT = ARC.parent / 'perf2-compilation-2026-10-21/audit-native-replay-reports.py'
PARENT_SHA = '2fd3a85196430832792828e7b14cda07f6e694987c74c8e91c538f903a7213b1'
PREVIOUS = REPO / 'dev/evidence/perf2-bud-copy-2026-10-21/audits/final-validation-independent.json'
EXPECTED_FOCUSED_FILES = {
    'test-axis-owned-traversal.jl', 'test-architecture-model.jl',
    'test-geometry-reconstruction.jl', 'test-primary-insertion-geometry.jl',
    'test-secondary-growth.jl', 'test-bud-state-copy.jl',
    'test-branching-ledger.jl', 'test-status-ownership.jl',
}
MEASUREMENT_AUDITOR_SHA = 'bf4662745b19c04323b1089799cf10c10bff6d157a55547426455939f422dfad'
REPEAT_AUDITOR_SHA = '99f344d19d14b65680746980c253db4178172fa69581f810db43915c0d035a13'


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def js(path):
    return json.loads(Path(path).read_text())


def rpc_text(path):
    response = js(path)
    assert 'error' not in response, ('RPC error', path)
    result = response['result']
    assert result.get('isError') is not True, ('MCP error', path)
    return ' '.join(block.get('text', '') for block in result['content'])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    if not output.is_relative_to(ARC):
        raise ValueError('Final receipt must remain in this external archive')
    if output.exists():
        raise FileExistsError(output)
    required = []
    for name in ('focused', 'global-final', 'replay-rauh', 'replay-merisier'):
        required.extend(ARC / name / file for file in (
            'launch-args.json', 'launch-result.json', 'close-result.json',
            'source-before.json', 'source-unchanged.json', 'process.log'))
    required.extend(PUBLIC / (name + '-report.toml') for name in ('rauh', 'merisier'))
    required.extend((ARC / 'initial.json', PARENT, PREVIOUS))
    required.extend(ARC / name for name in (
        'measurements-independent.json', 'repeat2-independent.json',
        'audit-measurements.py', 'audit-repeat.py'))
    required.append(PUBLIC / 'protocol.json')
    missing = [str(path) for path in required if not path.is_file()]
    if missing:
        raise SystemExit('PENDING: required closed evidence absent; no success receipt written:\n' + '\n'.join(missing))

    checks, pins = [], {}

    def check(name, passed, detail=None):
        checks.append({'name': name, 'passed': bool(passed),
                       **({'detail': detail} if detail is not None else {})})
        if not passed:
            raise AssertionError((name, detail))

    def bind(path):
        path = Path(path).resolve()
        digest = sha(path)
        pins[str(path)] = digest
        return digest

    def process(name):
        directory = ARC / name
        closure = rpc_text(directory / 'close-result.json')
        launch_result = rpc_text(directory / 'launch-result.json')
        snapshot = js(directory / 'source-before.json')
        stable = js(directory / 'source-unchanged.json')
        check(name + '.clean_close', all(fragment in closure for fragment in (
            'running = false', 'exitcode = 0', 'termsignal = 0', 'timed_out = false')))
        deadline = re.search(r'deadline_seconds = (\d+)', launch_result)
        check(name + '.controllable_bounded_child',
              deadline is not None and 0 < int(deadline[1]) <= 900
              and 'running = true' in launch_result
              and 'child_pid = ' in launch_result
              and 'parent_pid = ' in launch_result)
        check(name + '.stable_inputs_receipt', stable['status'] == 'unchanged'
              and stable['driver_unchanged'] is True
              and stable['file_count'] == len(snapshot['sha256'])
              and stable['before_sha256'] == sha(directory / 'source-before.json'))
        check(name + '.exact_candidate_source', snapshot['sha256'][SOURCE] == CANDIDATE_SHA)
        driver = Path(snapshot['driver'])
        check(name + '.correct_lot_driver', driver.parent.resolve() == PUBLIC.resolve())
        check(name + '.exact_driver', sha(driver) == snapshot['driver_sha256'])
        for relative, expected in snapshot['sha256'].items():
            check(name + '.fresh_input:' + relative,
                  (REPO / relative).is_file() and sha(REPO / relative) == expected)
        launch = js(directory / 'launch-args.json')
        session = launch.get('ses')
        check(name + '.kaimon_session', isinstance(session, str)
              and re.fullmatch(r'[0-9a-f]{8}', session) is not None)
        match = re.search(r'Cmd\(vcat\(Base.julia_cmd\(\).exec,(\[[^\]]*\])\)\)', launch['e'])
        check(name + '.actual_flags_match', match is not None
              and json.loads(match[1]) == snapshot['flags'])
        check(name + '.normal_O0_noinline', all(flag in snapshot['flags'] for flag in (
            '--compile=yes', '-O0', '--inline=no', '--threads=1', '--gcthreads=1')))
        check(name + '.driver_argument', snapshot['flags'][-1] == str(driver))
        check(name + '.explicit_test_project',
              '--project=' + str(REPO / 'test') in snapshot['flags'])
        log = (directory / 'process.log').read_text()
        check(name + '.child_source_and_project_provenance',
              'source=' + str(REPO / 'src/AMAPSim.jl') in log
              and 'project=' + str(REPO / 'test/Project.toml') in log)
        for file in ('launch-args.json', 'launch-result.json', 'close-result.json',
                     'source-before.json', 'source-unchanged.json', 'process.log'):
            bind(directory / file)
        bind(driver)
        return snapshot, {
            'directory': str(directory), 'closure': closure,
            'flags': snapshot['flags'], 'deadline_seconds': int(deadline[1]),
            'kaimon_session': session,
            'source_snapshot_sha256': sha(directory / 'source-before.json'),
            'driver_sha256': snapshot['driver_sha256'],
            'input_count': len(snapshot['sha256']),
        }, log

    def test_counts(log, prefix, expected):
        matches = list(re.finditer(
            rf'^{prefix}_TEST_COUNTS Test\.TestCounts\((true|false),\s*([0-9,\s]+),\s*"([^"\n]*)"\)$',
            log, re.M))
        check(prefix + '.one_count_record', len(matches) == 1)
        values = [int(value.strip()) for value in matches[0][2].split(',')]
        check(prefix + '.eight_explicit_count_fields', len(values) == 8)
        totals = {key: values[index] + values[index + 4]
                  for index, key in enumerate(('pass', 'fail', 'error', 'broken'))}
        check(prefix + '.expected_pass_only', totals == {
            'pass': expected, 'fail': 0, 'error': 0, 'broken': 0}, totals)
        check(prefix + '.single_complete_no_failure',
              len(re.findall(rf'^{prefix}_TEST_COMPLETE ', log, re.M)) == 1
              and not re.search(rf'^{prefix}_TEST_FAILED ', log, re.M))
        return {'direct': values[:4], 'nested': values[4:], 'total': totals,
                'summary_test_time': matches[0][3]}

    def completion_metrics(log, prefix, process_receipt):
        markers = re.findall(rf'^{prefix}_TEST_COMPLETE (.*)$', log, re.M)
        check(prefix + '.one_completion_metrics_record', len(markers) == 1)
        values = {key: float(value) for key, value in
                  re.findall(r'\b([a-z_]+)=([0-9.eE+-]+)(?=\s|$)', markers[0])}
        required_fields = {'seconds', 'allocated_bytes', 'gc_seconds', 'elapsed_seconds'}
        check(prefix + '.complete_finite_timing_fields', required_fields <= values.keys()
              and all(math.isfinite(values[key]) and values[key] >= 0
                      for key in required_fields))
        check(prefix + '.bounded_elapsed_runner_time',
              values['seconds'] <= values['elapsed_seconds']
              <= process_receipt['deadline_seconds'])
        return {'runner_seconds': values['seconds'],
                'driver_elapsed_seconds': values['elapsed_seconds'],
                'allocated_bytes': int(values['allocated_bytes']),
                'gc_seconds': values['gc_seconds'],
                'hard_deadline_seconds': process_receipt['deadline_seconds'],
                'qualification': 'Driver elapsed includes loading from its boot marker; the external process adds startup/closure overhead. Functional timing is not a performance benchmark.'}

    gs, gp, gl = process('global-final')
    gc = test_counts(gl, 'GLOBAL', 20408)
    gt = completion_metrics(gl, 'GLOBAL', gp)
    fs, fp, fl = process('focused')
    fc = test_counts(fl, 'FOCUSED', 2811)
    ft = completion_metrics(fl, 'FOCUSED', fp)
    check('focused.tests_stable_in_child',
          'source_test_bytes_unchanged=true' in fl)
    copied = re.findall(r'^FOCUSED_TEST_COPY file="([^"\n]+)" bytes=(\d+) sha256=([0-9a-f]{64})$', fl, re.M)
    check('focused.exact_discovery_files', len(copied) == len(EXPECTED_FOCUSED_FILES)
          and {name for name, _, _ in copied} == EXPECTED_FOCUSED_FILES)
    for name, byte_count, digest in copied:
        path = REPO / 'test' / name
        check('focused.exact_test_copy:' + name,
              path.stat().st_size == int(byte_count) and sha(path) == digest
              and fs['sha256']['test/' + name] == digest)
    new_summary = re.findall(r'^\s+test-axis-owned-traversal\.jl\s+\|\s+(\d+)\s+(\d+)\s+', fl, re.M)
    check('focused.new_40_assertions', new_summary == [('40', '40')])
    global_driver = Path(gs['driver']).read_text()
    check('global.unfiltered_package_discovery',
          'TestItemRunner.run_tests(pkgdir(AMAPSim);' in global_driver
          and 'verbose=true,testset=progress_default_testset)' in global_driver
          and 'return Test.DefaultTestSet(description;verbose)' in global_driver)
    progress = [int(value) for value in re.findall(r'^GLOBAL_TESTSET_START index=(\d+) ', gl, re.M)]
    check('global.contiguous_progress', progress == list(range(1, len(progress) + 1)))
    completed = re.search(r'^GLOBAL_TEST_COMPLETE .*testsets_started=(\d+)', gl, re.M)
    check('global.complete_progress', completed is not None and int(completed[1]) == len(progress))
    previous = js(PREVIOUS)
    old_files = set(previous['global']['test_file_containers'])
    new_files = set(re.findall(r'^GLOBAL_TESTSET_START .*kind=container .*current="([^"\n]+\.jl)"', gl, re.M))
    check('global.previous_files_plus_new_axis_traversal',
          new_files == old_files | {'test-axis-owned-traversal.jl'})
    bind(PREVIOUS)

    initial = js(ARC / 'initial.json')
    bind(ARC / 'initial.json')
    check('initial.expected_baseline', initial['head'] == INITIAL_HEAD)
    baseline_names = set(subprocess.check_output(
        ['git', 'ls-tree', '-r', '--name-only', initial['head']], cwd=REPO).decode().splitlines())
    check('initial.complete_tracked_inventory', set(initial['files']) == baseline_names)
    check('current.exact_candidate_source', sha(REPO / SOURCE) == CANDIDATE_SHA)
    changed = []
    for relative, expected in initial['files'].items():
        path = REPO / relative
        check('original_present:' + relative, path.is_file())
        if sha(path) != expected:
            changed.append(relative)
    check('only_reviewed_original_changes',
          set(changed) <= {SOURCE, 'ROADMAP.md'} and SOURCE in changed, changed)
    fixtures = {relative: digest for relative, digest in initial['files'].items()
                if relative.startswith('test/fixtures/')}
    actual_fixtures = {path.relative_to(REPO).as_posix()
                       for path in (REPO / 'test/fixtures').rglob('*') if path.is_file()}
    check('all_original_fixture_inventory_exact', set(fixtures) == actual_fixtures)
    preservation_groups = {
        'fixtures': fixtures,
        'FPA': {p: d for p, d in initial['files'].items() if p.lower().endswith('.fpa')},
        'dev_Julia_helpers': {p: d for p, d in initial['files'].items()
                             if p.startswith('dev/') and p.endswith('.jl')},
        'prior_evidence': {p: d for p, d in initial['files'].items()
                           if p.startswith('dev/evidence/')},
        'reference': {p: d for p, d in initial['files'].items() if p.startswith('reference/')},
        'parameter_sources': {p: d for p, d in initial['files'].items()
                              if p.startswith('src/parameters/')},
    }
    preserved = {}
    for group, members in preservation_groups.items():
        check('preservation.' + group + '.nonempty', bool(members))
        for relative, expected in members.items():
            check('preservation.' + group + ':' + relative, sha(REPO / relative) == expected)
        preserved[group] = len(members)

    protocol_path = PUBLIC / 'protocol.json'
    protocol = js(protocol_path)
    bind(protocol_path)
    check('protocol.exact_revisions_and_candidate',
          protocol['baseline_commit'] == INITIAL_HEAD
          and protocol['candidate_commit'] == '1351d8c977ec9306d50acae22dad8b9bc7421933'
          and protocol['candidate_source_sha256'] == CANDIDATE_SHA)
    check('protocol.main_profiles_stages_repetitions',
          protocol['profiles'] == ['rauh', 'merisier'] and protocol['stages'] == [2, 3]
          and protocol['seed'] == 1 and protocol['warm_samples_per_scope'] == 5)
    check('protocol.original_hard_and_soft_budgets',
          protocol['per_measurement_child_hard_seconds'] == 360
          and protocol['measurement_soft_seconds_after_include'] == 330
          and protocol['focused_hard_seconds'] == 240
          and protocol['native_replay_hard_seconds_each'] == 180
          and protocol['global_hard_seconds'] == 900)
    check('protocol.functional_deadlines_match',
          gp['deadline_seconds'] == protocol['global_hard_seconds']
          and fp['deadline_seconds'] == protocol['focused_hard_seconds'])
    supplemental_protocol = protocol['supplemental_merisier2']
    check('protocol.supplemental_fixed_budget_and_sampling',
          supplemental_protocol['warm_samples_per_scope'] == 11
          and supplemental_protocol['discarded_iteration'] == 0
          and supplemental_protocol['hard_seconds_each'] == 240
          and supplemental_protocol['soft_seconds_after_include'] == 210
          and supplemental_protocol['scopes'] == ['public_generate_plant', 'simulation']
          and 'do not pool' in supplemental_protocol['selection_policy'])

    performance = {}
    for filename, script_name, script_digest, status in (
        ('measurements-independent.json', 'audit-measurements.py', MEASUREMENT_AUDITOR_SHA,
         'passed_independent_growth_hotspot_measurements_with_bounded_trailing_profile_timeout'),
        ('repeat2-independent.json', 'audit-repeat.py', REPEAT_AUDITOR_SHA,
         'passed_independent_merisier_stage2_repeat'),
    ):
        report_path, script_path = ARC / filename, ARC / script_name
        report = js(report_path)
        check(filename + '.exact_auditor_script', sha(script_path) == script_digest
              and report['script_sha256'] == script_digest)
        check(filename + '.all_pass_flags', report['status'] == status
              and report['all_checks_passed'] is True
              and report['executed_julia'] is False
              and report['modified_project_files'] is False
              and report['check_count'] == len(report['checks'])
              and bool(report['checks'])
              and all(check_record['passed'] is True for check_record in report['checks']))
        check(filename + '.nonempty_artifact_bindings', bool(report['artifact_sha256']))
        for path, expected_digest in report['artifact_sha256'].items():
            check(filename + '.bound_artifact:' + path, sha(path) == expected_digest)
            bind(path)
        bind(script_path)
        bind(report_path)
        performance[filename] = {'path': str(report_path), 'sha256': sha(report_path),
                                 'status': report['status'], 'script_sha256': script_digest,
                                 'check_count': report['check_count'],
                                 'limits': report['limits']}

    measurements = js(ARC / 'measurements-independent.json')
    repeat = js(ARC / 'repeat2-independent.json')
    check('main.exact_comparisons_passed',
          measurements['measurement_comparisons_status'] == 'all_exact_comparisons_passed'
          and len(measurements['cases']) == 4
          and {(case['profile'], case['stage']) for case in measurements['cases']}
          == {('rauh', 2), ('rauh', 3), ('merisier', 2), ('merisier', 3)}
          and all(case['exact_rng_selected_state_outputs_and_full_bud_projection'] is True
                  for case in measurements['cases']))
    check('main.trailing_profiler_timeout_remains_explicit',
          measurements['all_children_closed_clean'] is False
          and measurements['all_trailing_profiles_complete'] is False
          and measurements['trailing_profile_timeout_processes'] == ['before-rauh']
          and measurements['processes']['before-rauh']['process_status']
          == 'bounded_timeout_in_trailing_profile'
          and measurements['processes']['before-rauh']['trailing_profile_hard_timeout'] is True)
    for name, process_record in measurements['processes'].items():
        check('main.' + name + '.all_timed_stages_finished',
              process_record['measurement_status'] == 'all_uninstrumented_stages_and_diagnostics_complete'
              and process_record['metadata']['hard_budget_seconds'] == 360
              and process_record['metadata']['soft_budget_seconds_after_include'] == 330)
        check('main.' + name + '.protocol_driver',
              process_record['driver_sha256'] == protocol['measurement_driver_sha256'])
    check('repeat.main_receipt_hash_binding',
          repeat['artifact_sha256'][str(ARC / 'measurements-independent.json')]
          == sha(ARC / 'measurements-independent.json'))
    check('repeat.original_results_separate',
          repeat['run_prefix'] == 'repeat2'
          and repeat['original_results_retained_separately'] is True
          and set(repeat['comparisons']) == {'public_generate_plant', 'simulation'})
    failed_repeat = repeat['failed_original_supplemental_attempt']
    check('repeat.failed_attempt_retained_excluded',
          failed_repeat['status'] == 'signal15_no_completed_measurement_receipt'
          and failed_repeat['closure_present'] is True
          and failed_repeat['completed_measurement_report_present'] is False
          and failed_repeat['completion_marker_present'] is False
          and failed_repeat['included_in_timing_summaries'] is False)
    for name, process_record in repeat['processes'].items():
        check('repeat.' + name + '.closed_clean', all(fragment in process_record['closure']
              for fragment in ('running = false', 'exitcode = 0', 'termsignal = 0', 'timed_out = false')))
        check('repeat.' + name + '.normal_O2_inlining',
              process_record['provenance']['opt_level'] == 2
              and process_record['provenance']['inline_enabled'] == 1)
    performance['measurements-independent.json'].update({
        'all_children_closed_clean': measurements['all_children_closed_clean'],
        'all_trailing_profiles_complete': measurements['all_trailing_profiles_complete'],
        'trailing_profile_timeout_processes': measurements['trailing_profile_timeout_processes'],
    })
    performance['repeat2-independent.json'].update({
        'original_results_retained_separately': True,
        'failed_original_supplemental_attempt': failed_repeat,
    })

    check('native.independent_field_auditor_exact', sha(PARENT) == PARENT_SHA)
    bind(PARENT)
    module = types.ModuleType('growth_hotspot_native_audit')
    module.__file__ = str(PARENT)
    exec(compile(PARENT.read_bytes(), str(PARENT), 'exec'), module.__dict__)
    module.ARCHIVE, module.EVIDENCE = ARC, PUBLIC
    native = {}
    for name, expected in [('rauh', (219, 414, 308, 773)), ('merisier', (123, 229, 108, 401))]:
        snapshot, receipt, log = process('replay-' + name)
        check(name + '.protocol_native_deadline',
              receipt['deadline_seconds'] == protocol['native_replay_hard_seconds_each'])
        report_path = PUBLIC / (name + '-report.toml')
        report = tomllib.loads(report_path.read_text())
        check(name + '.requested_stage2_complete',
              report['status'] == 'bounded_stage_matched'
              and report['stop_kind'] == 'requested_stage_reached'
              and report['requested_stage'] == 2
              and report['requested_stage_completed'] is True
              and report['final_state_status'] == 'compared'
              and report['final_state']['status'] == 'final_mtg_shared_state_matched')
        check(name + '.expected_counts', (
            report['matched_event_prefix'], report['consumed_uniform_count'],
            report['matched_zero_draw_prefix'], sum(report['final_state']['matched_counts'].values())) == expected)
        check(name + '.bounded_scope_not_failure',
              report['completed'] is False and report['global_parity_claim'] is False)
        check(name + '.no_declared_difference', not report.get('first_mismatch'))
        native_records = re.findall(
            r'^PROFILE_SECONDS=([0-9.eE+-]+) STATUS=bounded_stage_matched kind=requested_stage_reached events=(\d+) draws=(\d+) zero_draws=(\d+) final_state=compared first_mismatch=nothing$', log, re.M)
        check(name + '.closed_child_report_summary', len(native_records) == 1
              and tuple(int(value) for value in native_records[0][1:]) == expected[:3])
        driver_text = Path(snapshot['driver']).read_text()
        check(name + '.exact_driver_output_path',
              'open(joinpath(@__DIR__,"' + name + '-report.toml"),"w")' in driver_text)
        report_time = report_path.stat().st_mtime_ns
        check(name + '.report_written_inside_child_receipt_interval',
              (ARC / ('replay-' + name) / 'source-before.json').stat().st_mtime_ns
              <= report_time <= (ARC / ('replay-' + name) / 'close-result.json').stat().st_mtime_ns)
        component_path = ARC / (output.stem + '-native-' + name + '.json')
        check(name + '.component_not_preexisting', not component_path.exists())
        check(name + '.independent_retained_comparison_pass',
              module.audit(name, report_path, component_path) == 0)
        component = js(component_path)
        check(name + '.independent_final_state_and_no_difference',
              component['status'] == 'passed_independent_retained_data_comparison'
              and not component['mismatches']
              and component['physical_comparison']['status'] == 'final_mtg_shared_state_matched'
              and component['physical_comparison']['actual_record_count'] == expected[3]
              and component['numeric_contract']['maximum_absolute_time_delta'] == 0)
        check(name + '.component_report_binding',
              component['report']['path'] == str(report_path)
              and component['report']['sha256'] == sha(report_path))
        for path, digest in component['authenticated_reference_file_sha256'].items():
            check(name + '.authenticated_reference:' + path, sha(path) == digest)
            bind(path)
        bind(report_path)
        bind(component_path)
        native[name] = {
            'process': receipt, 'report_path': str(report_path),
            'report_sha256': sha(report_path),
            'native_audit_receipt': str(component_path), 'native_audit_sha256': sha(component_path),
            'matched_events_online_only': expected[0],
            'retained_uniform_calls_compared': expected[1],
            'retained_zero_draws_compared': expected[2],
            'retained_physical_rows_compared': expected[3],
            'independent_scalar_comparisons': component['statistics']['scalar_comparisons'],
            'maximum_absolute_time_delta': component['numeric_contract']['maximum_absolute_time_delta'],
        }

    # Recheck all pinned artifacts immediately before publishing the receipt.
    for path, digest in list(pins.items()):
        check('final_artifact_unchanged:' + path, sha(path) == digest)
    result = {
        'schema_version': 1,
        'status': 'passed_independent_final_growth_hotspot_validation_audit',
        'created_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(),
        'executed_julia': False, 'modified_project_files': False,
        'candidate_source_sha256': CANDIDATE_SHA,
        'global': {'process': gp, 'counts': gc, 'completion_metrics': gt,
                   'progress_testsets': len(progress),
                   'test_file_containers': sorted(new_files)},
        'focused': {'process': fp, 'counts': fc, 'completion_metrics': ft,
                    'new_axis_traversal_assertions': 40},
        'performance_audits': performance,
        'protocol': {'path': str(protocol_path), 'sha256': sha(protocol_path),
                     'timers': protocol['timers'], 'outside_timers': protocol['outside_timers'],
                     'geometry': protocol['geometry'], 'profiling_limit': protocol['profiling_limit'],
                     'supplemental_merisier2': supplemental_protocol},
        'native': native,
        'preservation': {'baseline_commit': initial['head'],
                         'original_file_count': len(initial['files']),
                         'intentional_changed_original_paths': changed,
                         'no_original_deletions': True, 'whole_fixture_inventory_exact': True,
                         'byte_exact_original_file_groups': preserved},
        'artifact_sha256': pins, 'script_sha256': sha(__file__),
        'checks': checks, 'check_count': len(checks),
        'all_checks_passed': all(check['passed'] for check in checks),
        'limits': [
            'Technical validation in this Julia environment does not establish exhaustive biological, later-stage, distribution or visual parity.',
            'Native event and branch fields were compared online by the Julia observers; actual event rows are not separately retained for independent Python field reinspection.',
            'Python independently compares the retained prescribed-uniform calls, zero draws and shared physical MTG fields under the original explicit contracts.',
            'Report mtimes bind creation to each closed child interval; content and dependencies are bound by SHA256 in this receipt.',
            'Functional runs supply no performance measurements; before/after O2 comparisons are audited separately.',
            'The main before-Rauh process reached its 360s hard cap during trailing profiling after every uninstrumented timed case and diagnostic had completed; that child is not classified as clean or fully profiled.',
            'The original supplemental attempt reached its 240s cap before a complete result; it remains retained and excluded. The repaired supplemental pair has eleven samples per scope and remains separate from the original five-sample pair.',
            'All inherited performance limitations remain available verbatim in performance_audits; original and supplemental timing distributions must not be pooled or selectively reported.',
        ],
    }
    output.write_text(json.dumps(result, indent=2, sort_keys=True) + '\n')
    print(json.dumps({'path': str(output), 'sha256': sha(output), 'checks': len(checks),
                      'status': result['status'], 'global_counts': gc['total'],
                      'focused_counts': fc['total'], 'global_completion': gt,
                      'focused_completion': ft, 'preserved': preserved}, indent=2))


if __name__ == '__main__':
    main()
