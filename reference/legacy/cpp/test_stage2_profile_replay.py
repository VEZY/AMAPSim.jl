"""Offline horizon admission, provenance and genuine bounded-prefix tests."""
import copy,hashlib,json,subprocess,sys,tempfile,tomllib,unittest
from pathlib import Path
from unittest.mock import patch
import capture_stage2_profile_replay as stage2
import extract_stage2_profile_replay as extractor

ROOT=Path(__file__).resolve().parents[3]
FIXTURE=ROOT/'test/fixtures/stage2_profile_replay'

class Stage2DerivationTests(unittest.TestCase):
    def test_pinned_horizon_derivations_and_header(self):
        core,ax,header,metadata=stage2.derived_sources()
        self.assertEqual(header,(stage2.HERE/'stage2_replay.hpp').read_bytes())
        self.assertEqual(metadata['uniform_capacity'],256);self.assertEqual(metadata['event_capacity'],512)
        self.assertIn(b'args.stage != 2',core)
        self.assertIn(b'f"/input/{parameter.name}", "2", "1", "-S0"',core)
        self.assertIn(b'requested_stage=2,seed=1',core)
        self.assertIn(b'validate_capture_rows(rows,2,False)',ax)
        self.assertNotIn(b'\\"requested_stage\\":1',header)
        self.assertEqual(header.count(b'\\"requested_stage\\":2'),4)
        for row in metadata['changes']:
            self.assertEqual(hashlib.sha256((ROOT/row['path']).read_bytes()).hexdigest(),row['original_sha256'])
            self.assertTrue(all(edit['match_count']>=1 for edit in row['edits']))
    def test_changed_base_pin_refused(self):
        pins=dict(stage2.PINS);pins['capture_axillary_profile_replay.py']='0'*64
        with patch.object(stage2,'PINS',pins),self.assertRaises(ValueError):stage2.derived_sources()
    def test_extractor_is_import_only_derivation(self):
        module,meta=extractor.derived_extractor()
        self.assertEqual(meta['match_count'],1)
        self.assertEqual(meta['old'],'import capture_axillary_profile_replay as producer')
        self.assertEqual(meta['new'],'import capture_stage2_profile_replay as producer')

class Stage2PrefixTests(unittest.TestCase):
    def setUp(self):
        self.index=tomllib.loads((FIXTURE/'index.toml').read_text());self.case=self.index['cases'][0]
        self.producer=stage2.active();self.raw=(FIXTURE/self.case['raw']['path']).read_bytes()
        self.rows=[json.loads(line)for line in self.raw.splitlines()]
        self.values=self.producer.capacity.chunked(FIXTURE/self.case['record_values']['path'],self.producer.capacity._original_record)
        self.tape=self.producer.tape_rows(FIXTURE/self.case['tape']['path'])
    def test_authentic_prefix_raw_derivation_and_native_argv(self):
        for ref in self.index['provenance'].values():
            if isinstance(ref,dict)and'path'in ref:self.assertEqual(hashlib.sha256((ROOT/ref['path']).read_bytes()).hexdigest(),ref['sha256'])
        for key in ['input','tape','raw','capture_manifest','expected','record_raw','record_capture_manifest','record_values','process_status','record_process_status']:
            ref=self.case[key];self.assertEqual(hashlib.sha256((FIXTURE/ref['path']).read_bytes()).hexdigest(),ref['sha256'])
        self.assertEqual(self.raw,(FIXTURE/self.case['record_raw']['path']).read_bytes())
        data=extractor.extract(FIXTURE/self.case['raw']['path'],FIXTURE/self.case['capture_manifest']['path'],FIXTURE/self.case['tape']['path'],FIXTURE/self.case['record_values']['path'])
        expected=tomllib.loads((FIXTURE/self.case['expected']['path']).read_text())
        for key in ['calls','residences','axillary_calls','events','branches','pending_event','terminal']:self.assertEqual(data[key],expected[key])
        self.assertEqual((len(data['events']),len(data['calls'])),(29,73))
        self.assertEqual(data['requested_stage'],2);self.assertEqual(data['terminal']['requested_stage'],2)
        self.assertFalse(data['profile_completed']);self.assertFalse(data['terminal']['requested_stage_completed'])
        self.assertEqual((data['pending_event']['event_index'],data['pending_event']['axis_id'],data['pending_event']['time']),(30,29,1.04))
        self.assertEqual(data['terminal']['law'],'bernoulli');self.assertEqual(data['terminal']['p'],.8999999761581421)
        self.assertEqual(data['terminal']['role_code'],0) # No new callsite or transform was scoped.
        self.assertNotIn('manifest',data)
        for key in ['process_status','record_process_status']:
            status=json.loads((FIXTURE/self.case[key]['path']).read_text());self.assertEqual(status['command'][-5:],['2','1','-S0','-s0','-o/output/unused'])
        self.assertEqual(self.rows[0],dict(schema_version=1,record_kind='stage2_configuration',requested_stage=2,horizon=2,topology_simplification=0,geometry_simplification=0))
    def test_record_mode_also_validates_horizon(self):self.assertEqual(self.producer.validate_rows(self.rows,self.values),self.tape)
    def test_missing_or_changed_preinit_horizon_refused(self):
        for key,value in [('horizon',1),('requested_stage',1),('topology_simplification',3)]:
            rows=copy.deepcopy(self.rows);rows[0][key]=value
            with self.subTest(key=key),self.assertRaises(ValueError):self.producer.validate_rows(rows,self.values,self.tape)
        with self.assertRaises(ValueError):self.producer.validate_rows(self.rows[1:],self.values,self.tape)
    def test_changed_terminal_stage_refused(self):
        rows=copy.deepcopy(self.rows);rows[-1]['requested_stage']=1
        with self.assertRaises(ValueError):self.producer.validate_rows(rows,self.values,self.tape)
    def test_old_stage1_cannot_be_relabelled_as_stage2(self):
        old=ROOT/'test/fixtures/axillary_profile_replay/merisier_stage1';rows=[json.loads(line)for line in(old/'raw.jsonl').read_text().splitlines()]
        values=self.producer.capacity.chunked(old/'values.txt',self.producer.capacity._original_record);tape=self.producer.tape_rows(old/'uniforms.txt')
        next(r for r in rows if r['record_kind']=='endpoint_terminal')['requested_stage']=2
        with self.assertRaises(ValueError):self.producer.validate_rows(rows,values,tape)
    def test_extractor_refuses_stage1_manifest_before_projection(self):
        cap=json.loads((FIXTURE/self.case['capture_manifest']['path']).read_text());cap['requested_stage']=1
        with tempfile.TemporaryDirectory()as d:
            p=Path(d)/'cap.json';p.write_text(json.dumps(cap))
            with self.assertRaises(ValueError):extractor.extract(FIXTURE/self.case['raw']['path'],p,FIXTURE/self.case['tape']['path'],FIXTURE/self.case['record_values']['path'])
    def test_strict_tape_missing_leftover_and_context(self):
        for tape in [self.tape[:-1],self.tape+[self.tape[-1]]]:
            with self.assertRaises(ValueError):self.producer.validate_rows(self.rows,self.values,tape)
        tape=copy.deepcopy(self.tape);tape[0]['event_index']=99
        with self.assertRaises(ValueError):self.producer.validate_rows(self.rows,self.values,tape)

class Stage2LifetimePrefixTests(unittest.TestCase):
    def setUp(self):
        import capture_stage2_lifetime_profile_replay as lifetime
        import extract_stage2_pruning_profile_replay as pruning
        self.lifetime=lifetime;self.extractor=pruning
        self.index=tomllib.loads((FIXTURE/'index.toml').read_text());self.case=self.index['cases'][1]
        self.rows=[json.loads(line)for line in(FIXTURE/self.case['raw']['path']).read_bytes().splitlines()]
    def test_merisier_actual_raw_projection_and_per_case_provenance(self):
        self.assertEqual(self.case['profile'],'merisier')
        for key in ['input','tape','raw','capture_manifest','expected','record_raw','record_capture_manifest','record_values','process_status','record_process_status']:
            ref=self.case[key];self.assertEqual(hashlib.sha256((FIXTURE/ref['path']).read_bytes()).hexdigest(),ref['sha256'])
        provenance=self.case['provenance']
        for ref in provenance.values():
            if isinstance(ref,dict)and'path'in ref:self.assertEqual(hashlib.sha256((ROOT/ref['path']).read_bytes()).hexdigest(),ref['sha256'])
        self.assertEqual(provenance['source_tree_sha256'],self.index['provenance']['source_tree_sha256'])
        self.assertNotEqual(provenance['binary_sha256'],self.index['provenance']['binary_sha256'])
        self.assertEqual((FIXTURE/self.case['raw']['path']).read_bytes(),(FIXTURE/self.case['record_raw']['path']).read_bytes())
        data=self.extractor.extract(*(FIXTURE/self.case[k]['path']for k in ['raw','capture_manifest','tape','record_values']))
        expected=tomllib.loads((FIXTURE/self.case['expected']['path']).read_text())
        for key in ['calls','residences','axillary_calls','events','branches','pending_event','terminal']:self.assertEqual(data[key],expected[key])
        self.assertEqual((len(data['events']),len(data['calls']),data['growth_event_count'],data['pruning_event_count']),(101,126,92,9))
        self.assertEqual([e['event_index']for e in data['events']],list(range(1,102)))
        self.assertEqual(data['pending_event']['event_index'],102)
        self.assertEqual(data['terminal']['law'],'axillary_bernoulli_out_of_scope')
        self.assertEqual((data['terminal']['p'],data['terminal']['mechanism_source_code'],data['terminal']['lateral_production_index']),(.39933332800865173,2,1))
        self.assertFalse(data['profile_completed']);self.assertNotIn('manifest',data)
        self.assertEqual(data['terminal']['closed_dispatch_count'],101)
        self.assertEqual(data['terminal']['capture_growth_event_count'],92)
        for key in ['capture_manifest','record_capture_manifest']:
            cap=json.loads((FIXTURE/self.case[key]['path']).read_text())
            self.assertEqual(cap['event_count'],92);self.assertEqual(cap['binary_sha256'],provenance['binary_sha256'])
            self.assertEqual(cap['producer_sha256'],provenance['producer']['sha256']);self.assertEqual(cap['replay_header_sha256'],provenance['header']['sha256'])
            self.assertEqual(cap['axillary_extension'],self.lifetime.provenance())
        for key in ['process_status','record_process_status']:
            status=json.loads((FIXTURE/self.case[key]['path']).read_text());self.assertEqual(status['command'][-5:],['2','1','-S0','-s0','-o/output/unused'])
    def test_constructor_lifetimes_and_branches_do_not_reuse_deleted_ids(self):
        constructors=[r for r in self.rows if r['record_kind']=='residence_context'and r['role_code']==4]
        self.assertEqual([r['axis_id']for r in constructors],list(range(1,42)))
        branches=[r for r in self.rows if r['record_kind']=='branch_created']
        self.assertEqual(sorted(r['axis_id']for r in branches),list(range(2,42)))
        for branch in branches:
            ctor=next(r for r in constructors if r['axis_id']==branch['axis_id'])
            self.assertLess(self.rows.index(ctor),self.rows.index(branch))
            self.assertEqual((ctor['time'],ctor['birth_time']),(branch['time'],branch['birth_time']))
        prune35=next(r for r in self.rows if r['record_kind']=='pruning_total'and r['axis_id']==2)
        new36=next(r for r in constructors if r['event_index']==36)
        self.assertEqual(new36['axis_id'],13);self.assertLess(self.rows.index(prune35),self.rows.index(new36))
    def test_observer_derivation_is_only_two_pinned_lifetime_edits(self):
        header,metadata=self.lifetime.derive_header()
        self.assertEqual(header,(stage2.HERE/'stage2_lifetime_replay.hpp').read_bytes())
        self.assertEqual(metadata['base_wrapper_sha256'],hashlib.sha256((stage2.HERE/'capture_stage2_profile_replay.py').read_bytes()).hexdigest())
        self.assertEqual(len(metadata['edits']),2)
        self.assertTrue(all(e['match_count']==1 for e in metadata['edits']))
        self.assertIn(b'role==4?oracle_new_axis_id(axis):oracle_axis_id(axis)',header)
    def test_pruning_begin_alone_is_pending_not_a_closed_dispatch(self):
        module,_=self.extractor.derived_extractor()
        i=next(i for i,r in enumerate(self.rows)if r['record_kind']=='pruning_begin')
        events,branches,pending=module.partial_events(self.rows[:i+1])
        self.assertEqual(len(events),34);self.assertEqual(pending['begin']['event_index'],35)
        self.assertEqual(len(pending['pruning']),1)
    def test_total_pruning_cannot_have_progressive_effect(self):
        module,_=self.extractor.derived_extractor();rows=copy.deepcopy(self.rows)
        next(r for r in rows if r['record_kind']=='pruning_total')['record_kind']='pruning_progressive'
        with self.assertRaisesRegex(ValueError,'total pruning'):module.partial_events(rows)
    def test_duplicate_pruning_begin_and_unbound_effect_refused(self):
        module,_=self.extractor.derived_extractor()
        i=next(i for i,r in enumerate(self.rows)if r['record_kind']=='pruning_begin')
        with self.assertRaises(ValueError):module.partial_events(self.rows[:i+1]+[self.rows[i]]+self.rows[i+1:])
        with self.assertRaises(ValueError):module.partial_events([r for j,r in enumerate(self.rows)if j!=i])
    def test_extractors_are_isolated_in_both_import_and_use_orders(self):
        script=r"""
import sys,tomllib
from pathlib import Path
root=Path(sys.argv[1]);sys.path.insert(0,str(root/'reference/legacy/cpp'));fixture=root/'test/fixtures/stage2_profile_replay';index=tomllib.loads((fixture/'index.toml').read_text())
import capture_stage2_profile_replay as original
before=original.active().provenance()
for name in sys.argv[2:]:
    if name=='rauh':import extract_stage2_profile_replay as extractor;case=index['cases'][0]
    else:import extract_stage2_pruning_profile_replay as extractor;case=index['cases'][1]
    data=extractor.extract(*(fixture/case[k]['path']for k in ['raw','capture_manifest','tape','record_values']))
    assert len(data['events'])==case['event_count']
    assert original.active().provenance()==before
print('isolated')
"""
        for order in [('rauh','merisier','rauh'),('merisier','rauh','merisier')]:
            run=subprocess.run([sys.executable,'-c',script,str(ROOT),*order],capture_output=True,text=True,timeout=15)
            self.assertEqual(run.returncode,0,run.stderr);self.assertEqual(run.stdout.strip(),'isolated')

if __name__=='__main__':unittest.main()
