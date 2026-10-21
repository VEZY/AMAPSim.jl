"""Offline native LP23 zero-only authenticity, order and fail-closed guards."""
import copy, hashlib, importlib, json, tempfile, tomllib, unittest
from pathlib import Path
import capture_rauh_lp23_zero_replay as producer
import extract_rauh_lp23_zero_replay as extractor

ROOT = Path(__file__).resolve().parents[3]
FIXTURE = ROOT / 'test/fixtures/rauh_lp23_zero_replay'


class NativeLp23ZeroTests(unittest.TestCase):
    def setUp(self):
        self.index = tomllib.loads((FIXTURE / 'index.toml').read_text())
        self.data = tomllib.loads((FIXTURE / 'zero-draws.toml').read_text())
        self.supplement = (FIXTURE / 'supplement.jsonl').read_bytes()
        self.raw = extractor.reconstruct(self.supplement)
        self.rows = extractor.rows(self.raw)

    def test_index_authenticates_all_artifacts_dependencies_and_tools(self):
        for section, base in [('artifacts', FIXTURE), ('dependencies', ROOT), ('tools', ROOT)]:
            for reference in self.index[section].values():
                self.assertEqual(extractor.sha((base / reference['path']).read_bytes()), reference['sha256'])
        self.assertEqual(set(path.name for path in FIXTURE.iterdir()), set(self.index['artifacts']) | {'index.toml'})
        self.assertEqual(self.index['provenance']['source_tree_sha256'], '30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273')

    def test_reconstructed_native_record_equals_strict_replay_capture(self):
        for filename in ('capture-manifest.json', 'record-capture-manifest.json'):
            capture = json.loads((FIXTURE / filename).read_text())
            self.assertEqual(extractor.sha(self.raw), capture['raw_sha256'])
            self.assertEqual(capture['oracle'], producer.ORACLE)
            self.assertEqual((capture['profile_completed'], capture['process_exitcode'], capture['termsignal'], capture['harness_exitcode']), (True, 1, 0, 0))
        self.assertEqual(extractor.sha(self.raw), self.index['reconstruction']['full_raw_sha256'])

    def test_native_reextraction_is_byte_identical_to_public_zero_flow(self):
        with tempfile.TemporaryDirectory() as directory:
            raw = Path(directory) / 'raw.jsonl'; raw.write_bytes(self.raw)
            data, supplement = extractor.extract(raw, FIXTURE / 'capture-manifest.json')
        data['provenance'].update(record_raw_sha256=extractor.sha(self.raw), record_capture_manifest_sha256=extractor.sha((FIXTURE / 'record-capture-manifest.json').read_bytes()))
        self.assertEqual(data, self.data)
        self.assertEqual(supplement, self.supplement)
        self.assertEqual(extractor.serializer._projector()[0].mechanisms.toml_bytes(data), (FIXTURE / 'zero-draws.toml').read_bytes())

    def test_measured_counts_first_contexts_and_uniform_positions(self):
        self.assertEqual(self.data['summary'], dict(binomial_zero_count=80, categorical_zero_count=228, categorical_by_lateral_production={'1': 100, '2': 53, '3': 75}, zero_count=308))
        self.assertEqual((self.data['event_count'], self.data['uniform_count']), (219, 414))
        for lp, before, vector, result in [(2, 60, [0, 1, 0], 2), (3, 72, [1, 0, 0], 1)]:
            row = next(row for row in self.data['zero_draws'] if row['lateral_production_index'] == lp)
            self.assertEqual(tuple(row[key] for key in ('event_index', 'axis_id', 'time', 'gu_index_zero_based', 'cycle_index_zero_based', 'test_cursor_zero_based', 'zone_index_zero_based', 'direction', 'branching_position_zero_based', 'growth_unit_test_count')), (28, 1, .68, 0, 0, 0, 0, 0, 0, 17))
            self.assertEqual((row['uniforms_before'], row['probabilities'], row['semantic_result_one_based']), (before, vector, result))

    def test_old_stream_and180_payloads_retained_with_monotone_new_source_ordinals(self):
        retained = b''.join(line for line in self.raw.splitlines(keepends=True) if not producer.is_lp23(json.loads(line)))
        self.assertEqual(retained, extractor.base_raw())
        self.assertEqual(extractor.validate_old_zero_rows(self.data['zero_draws']), 180)
        self.assertEqual([row['zero_draw_index'] for row in self.data['zero_draws']], list(range(1, 309)))
        indices = [row['source_record_index'] for row in self.data['zero_draws']]
        self.assertEqual(indices, sorted(set(indices)))
        self.assertEqual(extractor.split_raw(self.raw), self.supplement)

    def test_changed_native_result_is_rejected(self):
        native = copy.deepcopy(self.rows)
        next(row for row in native if producer.is_lp23(row) and row['record_kind'] == 'categorical_deterministic')['result'] = 2
        with self.assertRaisesRegex(ValueError, 'deterministic result'): producer.validate_lp23(native)

    def test_changed_semantic_context_is_rejected(self):
        for field, value in [('query_reference_age', 99), ('direction', 1), ('birth_time', 99), ('categorical_input_old_state', 0), ('lateral_production_index', 3)]:
            native = copy.deepcopy(self.rows)
            row = next(row for row in native if producer.is_lp23(row) and row['record_kind'] == 'categorical_semantic'); row[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError): producer.validate_lp23(native)

    def test_missing_semantics_or_extra_random_is_rejected(self):
        native = copy.deepcopy(self.rows)
        index = next(i for i, row in enumerate(native) if producer.is_lp23(row))
        del native[index + 1]
        with self.assertRaises(ValueError): producer.validate_lp23(native)
        native = copy.deepcopy(self.rows); native[index]['record_kind'] = 'categorical_draw'
        with self.assertRaisesRegex(ValueError, 'active law'): producer.validate_lp23(native)

    def test_probability_vector_does_not_turn_stochastic_request_into_zero_draw(self):
        native = copy.deepcopy(self.rows)
        row = next(row for row in native if producer.is_lp23(row))
        row.update(p=.5, probability_0=.5, probability_1=.5, probability_2=0, probabilities=[.5, .5, 0], cumulative_probabilities=[.5, 1, 1])
        with self.assertRaisesRegex(ValueError, 'deterministic result'): producer.validate_lp23(native)

    def test_wrong_alias_family_or_shortcut_consumption_is_rejected(self):
        for field, value in [('categorical_previous_family', 0), ('semantic_result_one_based', 1), ('uniform_count', 1), ('call_index', 60)]:
            native = copy.deepcopy(self.rows)
            row = next(row for row in native if producer.is_lp23(row) and row['record_kind'] == 'categorical_semantic'); row[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError): producer.validate_lp23(native)

    def test_insertion_cannot_replace_or_move_original_native_lines(self):
        rows = extractor.rows(self.supplement); rows[0]['before_base_line_one_based'] = 0
        with self.assertRaisesRegex(ValueError, 'insertion position'): extractor.reconstruct(b''.join((json.dumps(row) + '\n').encode() for row in rows))
        rows = extractor.rows(self.supplement); rows[0]['raw_line'] = extractor.base_raw().splitlines(keepends=True)[0].decode()
        with self.assertRaisesRegex(ValueError, 'LP23 insertion'): extractor.reconstruct(b''.join((json.dumps(row) + '\n').encode() for row in rows))

    def test_changed_raw_cannot_reuse_native_capture_hash(self):
        changed = self.raw.replace(b'"probability_0":0', b'"probability_0":0.5', 1)
        with tempfile.TemporaryDirectory() as directory:
            raw = Path(directory) / 'raw.jsonl'; raw.write_bytes(changed)
            with self.assertRaisesRegex(ValueError, 'provenance'): extractor.extract(raw, FIXTURE / 'capture-manifest.json')

    def test_header_derivation_changes_one_zero_scope_only(self):
        derived, metadata = producer.derive_header()
        self.assertEqual(derived, (ROOT / 'reference/legacy/cpp/rauh_lp23_zero_replay.hpp').read_bytes())
        parent = (ROOT / 'reference/legacy/cpp/rauh_stage2_extended_replay.hpp').read_bytes()
        self.assertEqual(derived.replace(metadata['new'].encode(), metadata['old'].encode(), 1), parent)
        self.assertIn(b'if(s.lp!=1)', derived)  # Native active categorical guard remains.
        self.assertIn(b'if(s.values.size()>=512)', derived)

    def test_new_observer_import_does_not_mutate_old_modules(self):
        old = importlib.import_module('capture_rauh_stage2_extended_profile_replay')
        before = copy.deepcopy(old.provenance()); old_header = old.derive_header()[0]
        producer.provenance()
        self.assertEqual(old.provenance(), before)
        self.assertEqual(old.derive_header()[0], old_header)
        self.assertNotEqual(before['oracle'], producer.provenance()['oracle'])


if __name__ == '__main__': unittest.main()
