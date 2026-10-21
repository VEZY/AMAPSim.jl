"""Offline extended-source continuation and preservation of the 256-U oracle."""
import copy,hashlib,json,subprocess,sys,tempfile,tomllib,unittest
from pathlib import Path
from unittest.mock import patch
import capture_rauh_stage2_extended_profile_replay as producer
import rauh_stage2_extended_replay_validation as validation
import extract_rauh_stage2_extended_profile_replay as extractor

ROOT=Path(__file__).resolve().parents[3]
FIXTURE=ROOT/'test/fixtures/rauh_stage2_extended_profile_replay'
PREVIOUS=ROOT/'test/fixtures/rauh_stage2_profile_replay/rauh_stage2_prefix'

class ExtendedRauhSourceTests(unittest.TestCase):
    def setUp(self):
        self.index=tomllib.loads((FIXTURE/'index.toml').read_text());self.case=self.index['cases'][0]
        self.paths={key:FIXTURE/self.case[key]['path']for key in ['input','tape','raw','capture_manifest','expected','record_raw','record_capture_manifest','record_values','process_status','record_process_status']}
        self.rows=[json.loads(line)for line in self.paths['raw'].read_bytes().splitlines()]
        self.values=producer.capacity.chunked(self.paths['record_values'],producer.capacity._original_record)
        self.tape=validation.tape_rows(self.paths['tape']);self.expected=tomllib.loads(self.paths['expected'].read_text())
    def test_artifact_pins_native_repeat_and_source_only_reextraction(self):
        for key,path in self.paths.items():self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(),self.case[key]['sha256'])
        for ref in self.index['provenance'].values():
            if isinstance(ref,dict):self.assertEqual(hashlib.sha256((ROOT/ref['path']).read_bytes()).hexdigest(),ref['sha256'])
        self.assertEqual(self.paths['raw'].read_bytes(),self.paths['record_raw'].read_bytes())
        data=extractor.extract(*(self.paths[key]for key in ['raw','capture_manifest','tape','record_values']))
        data['provenance'].update(record_raw_sha256=hashlib.sha256(self.paths['record_raw'].read_bytes()).hexdigest(),record_capture_manifest_sha256=hashlib.sha256(self.paths['record_capture_manifest'].read_bytes()).hexdigest())
        self.assertEqual(data,self.expected)
        self.assertEqual(data['provenance']['expected_data_origin'],producer.ORACLE)
        self.assertEqual((data['provenance']['uniform_capacity'],data['provenance']['event_capacity']),(512,512))
        self.assertGreater(len(data['calls']),256);self.assertLessEqual(len(data['calls']),512)
        self.assertEqual(len(data['calls']),len(data['residences'])+len(data['binomial_calls']))
        self.assertTrue(all(call['role_code']in(4,5,8)for call in data['calls']))
    def test_exact_previous_native_prefix_and_pending_call257_are_preserved(self):
        previous=(PREVIOUS/'raw.jsonl').read_bytes();old=tomllib.loads((PREVIOUS/'expected.toml').read_text())
        self.assertEqual(hashlib.sha256(previous).hexdigest(),extractor.PREVIOUS_RAW_SHA256)
        prefix=b''.join(previous.splitlines(keepends=True)[:-1]);self.assertTrue(self.paths['raw'].read_bytes().startswith(prefix))
        self.assertTrue(self.expected['provenance']['previous_256_uniform_reference']['exact_raw_prefix_preserved'])
        self.assertEqual(self.expected['calls'][:256],old['calls'])
        next_call=self.expected['calls'][256];pending=old['pending_residence']
        for key in validation.COLUMNS:
            if key not in ('value','trial_index'):self.assertEqual(next_call[key],pending[key])
        # The original begin has no trial ordinal; its budget terminal does.
        self.assertEqual(next_call['trial_index'],old['terminal']['trial_index'])
        for key in ['query_reference_age','current_reference_age','birth_time']:self.assertEqual(next_call[key],pending[key])
        changed=bytearray(self.paths['raw'].read_bytes());changed[0]=ord('[')
        with self.assertRaises(ValueError):extractor.validate_previous_prefix(bytes(changed))
    def test_only_one_compiled_capacity_anchor_changes(self):
        old=(producer.HERE/'rauh_stage2_replay.hpp').read_bytes();header,meta=producer.derive_header()
        self.assertEqual(old.count(b'if(s.values.size()>=256)'),1)
        self.assertEqual(header,old.replace(b'if(s.values.size()>=256)',b'if(s.values.size()>=512)',1))
        self.assertEqual(header,(producer.HERE/'rauh_stage2_extended_replay.hpp').read_bytes())
        self.assertEqual((meta['match_count'],meta['uniform_capacity'],meta['event_capacity']),(1,512,512))
        for name,func in [('PARENT_SHA256',producer.load_parent),('PARENT_HEADER_SHA256',producer.derive_header),('PARENT_EXTRACTOR_SHA256',producer.load_parent),('CAPACITY_HELPER_SHA256',producer.load_capacity)]:
            with patch.object(producer,name,'0'*64),self.assertRaises(ValueError):func()
    def test_new512_and_old256_readers_remain_distinct(self):
        import capture_rauh_stage2_profile_replay as old
        before=old.provenance()
        self.assertEqual(len(self.values),512)
        with self.assertRaises(ValueError):old.capacity.chunked(self.paths['record_values'],old.capacity._original_record)
        with self.assertRaises(ValueError):old.tape_rows(self.paths['tape'])
        with tempfile.TemporaryDirectory()as directory:
            path=Path(directory)/'too_many';path.write_text('0.25\n'*513)
            with self.assertRaises(ValueError):producer.capacity.chunked(path,producer.capacity._original_record)
        self.assertEqual(old.provenance(),before)
    def test_actual_stage_budget_and_closed_dispatches_are_separate(self):
        data=self.expected;terminal=data['terminal']
        self.assertEqual((data['requested_stage'],terminal['requested_stage']),(2,2))
        self.assertEqual(next(r for r in self.rows if r['record_kind']=='stage2_configuration')['horizon'],2)
        self.assertEqual([r['event_index']for r in data['events']],list(range(1,len(data['events'])+1)))
        self.assertEqual(len(data['events']),data['growth_event_count']+data['pruning_event_count'])
        self.assertLessEqual(len(data['events']),512)
        if terminal['stop_kind']=='uniform_budget':
            self.assertEqual((terminal['capacity'],terminal['uniform_count'],terminal['call_index']),(512,512,513))
            self.assertFalse(terminal['requested_stage_completed']);self.assertFalse(data['profile_completed'])
            self.assertFalse(any(r['record_kind']=='oracle_complete'for r in self.rows))
        for key in ['process_status','record_process_status']:
            status=json.loads(self.paths[key].read_text());self.assertEqual(status['command'][-5:],['2','1','-S0','-s0','-o/output/unused']);self.assertEqual((status['termsignal'],status['harness_exitcode']),(0,0))
    def test_unchanged_law_context_and_strict_missing_extra_tape_guards(self):
        self.assertEqual(validation.validate_rows(self.rows,self.values,self.tape),self.tape)
        for tape in [self.tape[:-1],self.tape+[dict(self.tape[-1])]]:
            with self.assertRaises(ValueError):validation.validate_rows(self.rows,self.values,tape)
        first=next(i for i,row in enumerate(self.tape)if row['role_code']==8)
        for key,value in [('n',2),('p',.5),('d',1),('axis_id',1),('time',self.tape[first]['time']+.001)]:
            tape=copy.deepcopy(self.tape);tape[first][key]=value
            with self.subTest(key=key),self.assertRaises(ValueError):validation.validate_rows(self.rows,self.values,tape)
        for role in [6,7]:
            row=dict(self.tape[first],role_code=role)
            with self.subTest(role=role),self.assertRaises(ValueError):validation._scope(row)
    def test_old_and_new_extraction_import_orders_keep_provenance_isolated(self):
        script=r'''
import sys,tomllib
from pathlib import Path
r=Path(sys.argv[1]);sys.path.insert(0,str(r/'reference/legacy/cpp'))
import capture_rauh_stage2_profile_replay as previous
before=previous.provenance()
for name in sys.argv[2:]:
    if name=='new':import extract_rauh_stage2_extended_profile_replay as e;group='rauh_stage2_extended_profile_replay'
    else:import extract_rauh_stage2_profile_replay as e;group='rauh_stage2_profile_replay'
    f=r/'test/fixtures'/group;c=tomllib.loads((f/'index.toml').read_text())['cases'][0]
    data=e.extract(*(f/c[k]['path']for k in ['raw','capture_manifest','tape','record_values']))
    assert len(data['calls'])==c['uniform_count']
    assert previous.provenance()==before
print('isolated')
'''
        for order in [('old','new','old'),('new','old','new')]:
            run=subprocess.run([sys.executable,'-c',script,str(ROOT),*order],capture_output=True,text=True,timeout=15);self.assertEqual(run.returncode,0,run.stderr);self.assertEqual(run.stdout.strip(),'isolated')

if __name__=='__main__':unittest.main()
