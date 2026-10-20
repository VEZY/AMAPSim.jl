"""Offline incremental-capacity/provenance checks, no simulator invocation."""
import hashlib,json,tempfile,tomllib,unittest
from pathlib import Path
from unittest.mock import patch
import capture_lateral_birth_replay as wrapper
import extract_lateral_birth_replay as extractor

class IncrementalCapacityTests(unittest.TestCase):
    def test_single_reviewed_header_derivation(self):
        original=(wrapper.HERE/'negative_endpoint_replay.hpp').read_bytes();derived=wrapper.derive_header()
        self.assertEqual(hashlib.sha256(original).hexdigest(),wrapper.HEADER_SHA256)
        self.assertEqual(derived,original.replace(wrapper.OLD.encode(),wrapper.NEW.encode(),1))
        self.assertEqual(derived.count(wrapper.NEW.encode()),1)
        self.assertIn(b'event>512',derived)
        self.assertEqual(wrapper.provenance()['derived_header_sha256'],hashlib.sha256(derived).hexdigest())
    def test_changed_base_pin_refused(self):
        with patch.object(wrapper,'BASE_SHA256','0'*64),self.assertRaises(ValueError):wrapper.derive_header()
    def test_changed_header_pin_refused(self):
        with patch.object(wrapper,'HEADER_SHA256','0'*64),self.assertRaises(ValueError):wrapper.derive_header()
    def test_256_values_pass_257_fail(self):
        with tempfile.TemporaryDirectory()as d:
            p=Path(d)/'values';p.write_text('.25\n'*256)
            self.assertEqual(wrapper.chunked(p,wrapper._original_record),[.25]*256)
            p.write_text('.25\n'*257)
            with self.assertRaises(ValueError):wrapper.chunked(p,wrapper._original_record)
    def test_values_after_first_chunk_still_validated(self):
        with tempfile.TemporaryDirectory()as d:
            p=Path(d)/'values'
            for value in ['nan','1','-.1','.25 .75']:
                p.write_text('.25\n'*64+value+'\n')
                with self.subTest(value=value),self.assertRaises(ValueError):wrapper.chunked(p,wrapper._original_record)
    def test_tape256_contexts_and_last_chunk_validation(self):
        with tempfile.TemporaryDirectory()as d:
            p=Path(d)/'tape';line='0 1 0 -1 -1 -1 4 3 -1 1 0 1 .25\n';p.write_text(line*256)
            self.assertEqual(len(wrapper.chunked(p,wrapper._original_tape)),256)
            p.write_text(line*255+line.replace('4 3','9 3'))
            with self.assertRaises(ValueError):wrapper.chunked(p,wrapper._original_tape)
    def test_ascii_and_empty_values_guard(self):
        with tempfile.TemporaryDirectory()as d:
            p=Path(d)/'values'
            for raw in [b'',b'\0.25',b'\xff',b' '*65536]:
                p.write_bytes(raw)
                with self.subTest(raw=raw[:4]),self.assertRaises((ValueError,UnicodeError)):wrapper.chunked(p,wrapper._original_record)

class CompletedSourceFixtureTests(unittest.TestCase):
    def setUp(self):
        self.repo=Path(__file__).resolve().parents[3]
        self.root=self.repo/'test/fixtures/lateral_birth_replay'
        self.index=tomllib.loads((self.root/'index.toml').read_text());self.case=self.index['cases'][0]
    def read_case(self):
        c=self.case;return extractor.extract(self.root/c['raw']['path'],self.root/c['capture_manifest']['path'],self.root/c['tape']['path'],self.root/c['record_values']['path'])
    def test_closed_raw_derivation_and_pins(self):
        for ref in self.index['provenance'].values():
            if isinstance(ref,dict)and 'path'in ref:self.assertEqual(hashlib.sha256((self.repo/ref['path']).read_bytes()).hexdigest(),ref['sha256'])
        for key in ['input','tape','raw','capture_manifest','expected','record_raw','record_capture_manifest','record_values','process_status','record_process_status']:
            ref=self.case[key];self.assertEqual(hashlib.sha256((self.root/ref['path']).read_bytes()).hexdigest(),ref['sha256'])
        self.assertEqual((self.root/self.case['raw']['path']).read_bytes(),(self.root/self.case['record_raw']['path']).read_bytes())
        expected=tomllib.loads((self.root/self.case['expected']['path']).read_text());actual=self.read_case()
        for key in ['residences','events','branches','manifest','axes','terminal']:self.assertEqual(actual[key],expected[key])
        self.assertEqual((len(actual['residences']),len(actual['events']),len(actual['branches']),len(actual['axes'])),(73,29,29,30))
        self.assertTrue(actual['terminal']['requested_stage_completed'])
        self.assertEqual(actual['terminal']['process_exitcode'],1)
        self.assertNotIn('pending_event',actual)
        derived=self.root/'derived-negative-endpoint.hpp';self.assertEqual(derived.read_bytes(),wrapper.derive_header())
    def bad_capture(self,transform):
        cap=json.loads((self.root/self.case['capture_manifest']['path']).read_text());transform(cap)
        with tempfile.TemporaryDirectory()as d:
            p=Path(d)/'capture.json';p.write_text(json.dumps(cap))
            with self.assertRaises((ValueError,KeyError)):extractor.extract(self.root/self.case['raw']['path'],p,self.root/self.case['tape']['path'],self.root/self.case['record_values']['path'])
    def test_wrong_raw_hash_rejected(self):self.bad_capture(lambda c:c.update(raw_sha256='0'*64))
    def test_wrong_wrapper_capacity_rejected(self):self.bad_capture(lambda c:c['incremental_wrapper'].update(uniform_capacity=1024))
    def test_interrupted_or_incomplete_process_rejected(self):
        self.bad_capture(lambda c:c.update(termsignal=15));self.bad_capture(lambda c:c.update(profile_completed=False))
    def test_missing_or_leftover_uniforms_rejected(self):
        source=(self.root/self.case['tape']['path']).read_text();lines=[l for l in source.splitlines()if l and not l.startswith('#')]
        for selected in [lines[:-1],lines+[lines[-1]]]:
            with tempfile.TemporaryDirectory()as d:
                p=Path(d)/'tape';p.write_text('\n'.join(selected)+'\n')
                with self.assertRaises(ValueError):extractor.extract(self.root/self.case['raw']['path'],self.root/self.case['capture_manifest']['path'],p,self.root/self.case['record_values']['path'])

class UnsupportedSourceFixtureTests(unittest.TestCase):
    def setUp(self):
        self.repo=Path(__file__).resolve().parents[3];self.root=self.repo/'test/fixtures/lateral_birth_replay'
        self.case=tomllib.loads((self.root/'index.toml').read_text())['cases'][1]
    def test_merisier_raw_only_prefix_and_pins(self):
        for key in ['input','tape','raw','capture_manifest','expected','record_raw','record_capture_manifest','record_values','process_status','record_process_status']:
            ref=self.case[key];self.assertEqual(hashlib.sha256((self.root/ref['path']).read_bytes()).hexdigest(),ref['sha256'])
        self.assertEqual((self.root/self.case['raw']['path']).read_bytes(),(self.root/self.case['record_raw']['path']).read_bytes())
        actual=extractor.extract(self.root/self.case['raw']['path'],self.root/self.case['capture_manifest']['path'],self.root/self.case['tape']['path'],self.root/self.case['record_values']['path'])
        expected=tomllib.loads((self.root/self.case['expected']['path']).read_text())
        for key in ['residences','events','branches','pending_event','terminal']:self.assertEqual(actual[key],expected[key])
        self.assertEqual((len(actual['residences']),len(actual['events']),len(actual['branches'])),(27,20,8))
        self.assertFalse(actual['profile_completed']);self.assertFalse(actual['terminal']['requested_stage_completed'])
        self.assertEqual(actual['terminal']['law'],'bernoulli');self.assertEqual(actual['terminal']['p'],.4000000059604645)
        self.assertEqual(actual['terminal']['pending_event_index'],21)
        self.assertNotIn('manifest',actual)
    def test_merisier_unsupported_is_not_a_completed_source_run(self):
        cap=json.loads((self.root/self.case['capture_manifest']['path']).read_text());cap.update(profile_completed=True,process_exitcode=1)
        with tempfile.TemporaryDirectory()as d:
            p=Path(d)/'capture.json';p.write_text(json.dumps(cap))
            with self.assertRaises(ValueError):extractor.extract(self.root/self.case['raw']['path'],p,self.root/self.case['tape']['path'],self.root/self.case['record_values']['path'])
    def test_unsupported_did_not_consume_28th_uniform(self):
        rows=[json.loads(l)for l in (self.root/self.case['raw']['path']).read_text().splitlines()]
        self.assertEqual(rows[-1]['record_kind'],'endpoint_terminal')
        self.assertEqual(rows[-1]['uniform_count'],27)
        self.assertEqual(len([r for r in rows if r['record_kind']=='residence_draw']),27)
        self.assertEqual(rows[-1]['role_code'],0) # No callsite role was observed for the rejected law.

if __name__=='__main__':unittest.main()
