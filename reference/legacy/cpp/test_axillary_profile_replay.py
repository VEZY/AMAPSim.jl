"""Offline source-fixture, context-binding and strict-tape regression checks."""
import copy,hashlib,json,tempfile,tomllib,unittest
from pathlib import Path
import capture_axillary_profile_replay as producer
import extract_axillary_profile_replay as extractor

ROOT=Path(__file__).resolve().parents[3]
FIXTURE=ROOT/'test/fixtures/axillary_profile_replay'

class AxillarySourceTests(unittest.TestCase):
    def setUp(self):
        self.index=tomllib.loads((FIXTURE/'index.toml').read_text());self.case=self.index['cases'][0]
        self.raw=(FIXTURE/self.case['raw']['path']).read_bytes();self.rows=[json.loads(line)for line in self.raw.splitlines()]
        self.values=producer.capacity.chunked(FIXTURE/self.case['record_values']['path'],producer.capacity._original_record)
        self.tape=producer.tape_rows(FIXTURE/self.case['tape']['path'])
    def validate(self,rows=None,expected=True):return producer.validate_rows(self.rows if rows is None else rows,self.values,self.tape if expected else None)
    def test_authenticated_raw_derivation(self):
        for ref in self.index['provenance'].values():
            if isinstance(ref,dict)and'path'in ref:self.assertEqual(hashlib.sha256((ROOT/ref['path']).read_bytes()).hexdigest(),ref['sha256'])
        for key in ['input','tape','raw','capture_manifest','expected','record_raw','record_capture_manifest','record_values','process_status','record_process_status']:
            ref=self.case[key];self.assertEqual(hashlib.sha256((FIXTURE/ref['path']).read_bytes()).hexdigest(),ref['sha256'])
        self.assertEqual(self.raw,(FIXTURE/self.case['record_raw']['path']).read_bytes())
        actual=extractor.extract(FIXTURE/self.case['raw']['path'],FIXTURE/self.case['capture_manifest']['path'],FIXTURE/self.case['tape']['path'],FIXTURE/self.case['record_values']['path'])
        expected=tomllib.loads((FIXTURE/self.case['expected']['path']).read_text())
        for key in ['calls','residences','axillary_calls','events','branches','manifest','axes','terminal']:self.assertEqual(actual[key],expected[key])
        self.assertEqual((len(actual['calls']),len(actual['residences']),len(actual['axillary_calls']),len(actual['events']),len(actual['branches']),len(actual['axes'])),(38,34,4,22,11,12))
        self.assertEqual(actual['residences'],[c for c in actual['calls']if c['call_kind']=='residence'])
        self.assertEqual(actual['axillary_calls'],[c for c in actual['calls']if c['call_kind']=='axillary_bernoulli'])
        self.assertEqual([c['call_index']for c in actual['calls']],list(range(1,39)))
        first=actual['axillary_calls'][0]
        self.assertEqual((first['call_index'],first['mechanism_source_code'],first['lateral_production_index'],first['test_cursor_zero_based'],first['query_reference_age'],first['current_reference_age'],first['uniform_value'],first['result']),(28,2,1,11,0,1,.625,0))
        self.assertTrue(actual['terminal']['requested_stage_completed'])
    def test_record_without_tape_also_validates(self):self.assertEqual(self.validate(expected=False),self.tape)
    def test_begin_draw_end_age_birth_law_binding(self):
        kinds=['axillary_begin','axillary_draw','axillary_end','negative_binomial_begin','residence_draw','residence_end']
        for kind in kinds:
            for key in ['query_reference_age','current_reference_age','birth_time','law_code']:
                rows=copy.deepcopy(self.rows);row=next(r for r in rows if r['record_kind']==kind);row[key]+=9
                with self.subTest(kind=kind,key=key),self.assertRaises(ValueError):self.validate(rows,expected=False)
    def test_law_families_cannot_mix(self):
        for old,new in [('axillary_draw','residence_draw'),('axillary_end','residence_end'),('residence_draw','axillary_draw'),('residence_end','axillary_end')]:
            rows=copy.deepcopy(self.rows);next(r for r in rows if r['record_kind']==old)['record_kind']=new
            with self.subTest(old=old),self.assertRaises(ValueError):self.validate(rows,expected=False)
    def test_record_scope_arguments_and_extras(self):
        for kind in ['axillary_begin','axillary_draw','axillary_end']:
            for key,value in [('n',2),('p',.5),('d',1),('trial_index',2),('lateral_production_index',2),('mechanism_source_code',1),('whorl_slot',0)]:
                rows=copy.deepcopy(self.rows);next(r for r in rows if r['record_kind']==kind)[key]=value
                with self.subTest(kind=kind,key=key),self.assertRaises(ValueError):self.validate(rows,expected=False)
        for key in ['lateral_production_index','whorl_slot','whorl_size']:
            rows=copy.deepcopy(self.rows);next(r for r in rows if r['record_kind']=='residence_draw')[key]=1
            with self.subTest(key=key),self.assertRaises(ValueError):self.validate(rows,expected=False)
    def test_extra_random_draw_rejected(self):
        rows=copy.deepcopy(self.rows);i=next(i for i,r in enumerate(rows)if r['record_kind']=='axillary_draw');rows.insert(i+1,copy.deepcopy(rows[i]))
        with self.assertRaises(ValueError):self.validate(rows,expected=False)
    def test_native_comparison_and_float32_uniform(self):
        for key,value in [('result',1),('uniform_float',.624),('uniform_count',2)]:
            rows=copy.deepcopy(self.rows);next(r for r in rows if r['record_kind']=='axillary_end')[key]=value
            with self.subTest(key=key),self.assertRaises(ValueError):self.validate(rows,expected=False)
    def test_missing_or_leftover_tape(self):
        for tape in [self.tape[:-1],self.tape+[self.tape[-1]]]:
            with self.assertRaises(ValueError):producer.validate_rows(self.rows,self.values,tape)
    def test_sixteen_columns_keep_uniform_at_column_thirteen(self):
        first=next(r for r in self.tape if r['role_code']==6)
        self.assertEqual(first['value'],.625);self.assertEqual(first['whorl_size'],1)
        with tempfile.TemporaryDirectory()as d:
            p=Path(d)/'tape'
            for row in [dict(first,role_code=99),dict(first,p=.5),dict(first,whorl_slot=2),dict(first,role_code=4)]:
                p.write_text(' '.join(format(row[k],'.17g')for k in producer.COLUMNS)+'\n')
                with self.subTest(row=row),self.assertRaises(ValueError):producer.tape_rows(p)
    def test_uniform_budget_is_pending_not_outcome(self):
        i=next(i for i,r in enumerate(self.rows)if r['record_kind']=='axillary_draw');rows=copy.deepcopy(self.rows[:i]);begin=rows[-1]
        terminal={k:v for k,v in begin.items()if k not in ['record_kind']};terminal.update(record_kind='endpoint_terminal',stop_kind='uniform_budget',uniform_count=27,capacity=27,profile_completed=False)
        rows.append(terminal)
        self.assertEqual(len(producer.validate_rows(rows,self.values,self.tape[:27])),27)
        self.assertNotIn('result',terminal)
        self.assertFalse(terminal['profile_completed'])
    def test_source_completion_cannot_be_forged(self):
        rows=copy.deepcopy(self.rows);rows.pop()
        with self.assertRaises(ValueError):self.validate(rows)
    def test_capture_hash_and_scope_guard(self):
        cap=json.loads((FIXTURE/self.case['capture_manifest']['path']).read_text())
        for key,value in [('raw_sha256','0'*64),('oracle','other'),('termsignal',15)]:
            altered=copy.deepcopy(cap);altered[key]=value
            with tempfile.TemporaryDirectory()as d:
                p=Path(d)/'cap.json';p.write_text(json.dumps(altered))
                with self.subTest(key=key),self.assertRaises(ValueError):extractor.extract(FIXTURE/self.case['raw']['path'],p,FIXTURE/self.case['tape']['path'],FIXTURE/self.case['record_values']['path'])
    def test_previous_producers_remain_byte_pinned(self):
        for name,wanted in [('capture_negative_endpoint_replay.py','397e661414e677d14ce3bc1394d2037188d1044efbdce708f3e6c77191d61dd3'),('negative_endpoint_replay.hpp','874b4b8054559669f81f906fc16ea79f8b6ba9cc08459865685d03a9a140403f'),('capture_lateral_birth_replay.py','0b4cc00fd1fa1b9659cd109b6988ea35c4bff5eb9f999db24b9f31de4f631707')]:self.assertEqual(hashlib.sha256((Path(__file__).parent/name).read_bytes()).hexdigest(),wanted)

if __name__=='__main__':unittest.main()
