"""Offline tests for the bounded source prefix; never compile or run a plant."""
import copy,hashlib,json,tempfile,tomllib,unittest
from pathlib import Path
import capture_negative_endpoint_replay as producer
import audit_negative_endpoint_prefix as audit
import audit_unsupported_endpoint_prefix as unsupported
ROOT=Path(__file__).resolve().parents[3]
FIXTURE=ROOT/'test/fixtures/negative_endpoint_replay'

class EndpointPrefixTests(unittest.TestCase):
    def test_authentic_prefix_and_strict_replay(self):
        index=tomllib.loads((FIXTURE/'index.toml').read_text())
        self.assertEqual(index['provenance']['source_tree_sha256'],producer.SOURCE_TREE_SHA256)
        for ref in index['provenance'].values():
            if isinstance(ref,dict)and 'path'in ref:self.assertEqual(hashlib.sha256((ROOT/ref['path']).read_bytes()).hexdigest(),ref['sha256'])
        for case in index['cases']:
            with self.subTest(case=case['id']):
                for key in ['input','tape','raw','capture_manifest','expected','record_raw','record_capture_manifest','record_values','process_status','record_process_status']:
                    ref=case[key];self.assertEqual(hashlib.sha256((FIXTURE/ref['path']).read_bytes()).hexdigest(),ref['sha256'])
                raw=(FIXTURE/case['raw']['path']).read_bytes()
                self.assertEqual(raw,(FIXTURE/case['record_raw']['path']).read_bytes())
                values=producer.record_values(FIXTURE/case['record_values']['path']);tape=producer.tape_rows(FIXTURE/case['tape']['path'])
                result=(audit.inspect_prefix if case['profile']=='rauh' else unsupported.inspect_prefix)(raw,values,tape)
                self.assertEqual(result['terminal']['event_count'],case['event_count']);self.assertEqual(len(result['residences']),case['uniform_count'])
                self.assertFalse(result['terminal']['profile_completed'])
                self.assertEqual(result['terminal']['process_exitcode'],86 if case['profile']=='rauh' else 88)
                self.assertEqual(result['terminal']['harness_exitcode'],1 if case['profile']=='rauh' else 0)
                self.assertEqual(result['residences'][0]['query_reference_age'],0)
                self.assertEqual(result['residences'][1]['query_reference_age'],1)
                expected=tomllib.loads((FIXTURE/case['expected']['path']).read_text())
                for key in ['residences','events','branches','terminal','pending_event']+(['pending_residence']if case['profile']=='rauh'else[]):self.assertEqual(result[key],expected[key])
                self.assertEqual(expected['provenance']['raw_sha256'],case['raw']['sha256'])
                self.assertEqual(expected['provenance']['capture_manifest_sha256'],case['capture_manifest']['sha256'])

    def setUp(self):
        case=tomllib.loads((FIXTURE/'index.toml').read_text())['cases'][0]
        self.rows=[json.loads(line)for line in (FIXTURE/case['raw']['path']).read_text().splitlines()]
        self.values=producer.record_values(FIXTURE/case['record_values']['path']);self.tape=producer.tape_rows(FIXTURE/case['tape']['path'])

    def check_bad(self,rows=None,values=None,tape=None):
        raw=b'\n'.join(json.dumps(r).encode()for r in (self.rows if rows is None else rows))+b'\n'
        with self.assertRaises((ValueError,KeyError)):audit.inspect_prefix(raw,self.values if values is None else values,self.tape if tape is None else tape)

    def test_changed_uniform_fails(self):
        tape=copy.deepcopy(self.tape);tape[0]['value']=.5;self.check_bad(tape=tape)
    def test_changed_context_fails(self):
        tape=copy.deepcopy(self.tape);tape[2]['axis_id']+=1;self.check_bad(tape=tape)
    def test_missing_residence_end_fails(self):
        rows=copy.deepcopy(self.rows);del rows[next(i for i,r in enumerate(rows)if r['record_kind']=='residence_end')];self.check_bad(rows=rows)
    def test_missing_event_end_fails(self):
        rows=copy.deepcopy(self.rows);del rows[next(i for i,r in enumerate(rows)if r['record_kind']=='bud_event_end')];self.check_bad(rows=rows)
    def test_fake_completion_fails(self):
        rows=copy.deepcopy(self.rows);rows[-1]['record_kind']='oracle_complete';self.check_bad(rows=rows)
    def test_wrong_failure_fails(self):
        rows=copy.deepcopy(self.rows);rows[-1]['reason']='unscoped_random';self.check_bad(rows=rows)
    def test_result_or_query_binding_fails(self):
        for key,value in [('result',1),('query_reference_age',91)]:
            rows=copy.deepcopy(self.rows);next(r for r in rows if r['record_kind']=='residence_end')[key]=value;self.check_bad(rows=rows)
    def test_unreported_raw_kind_fails(self):
        rows=copy.deepcopy(self.rows);rows.insert(0,dict(schema_version=1,record_kind='hidden_random'));self.check_bad(rows=rows)
    def test_missing_and_leftover_tape_fails(self):
        self.check_bad(tape=self.tape[:-1]);self.check_bad(tape=self.tape+[self.tape[-1]])
    def test_parser_rejects_domain_columns_and_role(self):
        with tempfile.TemporaryDirectory()as d:
            p=Path(d)/'tape'
            for text,reader in [('nan\n',producer.record_values),('1\n',producer.record_values),('0.25 0.75\n',producer.record_values),('0 1 0 -1 -1 -1 6 3 -1 1 0 1 .25\n',producer.tape_rows),('0 1 0 -1 -1 -1 4 3 -1 1 0 1\n',producer.tape_rows)]:
                p.write_text(text)
                with self.subTest(text=text),self.assertRaises(ValueError):reader(p)
    def test_historical_producers_remain_pinned(self):
        for name,wanted in [('capture_short_profile_replay.py','ae093dd1ac6a61951b2b09c8f6f9c23e27b87c97e803d8ae1694c9ad45611ea1'),('short_profile_replay.hpp','7f6f3f20939c594e77ed3d7189d9d4bf7fd8bb9be9ed23b45f1c8159d03edd7f'),('capture_mixed_replay.py','521dda3e2137f5fb2ac0de5ea7dfe361aa1c26e787813a54be5605913996a3bd'),('mixed_replay.hpp','16df72c94b7c8231bdfd83d524c96d2c67b9efecd8439126c51ea1ad26e81fc2')]:
            self.assertEqual(hashlib.sha256((Path(__file__).parent/name).read_bytes()).hexdigest(),wanted)

class UnsupportedPrefixTests(unittest.TestCase):
    def setUp(self):
        self.case=tomllib.loads((FIXTURE/'index.toml').read_text())['cases'][1]
        self.raw=(FIXTURE/self.case['raw']['path']).read_bytes()
        self.values=producer.record_values(FIXTURE/self.case['record_values']['path'])
        self.tape=producer.tape_rows(FIXTURE/self.case['tape']['path'])
    def bad(self,transform):
        rows=[json.loads(l)for l in self.raw.splitlines()];transform(rows)
        with self.assertRaises((ValueError,KeyError)):unsupported.inspect_prefix(b'\n'.join(json.dumps(r).encode()for r in rows),self.values,self.tape)
    def test_unsupported_prefix_positive(self):
        d=unsupported.extract(FIXTURE/self.case['raw']['path'],FIXTURE/self.case['capture_manifest']['path'],FIXTURE/self.case['tape']['path'],FIXTURE/self.case['record_values']['path'])
        self.assertEqual((len(d['events']),len(d['residences']),len(d['branches'])),(20,27,8))
        self.assertEqual(d['terminal']['p'],.4000000059604645)
        self.assertFalse(d['terminal']['requested_stage_completed'])
    def test_missing_event_end(self):
        self.bad(lambda r:r.pop(next(i for i,v in enumerate(r)if v['record_kind']=='bud_event_end')))
    def test_fake_success(self):
        self.bad(lambda r:r[-1].update(stop_kind='stage_complete',profile_completed=True))
    def test_wrong_terminal_actor(self):
        self.bad(lambda r:r[-1].update(axis_id=99))
    def test_wrong_residence_query(self):
        self.bad(lambda r:next(v for v in r if v['record_kind']=='residence_end').update(query_reference_age=999))
    def test_missing_or_leftover_tape(self):
        for tape in [self.tape[:-1],self.tape+[self.tape[-1]]]:
            with self.assertRaises(ValueError):unsupported.inspect_prefix(self.raw,self.values,tape)
    def test_unsupported_does_not_consume_uniform(self):
        d=unsupported.inspect_prefix(self.raw,self.values,self.tape)
        self.assertEqual(d['terminal']['uniform_count'],len(self.tape))
        self.assertEqual(d['terminal']['pending_event_index'],d['events'][-1]['event_index']+1)

if __name__=='__main__':unittest.main()
