from __future__ import annotations

import contextlib
import hashlib
import io
import json
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path

DOCKER_DIR = Path(__file__).resolve().parents[1] / "docker"
sys.path.insert(0, str(DOCKER_DIR))
import audit_ensemble_provenance as preflight
import summarize_mtg


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + '\n')


def file_record(root, name):
    data = (root / name).read_bytes()
    return {"path": name, "sha256": hashlib.sha256(data).hexdigest(), "size_bytes": len(data)}


class EnsembleProvenanceTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.inputs = self.root / 'inputs'
        self.bundle = self.inputs / 'samples'
        self.bundle.mkdir(parents=True)
        (self.bundle / 'example.fpa').write_bytes(b'authored test input\n')
        (self.bundle / 'shape.smb').write_bytes(b'authored test shape\n')
        inputs = [file_record(self.bundle, name) for name in ('example.fpa', 'shape.smb')]
        self.manifests, self.summaries = [], []
        self.arguments = dict(parameter_file='example.fpa', age=12,
                              fpa_sha256=inputs[0]['sha256'], bundle_sha256=preflight.bundle_digest(inputs),
                              gaspp_sha256='b' * 64, image_sha256='c' * 64,
                              output_modes=['mtg'], runs_per_seed=2)
        for seed in (11, 12):
            for run in (1, 2):
                directory = self.root / 'captures' / f'seed-{seed}' / f'run-{run}'
                (directory / 'raw').mkdir(parents=True)
                raw_name = f'raw/plant_12_{seed}.mtg'
                raw = directory / raw_name
                raw.write_text(
                    f'#Tue Aug  4 08:03:{20 + run} 2026\n\n'
                    f'#file /work/case/example.fpa\n#age 12\n#seed {seed}\n\n'
                    'CODE:\tFORM-A\n\nMTG:\n\n'
                    'ENTITY-CODE\t\tXX\tYY\tZZ\tDia\tSTEP\tDEATH\n'
                    '/P1\n^/B1\t\t0\t0\t0\t2\t\t0\n'
                    '^/U1\t\t\t\t\t\t4\t\n^/Z1\n'
                    '^/E1\t\t0\t0\t1.5\t2\t\t\n'
                    '^<E2\t\t1\t-2\t3.5\t1.5\t\t\n')
                for stream in ('stdout.log', 'stderr.log'):
                    (directory / stream).write_bytes(b'')
                (directory / 'harness_exit_status.txt').write_text('0\n')
                gaspp = {'path': '/amapstudio/ext/linux64/gaspp', 'sha256': self.arguments['gaspp_sha256']}
                manifest = {
                    'schema_version': 1, 'classification': 'success_with_validated_status_1',
                    'case': {'case_name': f'example_seed{seed}', 'fpa': 'example.fpa', 'age': 12,
                             'seed': seed, 'source_bundle': 'samples', 'output_modes': ['mtg'],
                             'output_prefix': 'plant', 'bundle_files': ['example.fpa', 'shape.smb']},
                    'binary': {'gaspp': gaspp, 'inspection': {
                        'missing_libraries': [], 'targets': [{'name': 'gaspp', 'artifact': gaspp}] + [
                            {'name': name, 'artifact': {'path': '/amapstudio/ext/linux64/' + name, 'sha256': 'd' * 64}}
                            for name in ['libVitisCore.so.0', 'libAmapSimMod.so.0', 'libMIRScript.so.0', 'libOutputMtgAmapsim.so']],
                        'resolved_libraries': [{'path': '/amapstudio/ext/linux64/libAmapSimMod.so.0', 'sha256': 'd' * 64}]}},
                    'container': {'docker': {'image_id': 'sha256:' + self.arguments['image_sha256']}},
                    'execution': {'raw_exit_status': 1, 'working_directory': '/work/case',
                                  'command_argv': [gaspp['path'], '/work/case/example.fpa', '12', str(seed), '-a', '-o/outputs/raw/plant'],
                                  'stdout': file_record(directory, 'stdout.log'),
                                  'stderr': file_record(directory, 'stderr.log')},
                    'validation': {'all_passed': True, 'logs_acceptable': True, 'libraries_acceptable': True},
                    'staged_inputs': inputs, 'raw_outputs': [file_record(directory, raw_name)],
                }
                self.arguments['runtime_sha256'] = preflight.runtime_digest(manifest)
                path = directory / 'manifest.json'
                write_json(path, manifest)
                self.manifests.append(path)
                if run == 1:
                    summary_path = self.root / 'summaries' / f'seed-{seed}.json'
                    write_json(summary_path, summarize_mtg.summarize_mtg(raw))
                    self.summaries.append(summary_path)
        self.index = self.root / 'summaries/index.toml'
        self.index.write_text('schema_version = 1\nkind = "legacy"\ncase_name = "example_age12"\n'
                              'files = ["seed-11.json", "seed-12.json"]\n')

    def audit(self, **changes):
        return preflight.audit_ensemble(self.index, self.manifests, self.inputs,
                                        **(self.arguments | changes))

    def change_manifest(self, change, number=0):
        path = self.manifests[number]
        value = json.loads(path.read_text())
        change(value)
        write_json(path, value)

    def declare_simplification(self, topology=None, geometry=None):
        self.arguments.update(topology_simplification=topology, geometry_simplification=geometry)
        for path in self.manifests:
            manifest = json.loads(path.read_text())
            for name, value in (('topology_simplification', topology), ('geometry_simplification', geometry)):
                if value is None:
                    manifest['case'].pop(name, None)
                else:
                    manifest['case'][name] = value
            manifest['execution']['command_argv'] = [
                manifest['binary']['gaspp']['path'], '/work/case/example.fpa', '12',
                str(manifest['case']['seed']), '-a',
                *([] if topology is None else [f'-S{topology}']),
                *([] if geometry is None else [f'-s{geometry}']), '-o/outputs/raw/plant']
            write_json(path, manifest)

    def test_complete_chain_exports_existing_index_schema_and_exact_summary_bytes(self):
        report, samples = self.audit()
        destination = self.root / 'validated'
        preflight.export_index(report, samples, destination)
        index = tomllib.loads((destination / 'index.toml').read_text())
        self.assertEqual(set(index), {'schema_version', 'case_name', 'kind', 'files'})
        self.assertEqual(index['kind'], 'legacy')
        self.assertEqual(len(report['samples']), 2)
        exported_report = json.loads((destination / 'provenance.json').read_text())
        self.assertEqual(exported_report['exported_index_sha256'], hashlib.sha256((destination / 'index.toml').read_bytes()).hexdigest())
        for source, exported in zip(self.summaries, index['files'], strict=True):
            self.assertEqual(source.read_bytes(), (destination / exported).read_bytes())

    def test_fpa_bundle_binary_image_and_runtime_pins_are_independent(self):
        for name in ('fpa_sha256', 'bundle_sha256', 'gaspp_sha256', 'image_sha256', 'runtime_sha256'):
            with self.subTest(pin=name), self.assertRaises(preflight.AuditError):
                self.audit(**{name: 'e' * 64})

    def test_explicit_simplification_flags_are_independent_and_recorded(self):
        for topology, geometry in ((0, 3), (2, None), (None, 0), (None, None)):
            with self.subTest(topology=topology, geometry=geometry):
                self.declare_simplification(topology, geometry)
                report, _ = self.audit()
                for name, expected in (('topology_simplification', topology), ('geometry_simplification', geometry)):
                    if expected is None:
                        self.assertNotIn(name, report)
                    else:
                        self.assertEqual(report[name], expected)

    def test_invalid_simplification_declarations_are_rejected(self):
        for name in ('topology_simplification', 'geometry_simplification'):
            for value in (-1, 4, True, False, 0.0, '0'):
                with self.subTest(name=name, value=value), self.assertRaisesRegex(preflight.AuditError, 'integer in 0..3'):
                    self.audit(**{name: value})

    def test_simplification_manifest_values_and_commands_must_match_declarations(self):
        self.declare_simplification(0, 2)
        path = self.manifests[0]
        original = path.read_bytes()
        for name in ('topology_simplification', 'geometry_simplification'):
            for value in (None, 3, True, False, 0.0, '0'):
                with self.subTest(name=name, value=value):
                    self.change_manifest(lambda m: m['case'].update({name: value}))
                    with self.assertRaisesRegex(preflight.AuditError, 'differs from explicit declaration'):
                        self.audit()
                    path.write_bytes(original)
        for argv in (
            ['-S1', '-s2'], ['-S0'], ['-s2', '-S0'], ['-S0', '-s2', '-s2'],
        ):
            with self.subTest(argv=argv):
                self.change_manifest(lambda m: m['execution'].update(command_argv=
                    m['execution']['command_argv'][:5] + argv + m['execution']['command_argv'][-1:]))
                with self.assertRaisesRegex(preflight.AuditError, 'execution command'):
                    self.audit()
                path.write_bytes(original)

    def test_undeclared_manifest_flags_do_not_silently_enable_simplification(self):
        self.change_manifest(lambda m: m['case'].update(topology_simplification=0))
        with self.assertRaisesRegex(preflight.AuditError, 'topology_simplification'):
            self.audit()

    def test_optional_producer_pin_accepts_historical_mode_and_requires_all_new_captures(self):
        self.audit()
        producer = 'e' * 64
        with self.assertRaisesRegex(preflight.AuditError, 'producer differs'):
            self.audit(producer_sha256=producer)
        for number in range(len(self.manifests)):
            self.change_manifest(lambda m: m.update(harness={
                'producer_filename': 'run_case.py', 'producer_sha256': producer}), number)
        report, _ = self.audit(producer_sha256=producer)
        self.assertEqual(report['pins']['producer_sha256'], producer)
        self.change_manifest(lambda m: m['harness'].update(producer_sha256='f' * 64), number=1)
        with self.assertRaisesRegex(preflight.AuditError, 'producer differs'):
            self.audit(producer_sha256=producer)
        with self.assertRaises(preflight.AuditError):
            self.audit(producer_sha256='invalid')

    def test_changed_model_library_cannot_hide_behind_unchanged_gaspp(self):
        def change_model(manifest):
            manifest['binary']['inspection']['resolved_libraries'][0]['sha256'] = 'e' * 64
            for target in manifest['binary']['inspection']['targets']:
                if target['name'] == 'libAmapSimMod.so.0':
                    target['artifact']['sha256'] = 'e' * 64
        self.change_manifest(change_model)
        with self.assertRaisesRegex(preflight.AuditError, 'runtime closure'):
            self.audit()

    def test_logged_crash_is_rejected_even_if_manifest_claims_success(self):
        path = self.manifests[0]
        (path.parent / 'stderr.log').write_text('segmentation fault\n')
        self.change_manifest(lambda m: m['execution'].update(stderr=file_record(path.parent, 'stderr.log')))
        with self.assertRaisesRegex(preflight.AuditError, 'fatal marker'):
            self.audit()

    def test_missing_plugin_target_and_failed_harness_are_rejected(self):
        path = self.manifests[0]
        original = path.read_bytes()
        self.change_manifest(lambda m: m['binary']['inspection']['targets'].pop())
        with self.assertRaisesRegex(preflight.AuditError, 'target closure'):
            self.audit()
        path.write_bytes(original)
        (path.parent / 'harness_exit_status.txt').write_text('1\n')
        with self.assertRaisesRegex(preflight.AuditError, 'harness'):
            self.audit()

    def test_raw_mtg_change_is_rejected(self):
        raw = next((self.manifests[0].parent / 'raw').glob('*.mtg'))
        raw.write_bytes(raw.read_bytes() + b'\n')
        with self.assertRaisesRegex(preflight.AuditError, 'differs from capture manifest'):
            self.audit()

    def test_forged_summary_even_with_recomputed_structural_digest_is_rejected(self):
        path = self.summaries[0]
        summary = json.loads(path.read_text())
        summary['structure']['symbol_counts']['E'] += 1
        summary['structural_sha256'] = summarize_mtg.canonical_sha256(summary['structure'])
        write_json(path, summary)
        with self.assertRaisesRegex(preflight.AuditError, 'raw-only recomputation'):
            self.audit()

    def test_boolean_count_cannot_equal_integer_during_summary_replay(self):
        path = self.summaries[0]
        summary = json.loads(path.read_text())
        summary['structure']['symbol_counts']['P'] = True
        write_json(path, summary)
        with self.assertRaisesRegex(preflight.AuditError, 'raw-only recomputation'):
            self.audit()

    def test_companion_opf_is_authenticated_and_recomputed(self):
        for manifest_path in self.manifests:
            manifest = json.loads(manifest_path.read_text())
            raw = manifest_path.parent / manifest['raw_outputs'][0]['path']
            opf = raw.with_suffix('.opf')
            opf.write_text('<opf version="2.0"><topology parameter_file="example.fpa">'
                           '<branch scale="2"><phyAge>1</phyAge></branch></topology></opf>')
            manifest['raw_outputs'].append(file_record(manifest_path.parent, str(opf.relative_to(manifest_path.parent))))
            manifest['case']['output_modes'] = ['opf', 'mtg']
            manifest['execution']['command_argv'].insert(-2, '-gl')
            manifest['binary']['inspection']['targets'].append({
                'name': 'libOutputOpf.so', 'artifact': {'path': '/amapstudio/ext/linux64/libOutputOpf.so', 'sha256': 'e' * 64}})
            write_json(manifest_path, manifest)
            self.arguments['runtime_sha256'] = preflight.runtime_digest(manifest)
            if manifest_path.parent.name == 'run-1':
                path = self.index.parent / f"seed-{manifest['case']['seed']}.json"
                write_json(path, summarize_mtg.summarize_mtg(raw, opf))
        self.arguments['output_modes'] = ['opf', 'mtg']
        report, _ = self.audit()
        self.assertEqual(len(report['samples']), 2)
        opf = next((self.manifests[0].parent / 'raw').glob('*.opf'))
        opf.write_text(opf.read_text().replace('<phyAge>1', '<phyAge>2'))
        with self.assertRaisesRegex(preflight.AuditError, 'differs from capture manifest'):
            self.audit()

    def test_updated_manifest_does_not_hide_non_timestamp_repeat_change(self):
        path = self.manifests[1]
        manifest = json.loads(path.read_text())
        raw = path.parent / manifest['raw_outputs'][0]['path']
        raw.write_text(raw.read_text().replace('1.5', '1.6'))
        manifest['raw_outputs'][0] = file_record(path.parent, manifest['raw_outputs'][0]['path'])
        write_json(path, manifest)
        with self.assertRaisesRegex(preflight.AuditError, 'beyond the recognized timestamp'):
            self.audit()

    def test_source_link_must_point_to_authenticated_capture(self):
        path = self.summaries[0]
        summary = json.loads(path.read_text())
        summary['source']['sha256'] = 'e' * 64
        write_json(path, summary)
        with self.assertRaisesRegex(preflight.AuditError, 'authenticated captures'):
            self.audit()

    def test_age_seed_command_and_output_mode_mismatch_are_rejected(self):
        for change in (lambda m: m['case'].update(age=13), lambda m: m['case'].update(seed=99),
                       lambda m: m['execution']['command_argv'].append('-S0'),
                       lambda m: m['case'].update(output_modes=['opf', 'mtg'])):
            path = self.manifests[0]
            before = path.read_bytes()
            self.change_manifest(change)
            with self.assertRaises(preflight.AuditError):
                self.audit()
            path.write_bytes(before)

    def test_summary_schema_and_duplicate_seed_are_rejected(self):
        path = self.summaries[0]
        value = json.loads(path.read_text())
        value['schema_version'] = 6
        write_json(path, value)
        with self.assertRaisesRegex(preflight.AuditError, 'schema 5'):
            self.audit()
        value['schema_version'] = 5
        value['legacy_run']['seed'] = 12
        write_json(path, value)
        with self.assertRaisesRegex(preflight.AuditError, 'duplicate summary seed'):
            self.audit()

    def test_missing_duplicate_and_extra_capture_manifests_are_rejected(self):
        saved = self.manifests[:]
        self.manifests = saved[:-1]
        with self.assertRaisesRegex(preflight.AuditError, 'exactly 2 captures'):
            self.audit()
        self.manifests = saved + [saved[0]]
        with self.assertRaisesRegex(preflight.AuditError, 'duplicate capture'):
            self.audit()

    def test_source_resource_change_or_incomplete_bundle_is_rejected(self):
        (self.bundle / 'shape.smb').write_bytes(b'changed')
        with self.assertRaises(preflight.AuditError):
            self.audit()

    def test_path_escape_and_symlinked_summary_are_rejected(self):
        self.index.write_text(self.index.read_text().replace('seed-11.json', '../outside.json'))
        with self.assertRaisesRegex(preflight.AuditError, 'normalized'):
            self.audit()
        self.index.write_text(self.index.read_text().replace('../outside.json', 'linked.json'))
        (self.index.parent / 'linked.json').symlink_to(self.summaries[0])
        with self.assertRaisesRegex(preflight.AuditError, 'symbolic links'):
            self.audit()

    def test_export_is_new_readonly_evidence_safe_and_rechecks_bytes(self):
        report, samples = self.audit()
        with self.assertRaisesRegex(preflight.AuditError, 'already exists'):
            preflight.export_index(report, samples, self.index.parent)
        with self.assertRaisesRegex(preflight.AuditError, 'overlaps'):
            preflight.export_index(report, samples, self.inputs / 'exported')
        alias = self.root / 'alias'
        alias.symlink_to(self.inputs, target_is_directory=True)
        with self.assertRaisesRegex(preflight.AuditError, 'overlaps'):
            preflight.export_index(report, samples, alias / 'exported')
        self.summaries[0].write_bytes(self.summaries[0].read_bytes() + b'\n')
        with self.assertRaisesRegex(preflight.AuditError, 'changed before export'):
            preflight.export_index(report, samples, self.root / 'validated')

    def test_cli_exports_without_simulation(self):
        arguments = [str(self.index), str(self.root / 'cli-output'), '--input-root', str(self.inputs),
                     '--parameter-file', 'example.fpa', '--age', '12', '--runs-per-seed', '2', '--output-modes', 'mtg']
        for path in self.manifests:
            arguments += ['--capture-manifest', str(path)]
        for name in ('fpa_sha256', 'bundle_sha256', 'gaspp_sha256', 'image_sha256', 'runtime_sha256'):
            arguments += ['--' + name.replace('_', '-'), self.arguments[name]]
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(preflight.main(arguments), 0)

    def test_cli_exports_explicit_simplification_and_producer_pin(self):
        self.declare_simplification(0, 1)
        producer = 'e' * 64
        for number in range(len(self.manifests)):
            self.change_manifest(lambda m: m.update(harness={
                'producer_filename': 'run_case.py', 'producer_sha256': producer}), number)
        arguments = [str(self.index), str(self.root / 'cli-output'), '--input-root', str(self.inputs),
                     '--parameter-file', 'example.fpa', '--age', '12', '--runs-per-seed', '2', '--output-modes', 'mtg',
                     '--topology-simplification', '0', '--geometry-simplification', '1', '--producer-sha256', producer]
        for path in self.manifests:
            arguments += ['--capture-manifest', str(path)]
        for name in ('fpa_sha256', 'bundle_sha256', 'gaspp_sha256', 'image_sha256', 'runtime_sha256'):
            arguments += ['--' + name.replace('_', '-'), self.arguments[name]]
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(preflight.main(arguments), 0)
        receipt = json.loads((self.root / 'cli-output/provenance.json').read_text())
        self.assertEqual(receipt['topology_simplification'], 0)
        self.assertEqual(receipt['geometry_simplification'], 1)
        self.assertEqual(receipt['pins']['producer_sha256'], producer)


if __name__ == '__main__':
    unittest.main()
