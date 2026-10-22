"""Independent, read-only audit of the closed PERF-3 axial geometry comparison.

Run only after the Kaimon child has exited and its log/timers are closed.
This is evidence analysis; it never runs Julia or changes package sources.
"""
from pathlib import Path
import hashlib
import json
import math
import re
import statistics
import subprocess
import tomllib


ARC = Path(__file__).resolve().parent
ROOT = Path('/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl')
RUN = ARC / 'comparison'
BASELINE_REVISION = '1e06d80e04f9d803e6a87c7f4757b1d247627ea2'
CANDIDATE_REVISION = '34f20799fde62714429edf15c945ea0dd4145da9'
BASELINE_RECONSTRUCTION_SHA256 = '104a993537a9a5adcf8229b187ff8d33296cb7f380c06a27aa8e672d6a29804c'
PROFILES = ('rauh', 'merisier')
HORIZONS = tuple(i / 4 for i in range(13))
HASH_FIELDS = (
    'semantic_sha256', 'geometry_objects_sha256', 'persisted_attributes_sha256',
    'geometry_table_sha256', 'per_owner_mesh_sha256', 'merged_mesh_sha256',
    'geometry_rng_sha256',
)
CHECKS = []


def check(name, passed):
    CHECKS.append({'name': name, 'passed': bool(passed)})
    if not passed:
        raise AssertionError(name)


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def git_blob(repository, revision, relative):
    return subprocess.check_output(
        ['git', '-C', str(repository), 'show', f'{revision}:{relative}'])


def blob_sha(blob):
    return hashlib.sha256(blob).hexdigest()


def json_status(path, require_closed=True):
    envelope = json.loads(path.read_text())
    result = envelope.get('result', {})
    check(path.name + ' RPC result has no error', 'error' not in envelope and not result.get('isError', False))
    value = ' '.join(item.get('text', '') for item in result.get('content', []))
    if require_closed:
        for required in ('running = false', 'exitcode = 0', 'termsignal = 0', 'timed_out = false'):
            check(path.name + ' ' + required, required in value)
    return value


def source_guard(name, hashes):
    check(name + ' nonempty', bool(hashes))
    changed = [filename for filename, expected in hashes.items()
               if not Path(filename).is_file() or sha(filename) != expected]
    check(name + ' matches bytes at audit time', not changed)
    return len(hashes)


def summarize(rows):
    summary = {'pairs': len(rows)}
    for field, multiplier in (('seconds', 1000), ('allocated_bytes', 1), ('allocation_count', 1)):
        reference = [row['reference']['geometry'][field] for row in rows]
        candidate = [row['candidate']['geometry'][field] for row in rows]
        check(field + ' positive measurements', all(x > 0 and math.isfinite(x) for x in reference + candidate))
        ratios = [before / after for before, after in zip(reference, candidate)]
        reductions = [(1 - after / before) * 100 for before, after in zip(reference, candidate)]
        label = 'milliseconds' if field == 'seconds' else field
        summary[label] = {
            'reference_median': statistics.median(reference) * multiplier,
            'candidate_median': statistics.median(candidate) * multiplier,
            'median_paired_reference_over_candidate': statistics.median(ratios),
            'median_paired_reduction_percent': statistics.median(reductions),
            'minimum_paired_reference_over_candidate': min(ratios),
            'maximum_paired_reference_over_candidate': max(ratios),
        }
    return summary


def compiler_summary(rows):
    return {side: {
        'calls': len(rows),
        'calls_with_compile': sum(row[side]['geometry']['compile_seconds'] != 0 for row in rows),
        'compile_seconds': sum(row[side]['geometry']['compile_seconds'] for row in rows),
        'calls_with_recompile': sum(row[side]['geometry']['recompile_seconds'] != 0 for row in rows),
        'recompile_seconds': sum(row[side]['geometry']['recompile_seconds'] for row in rows),
    } for side in ('reference', 'candidate')}


def main():
    # Deliberately refuse to assess a still-running/partially written report.
    json_status(RUN / 'status-result.json')
    close_status = json_status(RUN / 'close-result.json')
    validation_runs = []
    for name, expected_count in (('focused', 3093), ('controller', 149)):
        directory = ARC / name
        json_status(directory / 'status-result.json')
        json_status(directory / 'close-result.json')
        receipt = json.loads((directory / 'source-before.json').read_text())
        count = source_guard(name + ' validation launch guard', receipt['guard_sha256'])
        check(name + ' validation driver unchanged', sha(receipt['driver']) == receipt['driver_sha256'])
        log = (directory / 'process.log').read_text()
        if name == 'focused':
            check('focused 3093 passes and no failures/errors/broken',
                  'Test.TestCounts(true, 0, 0, 0, 0, 3093, 0, 0, 0,' in log
                  and 'source_test_bytes_unchanged=true' in log and 'FOCUSED_TEST_COMPLETE' in log)
        else:
            check('controller 149 passes and completion', bool(re.search(
                r'Interactive growth controller\s*\|\s*149\s+149\s+', log)) and 'CONTROLLER_DRIVER_COMPLETE' in log)
        validation_runs.append({'run': name, 'assertions_passed': expected_count,
                                'guarded_files': count, 'process_log_sha256': sha(directory / 'process.log')})
    diagnostic_receipt_path = ARC / 'diagnostic-close-audit.json'
    diagnostic_receipt = json.loads(diagnostic_receipt_path.read_text())
    check('three historical diagnostic close receipts', set(diagnostic_receipt) == {'geometry-profile', 'axial-probe', 'local-mesh-probe'})
    for name, receipt in diagnostic_receipt.items():
        check(name + ' historical sources/driver were unchanged at close', receipt['all_unchanged_at_close']
              and receipt['driver_unchanged'] and receipt['guarded_files'] == 282)
        # A diagnostic's saved polling snapshot may precede completion. Only
        # its later close receipt is authoritative for the final exit state.
        json_status(ARC / name / 'status-result.json', require_closed=False)
        json_status(ARC / name / 'close-result.json')
    report_path = RUN / 'comparison.toml'
    report = tomllib.loads(report_path.read_text())
    launch = json.loads((RUN / 'source-before.json').read_text())
    check('report completed exact comparison', report['status'] == 'passed_exact_comparison')
    check('expected baseline revision', report['baseline_revision'] == BASELINE_REVISION)
    check('expected baseline reconstruction hash', report['baseline_source_sha256'] == BASELINE_RECONSTRUCTION_SHA256)
    check('baseline bytes equal independent git revision',
          Path(report['baseline_source']).read_bytes() == git_blob(ROOT, BASELINE_REVISION, 'src/geometry/reconstruction.jl'))
    check('baseline bytes match declared hash', sha(report['baseline_source']) == BASELINE_RECONSTRUCTION_SHA256)
    for relative in ('src/geometry/reconstruction.jl', 'src/models/architecture_development.jl'):
        check('candidate source equals committed ' + relative,
              (ROOT / relative).read_bytes() == git_blob(ROOT, CANDIDATE_REVISION, relative))
    check('three renamed reference functions preserve 75 shared declarations', report['unchanged_shared_declarations'] == 75)
    check('internal sources stable during comparison',
          report['source_files_unchanged'] and report['source_sha256_before'] == report['source_sha256_after'])
    internal_count = source_guard('internal source guard', report['source_sha256_after'])
    external_count = source_guard('external launch source guard', launch['guard_sha256'])
    overlap = set(report['source_sha256_before']) & set(launch['guard_sha256'])
    check('source guards have overlap', bool(overlap))
    check('internal and external guards agree', all(
        report['source_sha256_before'][name] == launch['guard_sha256'][name] for name in overlap))
    check('driver bytes equal launch receipt', sha(launch['driver']) == launch['driver_sha256'])
    check('optimized one-thread launch', '--threads=1' in launch['flags'] and '-O2' in launch['flags'] and '--inline=no' not in launch['flags'])
    check('reported optimized one-thread execution', report['threads'] == 1 and report['thread_id'] == 1
          and report['opt_level'] == 2 and report['inline_enabled'] == 1 and report['compile_enabled'] == 1)
    check('bounded declared protocol', report['soft_budget_seconds'] == 360 and report['hard_budget_seconds'] == 420)
    check('finished below soft and hard budgets', report['elapsed_seconds_excluding_initial_imports'] < 360
          and report['elapsed_seconds_since_driver_include'] < 420)
    launch_code = json.loads((RUN / 'launch-args.json').read_text())['e']
    check('controlling Kaimon launch installs 420 second timer', 'Timer(420)' in launch_code)
    check('unchanged simulation and geometry seeds', report['seed'] == 1 and report['geometry_seed'] == 0)
    check('geometry contract unchanged', report['internode_sides'] == 8 and report['cap_ends'] is False)
    check('profile and target order', report['profile_order'] == list(PROFILES) and report['targets'] == list(HORIZONS))
    check('three warm pairs per horizon', report['warm_samples_per_horizon'] == 3)
    check('expected released dependency versions', report['plantgeom_version'] == '0.20.0'
          and report['multi_scale_tree_graph_version'] == '0.16.0' and report['plant_sim_engine_version'] == '0.15.1')
    check('expected AMAP checkout loaded', Path(report['amapsim_source']) == ROOT / 'src/AMAPSim.jl')
    pg_root = Path(report['plantgeom_source']).parent.parent
    check('expected released PlantGeom checkout loaded', pg_root == Path('/Users/rvezy/Documents/dev/PlantGeom'))
    pg_paths = sorted((pg_root / 'src').rglob('*.jl'))
    check('PlantGeom source guard covers every Julia source', all(str(path) in report['source_sha256_before'] for path in pg_paths))
    check('PlantGeom bytes equal source revision 2933d88', all(
        path.read_bytes() == git_blob(pg_root, '2933d88', str(path.relative_to(pg_root))) for path in pg_paths))
    registered_root = Path('/Users/rvezy/.julia/packages/PlantGeom/k5Lv8')
    check('PlantGeom bytes equal registered 0.20 source', all(
        path.read_bytes() == (registered_root / path.relative_to(pg_root)).read_bytes() for path in pg_paths))
    for relative, expected in report['input_sha256'].items():
        check('pinned FPA ' + relative, sha(ROOT / relative) == expected)

    frozen_path = Path(report['prepared_inputs'])
    metadata_path = Path(str(frozen_path) + '.toml')
    metadata = tomllib.loads(metadata_path.read_text())
    check('frozen bytes match report and preparation receipt', sha(frozen_path) == report['prepared_inputs_sha256'] == metadata['serialized_inputs_sha256'])
    check('frozen metadata matches report', sha(metadata_path) == report['prepared_inputs_metadata_sha256'])
    check('frozen input internal hash coverage', report['source_sha256_before'][str(frozen_path)] == sha(frozen_path)
          and report['source_sha256_before'][str(metadata_path)] == sha(metadata_path))
    check('preparation completed with source/runtime guards', metadata['status'] == 'passed_preparation'
          and metadata['source_files_unchanged'] and metadata['source_sha256_before'] == metadata['source_sha256_after'])
    check('frozen protocol and Julia version', metadata['julia_version'] == report['julia_version']
          and metadata['seed'] == 1 and metadata['step'] == 0.25 and metadata['max_horizon'] == 3)
    expected_scenes = [(profile, horizon) for profile in PROFILES for horizon in HORIZONS]
    check('26 frozen scene receipts in order', [(r['profile'], r['horizon']) for r in metadata['snapshots']] == expected_scenes)
    frozen_receipts = {(row['profile'], row['horizon']): row for row in metadata['snapshots']}
    for key, row in frozen_receipts.items():
        check(str(key) + ' preparation preserves live source/runtime/RNG', row['live_source_runtime_rng_unchanged'])
        rng_bytes = bytes.fromhex(row['architecture_rng_serialized_hex'])
        check(str(key) + ' full preparation architecture RNG bytes validate', bool(rng_bytes)
              and hashlib.sha256(rng_bytes).hexdigest() == row['architecture_rng_sha256'])

    pairs = report['pairs']
    expected_pairs = [(profile, horizon, repetition) for profile in PROFILES for horizon in HORIZONS for repetition in range(4)]
    check('104 pairs in exact prescribed order', [(r['profile'], r['horizon'], r['repetition']) for r in pairs] == expected_pairs)
    check('78 warm plus 26 first pairs', sum(r['sample_kind'] == 'warm_pair' for r in pairs) == 78
          and sum(r['sample_kind'] == 'first_pair_at_horizon' for r in pairs) == 26)
    per_scene = {}
    for row in pairs:
        key = (row['profile'], row['horizon'])
        label = str((*key, row['repetition']))
        repetition = row['repetition']
        horizon_index = HORIZONS.index(row['horizon']) + 1
        expected_order = ['reference', 'candidate'] if (repetition + horizon_index) % 2 == 0 else ['candidate', 'reference']
        check(label + ' alternating implementation order', row['order'] == expected_order)
        check(label + ' exact and source nonmutating', row['status'] == 'exact_match' and row['frozen_scene_parameters_unchanged'])
        check(label + ' declared priming/warm kind', row['sample_kind'] == ('first_pair_at_horizon' if repetition == 0 else 'warm_pair'))
        receipt = frozen_receipts[key]
        check(label + ' frozen source and architecture RNG provenance',
              row['prepared_live_source_sha256'] == receipt['source_sha256']
              and row['prepared_architecture_rng_sha256'] == receipt['architecture_rng_sha256'])
        reference, candidate = row['reference'], row['candidate']
        for field in HASH_FIELDS:
            check(label + ' exact ' + field, bool(re.fullmatch('[0-9a-f]{64}', reference[field]))
                  and reference[field] == candidate[field])
        check(label + ' geometry owner count preserved', reference['geometry_owner_count'] == candidate['geometry_owner_count'])
        reference_bytes = bytes.fromhex(reference['geometry_rng_serialized_hex'])
        candidate_bytes = bytes.fromhex(candidate['geometry_rng_serialized_hex'])
        check(label + ' full geometry RNG byte equality', bool(reference_bytes) and reference_bytes == candidate_bytes)
        check(label + ' full geometry RNG bytes match both digests', hashlib.sha256(reference_bytes).hexdigest()
              == reference['geometry_rng_sha256'] == candidate['geometry_rng_sha256'])
        state = (row['source_state_sha256'], *(reference[field] for field in HASH_FIELDS), reference['geometry_rng_serialized_hex'])
        if key in per_scene:
            check(label + ' persisted source/geometry/RNG repeated identically', state == per_scene[key])
        else:
            per_scene[key] = state

    old_architecture = git_blob(ROOT, BASELINE_REVISION, 'src/models/architecture_development.jl').decode()
    new_architecture = (ROOT / 'src/models/architecture_development.jl').read_text()
    def helper(source):
        start = source.index('function _axis_owned_nodes(')
        stop = source.index('\nfunction _update_axis_dimensions!', start)
        return source[start:stop]
    normalized_new = helper(new_architecture).replace(
        'target::Union{Symbol,Tuple{Vararg{Symbol}}}', 'target_symbol::Symbol').replace(
        '    target_symbols = target isa Symbol ? (target,) : target\n', '').replace(
        'symbol(node) in target_symbols', 'symbol(node) == target_symbol')
    check('shared architecture Symbol helper differs only by tuple generalization', normalized_new == helper(old_architecture))
    warm = [row for row in pairs if row['sample_kind'] == 'warm_pair']
    for side in ('reference', 'candidate'):
        check(side + ' all 78 warm geometry calls have zero compiler/recompiler counters', all(
            row[side]['geometry']['compile_seconds'] == 0 and row[side]['geometry']['recompile_seconds'] == 0 for row in warm))
    summaries = []
    for profile in PROFILES:
        nonempty = [row for row in warm if row['profile'] == profile and row['horizon'] > 0]
        check(profile + ' 36 nonzero-horizon warm pairs', len(nonempty) == 36)
        summaries.append({
            'profile': profile,
            'all_nonzero_horizons': summarize(nonempty),
            'horizon3': summarize([row for row in nonempty if row['horizon'] == 3]),
            'per_horizon': [{'horizon': horizon, **summarize([row for row in nonempty if row['horizon'] == horizon])}
                            for horizon in HORIZONS if horizon > 0],
        })
    result = {
        'kind': 'independent_perf3_axial_geometry_audit', 'status': 'passed',
        'baseline_revision': BASELINE_REVISION, 'candidate_revision': CANDIDATE_REVISION,
        'report_sha256': sha(report_path), 'driver_sha256': launch['driver_sha256'],
        'baseline_reconstruction_sha256': BASELINE_RECONSTRUCTION_SHA256,
        'candidate_reconstruction_sha256': sha(ROOT / 'src/geometry/reconstruction.jl'),
        'architecture_module_baseline_sha256': blob_sha(old_architecture.encode()),
        'architecture_module_candidate_sha256': sha(ROOT / 'src/models/architecture_development.jl'),
        'frozen_input_sha256': sha(frozen_path), 'frozen_metadata_sha256': sha(metadata_path),
        'internal_guard_count': internal_count, 'external_guard_count': external_count, 'guard_overlap_count': len(overlap),
        'pairs': len(pairs), 'warm_pairs': len(warm), 'nonzero_horizon_warm_pairs': 72,
        'hash_fields_compared': list(HASH_FIELDS), 'full_geometry_rng_byte_comparisons': len(pairs),
        'source_and_geometry_repeatability_scenes': len(per_scene),
        'elapsed_seconds_excluding_initial_imports': report['elapsed_seconds_excluding_initial_imports'],
        'elapsed_seconds_since_driver_include': report['elapsed_seconds_since_driver_include'],
        'closed_process_receipt': close_status,
        'focused_validations': validation_runs,
        'historical_diagnostic_close_audit_sha256': sha(diagnostic_receipt_path),
        'profiles': summaries, 'compiler_counters': {
            'first_pairs': compiler_summary([r for r in pairs if r['repetition'] == 0]),
            'warm_pairs': compiler_summary(warm),
        },
        'check_count': len(CHECKS), 'checks': CHECKS,
        'limits': [
            'The three renamed reconstruction functions are independently loaded from the pinned former file. Their 75 shared reconstruction declarations are syntax guarded.',
            'The architecture module is the candidate module for both implementations, not a separately loaded former architecture module. Its shared Symbol helper path is checked equal after mechanically undoing only tuple generalization.',
            'The three earlier diagnostic source snapshots precede the production edit. They are assessed through their saved at-close SHA audit and successful closed-process receipts, not compared against intentionally changed current package bytes.',
            'Architecture RNG bytes come from the frozen preparation receipts. The comparison reconstructs fresh copies and proves source/parameters unchanged; it does not independently rerun live biological growth.',
            'Seven recorded geometry/state digests and full serialized geometry RNG bytes are independently audited. Direct exact structured geometry comparisons execute inside the Julia harness; this Python audit does not deserialize Julia meshes.',
            'Warm performance claims use 36 positive-horizon pairs per profile. Horizon zero remains in parity/compilation checks but is excluded from those performance summaries.',
            'Median paired speedup is the median of reference_seconds / candidate_seconds for the same scene and repetition. It is not the ratio of independently pooled medians.',
            'The timer measures full geometry reconstruction with default prototypes and sides 8, excluding snapshot copy, mesh materialization, report I/O and display. No FPS, display, partial cache or custom prototype speedup is claimed.',
        ],
    }
    output = ARC / 'axial-comparison-independent.json'
    check('audit output is new', not output.exists())
    result['check_count'] = len(CHECKS)
    output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps({'status': result['status'], 'check_count': len(CHECKS), 'output': str(output),
                      'profiles': [{key: value for key, value in row.items() if key != 'per_horizon'} for row in summaries]}, indent=2))


if __name__ == '__main__':
    main()
