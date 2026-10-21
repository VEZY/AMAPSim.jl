"""Offline authentic Rauh preformation, bounded source prefix and replay guards."""
import copy,hashlib,json,subprocess,sys,tempfile,tomllib,unittest
from pathlib import Path
from unittest.mock import patch
import capture_rauh_stage2_profile_replay as producer
import rauh_stage2_replay_validation as validation
import extract_rauh_stage2_profile_replay as extractor
ROOT=Path(__file__).resolve().parents[3]
FIXTURE=ROOT/'test/fixtures/rauh_stage2_profile_replay'

class AuthenticRauhPreformationTests(unittest.TestCase):
    def setUp(self):
        self.index=tomllib.loads((FIXTURE/'index.toml').read_text());self.case=self.index['cases'][0]
        self.paths={key:FIXTURE/self.case[key]['path']for key in ['input','tape','raw','capture_manifest','expected','record_raw','record_capture_manifest','record_values','process_status','record_process_status']}
        self.rows=[json.loads(line)for line in self.paths['raw'].read_bytes().splitlines()]
        self.values=producer.capacity.chunked(self.paths['record_values'],producer.capacity._original_record)
        self.tape=validation.tape_rows(self.paths['tape']);self.expected=tomllib.loads(self.paths['expected'].read_text())
    def test_all_retained_artifact_and_tool_hashes_and_source_only_reextraction(self):
        for key,path in self.paths.items():self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(),self.case[key]['sha256'])
        for ref in self.index['provenance'].values():
            if isinstance(ref,dict):self.assertEqual(hashlib.sha256((ROOT/ref['path']).read_bytes()).hexdigest(),ref['sha256'])
        self.assertEqual(self.paths['record_raw'].read_bytes(),self.paths['raw'].read_bytes())
        actual=extractor.extract(*(self.paths[key]for key in ['raw','capture_manifest','tape','record_values']))
        actual['provenance'].update(record_raw_sha256=hashlib.sha256(self.paths['record_raw'].read_bytes()).hexdigest(),record_capture_manifest_sha256=hashlib.sha256(self.paths['record_capture_manifest'].read_bytes()).hexdigest())
        self.assertEqual(actual,self.expected)
        self.assertEqual((len(actual['events']),len(actual['calls']),len(actual['residences']),len(actual['binomial_calls'])),(161,256,251,5))
        self.assertEqual((actual['growth_event_count'],actual['pruning_event_count']),(157,4))
        self.assertNotIn('categorical_calls',actual);self.assertFalse(actual['profile_completed'])
    def test_actual_first_preformation_aggregate_and_internal_native_trial(self):
        call=self.expected['binomial_calls'][0]
        self.assertEqual(tuple(call[key]for key in ['call_index','event_index','axis_id','time','gu_index_zero_based','cycle_index_zero_based','test_cursor_zero_based']),(74,30,29,1.04,0,0,-1))
        self.assertEqual(tuple(call[key]for key in ['role_code','law_code','n','p','d','rounded_n','preformation_callsite_code','initialization_cycle_index_zero_based','preformation_max_test_count','preformation_two_zone','growth_unit_test_count_before']),(8,1,1,.8999999761581421,0,1,1,0,25,0,0))
        self.assertEqual((call['query_reference_age'],call['current_reference_age']),(77,77))
        self.assertEqual((call['uniform_value'],call['uniform_float'],call['trial_result'],call['result_before_shift'],call['result']),(.75,.75,1,1,1))
        self.assertEqual(self.expected['calls'][73],call)
        self.assertEqual(len(self.expected['binomial_trials']),5)
        self.assertEqual([c['call_index']for c in self.expected['calls']],list(range(1,257)))
    def test_native_budget_pending_residence_and_actual_horizon_are_explicit(self):
        end=self.expected['terminal'];pending=self.expected['pending_residence']
        self.assertEqual((end['stop_kind'],end['uniform_count'],end['call_index'],end['process_exitcode']),('uniform_budget',256,257,89))
        self.assertFalse(end['requested_stage_completed']);self.assertEqual(self.expected['pending_call'],pending)
        self.assertEqual((pending['event_index'],pending['axis_id'],pending['time'],pending['role_code']),(162,98,1.3600000000000003,5))
        self.assertEqual(self.expected['pending_event']['event_index'],162)
        self.assertFalse(any(row['record_kind']=='oracle_complete'for row in self.rows))
        self.assertEqual(next(row for row in self.rows if row['record_kind']=='stage2_configuration')['horizon'],2)
        for key in ['process_status','record_process_status']:
            status=json.loads(self.paths[key].read_text());self.assertEqual(status['command'][-5:],['2','1','-S0','-s0','-o/output/unused']);self.assertEqual((status['process_exitcode'],status['termsignal'],status['harness_exitcode']),(89,0,0))
    def test_zero_uniform_native_shortcuts_are_separate_not_active_laws(self):
        auxiliary=self.expected['categorical_deterministic']+self.expected['binomial_deterministic']
        self.assertEqual((len(self.expected['categorical_deterministic']),len(self.expected['binomial_deterministic'])),(36,55))
        self.assertTrue(all(row['uniform_count']==0 and row['call_index']==0 for row in auxiliary))
        self.assertTrue(all(row['role_code']in [4,5,8]for row in self.tape))
        self.assertEqual(len(validation.validate_rows(self.rows,self.values,self.tape)),256)
        for role in [6,7]:
            tape=copy.deepcopy(self.tape);tape[73]['role_code']=role
            with self.subTest(role=role),self.assertRaises(ValueError):
                with tempfile.TemporaryDirectory()as directory:
                    p=Path(directory)/'invalid';p.write_text(' '.join(format(tape[73][k],'.17g')for k in validation.COLUMNS)+'\n');validation.tape_rows(p)
    def test_every_trial_and_aggregate_context_binding_rejects_tampering(self):
        for kind in validation.KINDS:
            for key,value in [('n',2),('p',.5),('d',1),('rounded_n',2),('preformation_callsite_code',2),('initialization_cycle_index_zero_based',1),('preformation_max_test_count',24),('preformation_two_zone',1),('growth_unit_test_count_before',1),('current_reference_age',78),('query_reference_age',78),('birth_time',2),('trial_index',2)]:
                rows=copy.deepcopy(self.rows);next(row for row in rows if row['record_kind']==kind)[key]=value
                with self.subTest(kind=kind,key=key),self.assertRaises(ValueError):validation.validate_rows(rows,self.values)
    def test_trial_shifted_aggregate_and_extra_uniform_rejected(self):
        for kind,key,value in [('preformation_binomial_trial_end','trial_result',0),('preformation_binomial_trial_end','uniform_float',.25),('preformation_binomial_end','result_before_shift',0),('preformation_binomial_end','result',0),('preformation_binomial_end','uniform_count',2)]:
            rows=copy.deepcopy(self.rows);next(row for row in rows if row['record_kind']==kind)[key]=value
            with self.subTest(kind=kind,key=key),self.assertRaises(ValueError):validation.validate_rows(rows,self.values)
        rows=copy.deepcopy(self.rows);i=next(i for i,r in enumerate(rows)if r['record_kind']=='preformation_binomial_draw');rows.insert(i+1,dict(rows[i]))
        with self.assertRaises(ValueError):validation.validate_rows(rows,self.values)
    def test_nonzero_native_shift_is_aggregate_not_a_second_trial(self):
        rows=copy.deepcopy(self.rows);tape=copy.deepcopy(self.tape)
        for row in rows:
            if row['record_kind']in validation.KINDS and row.get('call_index')==74:
                row['d']=1
                if row['record_kind']=='preformation_binomial_end':row['result']=2
        tape[73]['d']=1
        self.assertEqual(validation.validate_rows(rows,self.values,tape),tape)
    def test_native_half_up_rounding_lane_and_nonfinite_or_stale_laws_rejected(self):
        template=copy.deepcopy(self.tape[73])
        for n in [.5,1,validation.f32(1.4999999)]:
            row=dict(template,n=n);validation._scope(row)
        for key,value in [('n',.4999999701976776),('n',1.5),('n',2),('n',-1),('p',0),('p',1),('p',float('nan')),('law_code',2),('whorl_slot',1),('probability_0',.5)]:
            row=dict(template);row[key]=value
            with self.subTest(key=key,value=value),self.assertRaises(ValueError):validation._scope(row)
    def test_tape_missing_extra_and_changed_shift_fail_before_source_outcome(self):
        for tape in [self.tape[:-1],self.tape+[dict(self.tape[-1])]]:
            with self.assertRaises(ValueError):validation.validate_rows(self.rows,self.values,tape)
        tape=copy.deepcopy(self.tape);tape[73]['d']=1
        with self.assertRaises(ValueError):validation.validate_rows(self.rows,self.values,tape)
        with tempfile.TemporaryDirectory()as directory:
            p=Path(directory)/'old16';p.write_text(' '.join(self.paths['tape'].read_text().splitlines()[1].split()[:16])+'\n')
            with self.assertRaises(ValueError):validation.tape_rows(p)
    def test_constructor_ids_and_source_branches_keep_lifetime_creation_ordinals(self):
        constructors=[r['axis_id']for r in self.rows if r['record_kind']=='residence_context'and r['role_code']==4]
        self.assertEqual(constructors,list(range(1,99)))
        for branch in (r for r in self.rows if r['record_kind']=='branch_created'):
            self.assertIn(branch['axis_id'],constructors)
        self.assertEqual([r['event_index']for r in self.expected['events']],list(range(1,162)))
    def test_frozen_parent_pins_and_new_header_derivation(self):
        header,meta=producer.derive_header();self.assertEqual(header,(producer.HERE/'rauh_stage2_replay.hpp').read_bytes());self.assertEqual(meta['column_count'],20)
        for name,func in [('PARENT_SHA256',producer.load_parent),('PARENT_HEADER_SHA256',producer.derive_header),('PARENT_EXTRACTOR_SHA256',producer.load_parent)]:
            with patch.object(producer,name,'0'*64),self.assertRaises(ValueError):func()
    def test_prior_and_new_extractors_are_isolated_in_both_import_orders(self):
        script=r'''
import sys,tomllib
from pathlib import Path
root=Path(sys.argv[1]);sys.path.insert(0,str(root/'reference/legacy/cpp'))
import capture_categorical_profile_replay as previous
before=previous.provenance()
for name in sys.argv[2:]:
    if name=='new':import extract_rauh_stage2_profile_replay as e;group='rauh_stage2_profile_replay';count=256
    else:import extract_categorical_profile_replay as e;group='categorical_profile_replay';count=229
    f=root/'test/fixtures'/group;c=tomllib.loads((f/'index.toml').read_text())['cases'][0]
    d=e.extract(*(f/c[k]['path']for k in ['raw','capture_manifest','tape','record_values']))
    assert len(d['calls'])==count
    assert previous.provenance()==before
print('isolated')
'''
        for order in [('old','new','old'),('new','old','new')]:
            run=subprocess.run([sys.executable,'-c',script,str(ROOT),*order],capture_output=True,text=True,timeout=15);self.assertEqual(run.returncode,0,run.stderr);self.assertEqual(run.stdout.strip(),'isolated')

if __name__=='__main__':unittest.main()
