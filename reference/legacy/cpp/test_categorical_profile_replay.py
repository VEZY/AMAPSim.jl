"""Offline authentic source observations and narrow native-CDF replay guards."""
import copy,hashlib,json,subprocess,sys,tempfile,tomllib,unittest
from pathlib import Path
from unittest.mock import patch
import capture_categorical_profile_replay as producer
import categorical_replay_validation as validation
import extract_categorical_profile_replay as extractor
ROOT=Path(__file__).resolve().parents[3]
FIXTURE=ROOT/'test/fixtures/categorical_profile_replay'

class NativeCumulativeContractTests(unittest.TestCase):
    def test_signed_residual_and_native_sequential_cdf_are_not_a_normalized_pmf(self):
        p=[validation.f32(.8),1,validation.f32(-.8)]
        self.assertEqual(validation.native_cdf(p),[.800000011920929,1.7999999523162842,.9999999403953552])
        self.assertEqual(validation.native_result(p,.125),0)
        self.assertEqual(validation.native_result(p,.9),1)
        # A previous threshold crosses although the final threshold does not.
        self.assertEqual(validation.f32(.999999999),1)
        self.assertEqual(validation.native_result(p,.999999999),1)
        self.assertLess(p[2],0)
    def test_exact_threshold_and_float32_rounding_use_native_first_crossing(self):
        p=[.5,.5,0]
        self.assertEqual(validation.native_result(p,.49999999),1) # rounds to .5
        self.assertEqual(validation.native_result(p,.25),0)
        self.assertEqual(validation.native_result(p,.5),1)
        with self.assertRaises(ValueError):validation.native_result([0,0,0],.25)
    def test_deterministic_shortcuts_and_alias_semantics_remain_separate(self):
        for p,result in [([1,0,0],0),([0,1,0],1),([0,0,1],2)]:self.assertEqual(validation.deterministic_result(p),result)
        self.assertIsNone(validation.deterministic_result([.5,.5,0]))
        for old in [0,8,9,10]:self.assertEqual(validation.semantic_state(old,0),old);self.assertEqual(validation.previous_family(old),0)
        for old in [1,2,4,6]:self.assertEqual(validation.semantic_state(old,1),0);self.assertEqual(validation.previous_family(old),2)
        self.assertEqual(validation.previous_family(3),3);self.assertEqual(validation.previous_family(255),255)
        self.assertEqual(validation.semantic_state(255,2),3)

class AuthenticCategoricalReplayTests(unittest.TestCase):
    def setUp(self):
        self.index=tomllib.loads((FIXTURE/'index.toml').read_text());self.case=self.index['cases'][0]
        self.paths={k:FIXTURE/self.case[k]['path']for k in ['input','tape','raw','capture_manifest','expected','record_raw','record_capture_manifest','record_values','process_status','record_process_status']}
        self.rows=[json.loads(line)for line in self.paths['raw'].read_bytes().splitlines()]
        self.values=producer.capacity.chunked(self.paths['record_values'],producer.capacity._original_record);self.tape=validation.tape_rows(self.paths['tape'])
    def test_authentic_source_only_projection_and_every_retained_hash(self):
        for key,path in self.paths.items():self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(),self.case[key]['sha256'])
        for ref in self.index['provenance'].values():
            if isinstance(ref,dict):self.assertEqual(hashlib.sha256((ROOT/ref['path']).read_bytes()).hexdigest(),ref['sha256'])
        self.assertEqual(self.paths['raw'].read_bytes(),self.paths['record_raw'].read_bytes())
        actual=extractor.extract(*(self.paths[k]for k in ['raw','capture_manifest','tape','record_values']))
        actual['provenance'].update(record_raw_sha256=hashlib.sha256(self.paths['record_raw'].read_bytes()).hexdigest(),record_capture_manifest_sha256=hashlib.sha256(self.paths['record_capture_manifest'].read_bytes()).hexdigest())
        self.assertEqual(actual,tomllib.loads(self.paths['expected'].read_text()))
        self.assertEqual((len(actual['events']),len(actual['calls']),len(actual['axes'])),(123,229,55))
        self.assertEqual((len(actual['residences']),len(actual['axillary_calls']),len(actual['categorical_calls']),len(actual['categorical_deterministic'])),(181,38,10,55))
        self.assertEqual((actual['growth_event_count'],actual['pruning_event_count']),(114,9))
        self.assertTrue(actual['profile_completed']);self.assertTrue(actual['terminal']['requested_stage_completed']);self.assertNotIn('pending_event',actual)
        for kind in ['stage2_configuration','configuration','oracle_complete']:
            row=next(r for r in self.rows if r['record_kind']==kind);self.assertEqual(row['horizon'],2)
        for key in ['process_status','record_process_status']:
            row=json.loads(self.paths[key].read_text());self.assertEqual(row['command'][-5:],['2','1','-S0','-s0','-o/output/unused']);self.assertEqual((row['process_exitcode'],row['termsignal'],row['harness_exitcode']),(1,0,0))
    def test_real_first_call143_has_distinct_bearer_cursor_and_branching_position(self):
        data=tomllib.loads(self.paths['expected'].read_text());call=data['categorical_calls'][0]
        self.assertEqual(tuple(call[k]for k in ['call_index','event_index','axis_id','gu_index_zero_based','cycle_index_zero_based','test_cursor_zero_based','branching_position_zero_based','zone_index_zero_based','growth_unit_test_count']),(143,102,1,1,0,1,12,0,14))
        self.assertEqual((call['categorical_old_state'],call['categorical_input_old_state'],call['categorical_previous_family']),(2,2,2))
        self.assertEqual(call['probabilities'],[.800000011920929,1,-.800000011920929]);self.assertEqual(call['cumulative_probabilities'],validation.native_cdf(call['probabilities']))
        self.assertEqual((call['result'],call['result_zero_based'],call['semantic_source_state'],call['semantic_result_one_based']),(0,0,2,2))
        self.assertEqual((call['uniform_value'],call['uniform_float']),(.125,.125))
        self.assertEqual(data['calls'][142],call)
        self.assertEqual([c['call_index']for c in data['calls']],list(range(1,230)))
        self.assertEqual([r['axis_id']for r in self.rows if r['record_kind']=='residence_context'and r['role_code']==4],list(range(1,65)))
    def test_zero_uniform_shortcuts_do_not_inflate_calls_or_tape(self):
        rows=[r for r in self.rows if r['record_kind']=='categorical_deterministic'];self.assertEqual(len(rows),55)
        self.assertTrue(all(r['uniform_count']==0 and r['call_index']==0 for r in rows))
        self.assertEqual(len(self.tape),229);self.assertEqual(sum(r['record_kind']=='categorical_draw'for r in self.rows),10)
        self.assertEqual(sum(r['record_kind']=='categorical_semantic'for r in self.rows),65)
    def test_full_twenty_column_tape_and_native_vector_are_bound(self):
        self.assertEqual(validation.validate_rows(self.rows,self.values,self.tape),self.tape)
        tape=copy.deepcopy(self.tape);tape[142]['probability_1']=validation.f32(.9);tape[142]['probability_2']=validation.f32(validation.f32(1-tape[142]['probability_0'])-tape[142]['probability_1'])
        self.assertEqual(tape[142]['p'],self.tape[142]['p'])
        with self.assertRaises(ValueError):validation.validate_rows(self.rows,self.values,tape)
        for tape in [self.tape[:-1],self.tape+[self.tape[-1]]]:
            with self.assertRaises(ValueError):validation.validate_rows(self.rows,self.values,tape)
        with tempfile.TemporaryDirectory()as directory:
            p=Path(directory)/'old16';p.write_text('\n'.join(' '.join(line.split()[:16])for line in self.paths['tape'].read_text().splitlines()if not line.startswith('#'))+'\n')
            with self.assertRaises(ValueError):validation.tape_rows(p)
    def test_vector_cdf_oldstate_site_and_result_tampering_are_rejected(self):
        for key,value in [('categorical_old_state',0),('categorical_input_old_state',8),('categorical_callsite_code',2),('lateral_production_index',2),('probability_1',.9),('cumulative_probabilities',[.8,1,1]),('result',2),('categorical_previous_family',1)]:
            rows=copy.deepcopy(self.rows);kind='categorical_semantic'if key=='categorical_previous_family'else'categorical_end';next(r for r in rows if r['record_kind']==kind)[key]=value
            with self.subTest(key=key),self.assertRaises(ValueError):validation.validate_rows(rows,self.values)
    def test_oldstate_zero_requires_family_zero_not_one_based_family(self):
        # Authored validator probe only; it never becomes a plant reference.
        rows=copy.deepcopy(self.rows)
        for r in rows:
            if r['record_kind']in ['categorical_begin','categorical_draw','categorical_end','categorical_semantic']and r.get('call_index')==143:
                r['categorical_old_state']=r['categorical_input_old_state']=0
                if r['record_kind']=='categorical_semantic':r.update(semantic_source_state=0,semantic_result_one_based=1,categorical_previous_family=0)
        self.assertEqual(len(validation.validate_rows(rows,self.values)),229)
        next(r for r in rows if r['record_kind']=='categorical_semantic'and r['call_index']==143)['categorical_previous_family']=1
        with self.assertRaises(ValueError):validation.validate_rows(rows,self.values)
    def test_missing_semantic_shortcut_result_and_changed_horizon_rejected(self):
        index=next(i for i,r in enumerate(self.rows)if r['record_kind']=='categorical_semantic')
        with self.assertRaises(ValueError):validation.validate_rows(self.rows[:index]+self.rows[index+1:],self.values)
        rows=copy.deepcopy(self.rows);next(r for r in rows if r['record_kind']=='categorical_deterministic')['uniform_count']=1
        with self.assertRaises(ValueError):validation.validate_rows(rows,self.values)
        rows=copy.deepcopy(self.rows);rows[0]['horizon']=1
        with self.assertRaises(ValueError):validation.validate_rows(rows,self.values)
    def test_pinned_header_derivation_and_changed_parents_rejected(self):
        header,meta=producer.derive_header();self.assertEqual(header,(producer.HERE/'categorical_replay.hpp').read_bytes());self.assertEqual(len(meta['edits']),4);self.assertTrue(all(e['match_count']==1 for e in meta['edits']))
        self.assertIn(b'actual[20]',header);self.assertIn(b'categorical_context_or_vector_mismatch',header)
        for name,func in [('PARENT_SHA256',producer.load_parent),('PARENT_HEADER_SHA256',producer.derive_header),('PARENT_EXTRACTOR_SHA256',producer.load_parent)]:
            with patch.object(producer,name,'0'*64),self.assertRaises(ValueError):func()
    def test_old_and_new_extractors_remain_isolated_in_both_orders(self):
        script=r"""
import sys,tomllib
from pathlib import Path
root=Path(sys.argv[1]);sys.path.insert(0,str(root/'reference/legacy/cpp'))
import capture_interpolated_axillary_profile_replay as old
before=old.provenance()
for name in sys.argv[2:]:
    if name=='new':import extract_categorical_profile_replay as extractor;group='categorical_profile_replay';expected=229
    else:import extract_interpolated_axillary_profile_replay as extractor;group='interpolated_axillary_profile_replay';expected=142
    f=root/'test/fixtures'/group;index=tomllib.loads((f/'index.toml').read_text());c=index['cases'][0];d=extractor.extract(*(f/c[k]['path']for k in ['raw','capture_manifest','tape','record_values']))
    assert len(d['calls'])==expected
    assert old.provenance()==before
print('isolated')
"""
        for order in [('old','new','old'),('new','old','new')]:
            run=subprocess.run([sys.executable,'-c',script,str(ROOT),*order],capture_output=True,text=True,timeout=15);self.assertEqual(run.returncode,0,run.stderr);self.assertEqual(run.stdout.strip(),'isolated')

if __name__=='__main__':unittest.main()
