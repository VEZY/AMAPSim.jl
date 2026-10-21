"""Offline native Merisier zero-U, pruning identity and physical-state checks."""
import copy, hashlib, importlib, json, tempfile, tomllib, unittest
from pathlib import Path
import capture_merisier_stage2_state_replay as producer
import extract_merisier_stage2_state_replay as extractor

ROOT = Path(__file__).resolve().parents[3]
FIXTURE = ROOT / 'test/fixtures/merisier_stage2_state_replay'


class MerisierNativeStateTests(unittest.TestCase):
    def setUp(self):
        self.index = tomllib.loads((FIXTURE / 'index.toml').read_text())
        self.zeros = tomllib.loads((FIXTURE / 'zero-draws.toml').read_text())
        self.physical = tomllib.loads((FIXTURE / 'final-expected.toml').read_text())
        self.supplement = (FIXTURE / 'supplement.jsonl').read_bytes()
        self.raw = extractor.reconstruct(self.supplement)
        self.rows = extractor.rows(self.raw)

    def test_index_authenticates_artifacts_and_imported_tool_inventory(self):
        for table, base in [('artifacts', FIXTURE), ('dependencies', ROOT), ('tools', ROOT)]:
            for reference in self.index[table].values():
                self.assertEqual(extractor.sha((base / reference['path']).read_bytes()), reference['sha256'])
        required = ['extract_mechanisms.py','extract_rauh_final_mtg_replay.py','rauh_final_mtg_snapshot.hpp','capture_categorical_profile_replay.py','categorical_replay_validation.py','extract_merisier_stage2_state_replay.py','capture_merisier_stage2_state_replay.py','merisier_stage2_zero_support.hpp']
        self.assertTrue(set(required).issubset(self.index['tools']))
        self.assertEqual(set(path.name for path in FIXTURE.iterdir()), set(self.index['artifacts']) | {'index.toml'})

    def test_native_record_strict_replay_and_completed_status_are_bound(self):
        for name in ['capture-manifest.json','record-capture-manifest.json']:
            cap = json.loads((FIXTURE / name).read_text())
            self.assertEqual(cap['raw_sha256'], extractor.sha(self.raw))
            self.assertEqual(cap['oracle'], producer.ORACLE)
            self.assertEqual((cap['profile_completed'],cap['uniform_count'],cap['process_exitcode'],cap['termsignal'],cap['harness_exitcode']), (True,229,1,0,0))
        self.assertEqual(self.index['reconstruction']['full_raw_sha256'], extractor.sha(self.raw))

    def test_independent_reextraction_reproduces_both_documents_exactly(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'raw.jsonl'; path.write_bytes(self.raw)
            zeros, physical, supplement = extractor.extract(path, FIXTURE / 'capture-manifest.json')
        for data, expected, filename in [(zeros,self.zeros,'zero-draws.toml'),(physical,self.physical,'final-expected.toml')]:
            data['provenance'].update(record_raw_sha256=extractor.sha(self.raw),record_capture_manifest_sha256=extractor.sha((FIXTURE / 'record-capture-manifest.json').read_bytes()))
            self.assertEqual(data, expected)
            self.assertEqual(extractor.serializer.toml_bytes(data), (FIXTURE / filename).read_bytes())
        self.assertEqual(supplement, self.supplement)

    def test_only_new_observations_are_inserted_and_old229_calls_unchanged(self):
        stripped = b''.join(line for line in self.raw.splitlines(keepends=True) if not producer.is_added(json.loads(line)))
        self.assertEqual(stripped, extractor.base_raw())
        self.assertEqual(extractor.split_raw(self.raw), self.supplement)
        self.assertEqual(sum(row['record_kind'] in extractor.DRAW_KINDS for row in self.rows),229)
        self.assertEqual(sum(row['record_kind'] == 'bud_event_begin' for row in self.rows),123)
        self.assertEqual(sum(row['record_kind'] == 'pruning_total' for row in self.rows),9)

    def test_source_order_measured_zero_counts_and_first_real_cycle_context(self):
        self.assertEqual(self.zeros['summary'],dict(zero_count=108,binomial_zero_count=53,categorical_zero_count=55,categorical_by_lateral_production={'1':55}))
        self.assertEqual((self.zeros['event_count'],self.zeros['uniform_count']),(123,229))
        rows = self.zeros['zero_draws']; self.assertEqual([row['zero_draw_index'] for row in rows],list(range(1,109)))
        self.assertEqual([row['source_record_index'] for row in rows],sorted(set(row['source_record_index'] for row in rows)))
        first = rows[0]
        self.assertEqual(tuple(first[key] for key in ('event_index','axis_id','time','gu_index_zero_based','cycle_index_zero_based','test_cursor_zero_based','n','p','d','result','preformation_max_test_count','preformation_two_zone','growth_unit_test_count_before','uniforms_before')), (1,1,.0025,0,0,-1,3,1,0,3,400,1,0,2))

    def test_native_signed_transition_is_preserved_without_normalization(self):
        categories = [row for row in self.zeros['zero_draws'] if row['role_code'] == 7]
        signed = [row for row in categories if row['probabilities'] == [1,1,-1]]
        self.assertEqual(len(signed),15)
        self.assertTrue(all(row['cumulative_probabilities'] == [1,2,1] and row['result_zero_based'] == 0 and row['uniform_count'] == 0 for row in signed))

    def test_physical_hierarchy_keeps_empty_axes_and_surviving_constructor_ids(self):
        self.assertEqual(self.physical['summary'],dict(axis_count=55,growth_unit_count=44,cycle_count=44,zone_count=48,test_count=105,internode_count=105))
        self.assertEqual(sum(len(self.physical[section]) for section in ['axes','growth_units','cycles','zones','tests','internodes']),401)
        self.assertEqual(sum(row['growth_unit_count'] == 0 for row in self.physical['axes']),12)
        constructors = [row['axis_id'] for row in self.rows if row['record_kind'] == 'residence_context' and row['role_code'] == 4]
        self.assertEqual(constructors,list(range(1,65)))
        removed = {row['axis_id'] for row in self.rows if row['record_kind'] == 'pruning_total'}
        self.assertEqual({row['axis_id'] for row in self.physical['axes']},set(constructors)-removed)
        self.assertEqual(extractor.structure.validate_structure(self.physical), self.physical)

    def test_no_logical_births_or_lengths_are_inferred_for_containers(self):
        for section in ['growth_units','cycles','zones','tests']:
            self.assertFalse(any('birth_time' in row for row in self.physical[section]))
        first = self.physical['internodes'][0]
        self.assertEqual(first['birth_time'],.0025)
        self.assertEqual(first['physiological_age_inherited_from_growth_unit'],1)
        self.assertFalse(any('length' in row for row in self.physical['internodes']))

    def test_invalid_preformation_result_probability_and_context_are_rejected(self):
        for field,value in [('result',99),('n',-1),('p',.5),('uniform_count',1),('call_index',1),('rounded_n',0),('law_code',4),('event_index',0)]:
            rows = copy.deepcopy(self.rows)
            row = next(row for row in rows if row['record_kind'] == 'preformation_binomial_deterministic'); row[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError): producer.validate_added_rows(rows)

    def test_new_scope_will_not_silently_admit_active_lp2_categorical(self):
        row = next(row for row in self.rows if row['record_kind'] == 'categorical_deterministic')
        malformed = dict(row,lateral_production_index=2,record_kind='categorical_draw')
        with self.assertRaisesRegex(ValueError,'active categorical'): producer.validate_added_rows([malformed])
        missing_semantic = dict(row,lateral_production_index=2)
        with self.assertRaisesRegex(ValueError,'unfinished'): producer.validate_added_rows([missing_semantic])

    def test_missing_physical_owner_and_mislabelled_test_are_rejected(self):
        for section in ['growth_units','cycles','zones','tests','internodes']:
            data = copy.deepcopy(self.physical); data[section].pop(0)
            with self.subTest(section=section), self.assertRaises(ValueError): extractor.structure.validate_structure(data)
        data = copy.deepcopy(self.physical); data['internodes'][0]['physiological_age_inherited_from_growth_unit'] = 999
        with self.assertRaises(ValueError): extractor.structure.validate_structure(data)

    def test_corrupted_supplement_cannot_replace_old_native_data(self):
        rows = extractor.rows(self.supplement); rows[0]['before_base_line_one_based'] = 0
        with self.assertRaises(ValueError): extractor.reconstruct(b''.join((json.dumps(row)+'\n').encode() for row in rows))
        rows = extractor.rows(self.supplement); rows[0]['raw_line'] = extractor.base_raw().splitlines(keepends=True)[0].decode()
        with self.assertRaises(ValueError): extractor.reconstruct(b''.join((json.dumps(row)+'\n').encode() for row in rows))

    def test_changed_native_raw_cannot_reuse_capture_manifest(self):
        changed = self.raw.replace(b'"preformation_max_test_count":400',b'"preformation_max_test_count":401',1)
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'changed.jsonl'; path.write_bytes(changed)
            with self.assertRaisesRegex(ValueError,'provenance'): extractor.extract(path,FIXTURE / 'capture-manifest.json')

    def test_header_derivation_and_old_imports_stay_immutable(self):
        header, metadata = producer.derive_header()
        self.assertEqual(header,(ROOT/'reference/legacy/cpp/merisier_stage2_state_replay.hpp').read_bytes())
        self.assertIn(b'if(s.lp!=1)',header)
        self.assertIn(b'if(s.values.size()>=256)',header)
        self.assertEqual(metadata['parent_header_sha256'],producer.PARENT_HEADER_SHA256)
        old = importlib.import_module('capture_categorical_profile_replay')
        before = copy.deepcopy(old.provenance()); producer.provenance()
        self.assertEqual(old.provenance(),before)
        self.assertNotEqual(before['oracle'],producer.provenance()['oracle'])


if __name__ == '__main__': unittest.main()
