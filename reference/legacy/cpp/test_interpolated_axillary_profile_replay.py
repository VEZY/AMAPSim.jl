"""Offline native probability/site, provenance and strict-prefix guards."""
import copy,hashlib,json,struct,subprocess,sys,tempfile,tomllib,unittest
from pathlib import Path
from unittest.mock import patch
import capture_interpolated_axillary_profile_replay as producer
import extract_interpolated_axillary_profile_replay as extractor
ROOT=Path(__file__).resolve().parents[3]
FIXTURE=ROOT/'test/fixtures/interpolated_axillary_profile_replay'
f32=lambda x:struct.unpack('f',struct.pack('f',x))[0]

class InterpolatedReplayTests(unittest.TestCase):
    def setUp(self):
        self.index=tomllib.loads((FIXTURE/'index.toml').read_text());self.case=self.index['cases'][0]
        self.paths={k:FIXTURE/self.case[k]['path']for k in ['input','tape','raw','capture_manifest','expected','record_raw','record_capture_manifest','record_values','process_status','record_process_status']}
        self.rows=[json.loads(line)for line in self.paths['raw'].read_bytes().splitlines()]
        self.values=producer.capacity.chunked(self.paths['record_values'],producer.capacity._original_record);self.tape=producer.tape_rows(self.paths['tape'])
    def test_authentic_raw_projection_hashes_and_actual_stage2(self):
        for key,path in self.paths.items():self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(),self.case[key]['sha256'])
        for ref in self.index['provenance'].values():
            if isinstance(ref,dict):self.assertEqual(hashlib.sha256((ROOT/ref['path']).read_bytes()).hexdigest(),ref['sha256'])
        self.assertEqual(self.paths['raw'].read_bytes(),self.paths['record_raw'].read_bytes())
        actual=extractor.extract(*(self.paths[k]for k in ['raw','capture_manifest','tape','record_values']));expected=tomllib.loads(self.paths['expected'].read_text())
        for key in ['calls','residences','axillary_calls','events','branches','pending_event','terminal']:self.assertEqual(actual[key],expected[key])
        self.assertEqual((len(actual['events']),len(actual['calls']),len(actual['residences']),len(actual['axillary_calls'])),(101,142,130,12))
        self.assertEqual((actual['growth_event_count'],actual['pruning_event_count']),(92,9));self.assertFalse(actual['profile_completed']);self.assertNotIn('manifest',actual)
        self.assertEqual(actual['provenance']['expected_data_origin'],'native_cpp_interpolated_axillary_profile_source')
        self.assertEqual(actual['provenance']['extractor_sha256'],hashlib.sha256(Path(extractor.__file__).read_bytes()).hexdigest())
        self.assertEqual(self.rows[0],dict(schema_version=1,record_kind='stage2_configuration',requested_stage=2,horizon=2,topology_simplification=0,geometry_simplification=0))
        for key in ['process_status','record_process_status']:
            status=json.loads(self.paths[key].read_text());self.assertEqual(status['command'][-5:],['2','1','-S0','-s0','-o/output/unused']);self.assertEqual((status['process_exitcode'],status['termsignal'],status['harness_exitcode']),(88,0,0))
    def test_call127_actual_probability_context_result_and_new_unsupported_law(self):
        data=extractor.extract(*(self.paths[k]for k in ['raw','capture_manifest','tape','record_values']));c=data['calls'][126]
        self.assertEqual(tuple(c[k]for k in ['call_index','event_index','axis_id','gu_index_zero_based','cycle_index_zero_based','test_cursor_zero_based']),(127,102,1,1,0,12))
        self.assertEqual(tuple(c[k]for k in ['query_reference_age','current_reference_age','bearer_reference_age','mechanism_source_code','lateral_production_index','whorl_slot','whorl_size']),(1,2,1,2,1,1,1))
        self.assertEqual((c['p'],c['uniform_value'],c['uniform_float'],c['result']),(.39933332800865173,.125,.125,1))
        for row in data['axillary_calls']:self.assertEqual(row['p'],f32(row['p']));self.assertEqual(row['result'],int(f32(row['uniform_value'])<row['p']))
        t=data['terminal'];self.assertEqual((t['law'],t['n'],t['p'],t['uniform_count'],t['role_code']),('categorical',3,f32(.8),142,0))
        self.assertEqual(data['pending_event']['event_index'],102);self.assertFalse(any(r.get('draw_index')==143 for r in self.rows))
    def test_previous_raw_prefix_and_monotone_constructor_lifetimes(self):
        old=ROOT/'test/fixtures/stage2_profile_replay/merisier_stage2_prefix/raw.jsonl';raw=old.read_bytes().splitlines();self.assertEqual(raw[:-1],self.paths['raw'].read_bytes().splitlines()[:len(raw)-1])
        ctors=[r for r in self.rows if r['record_kind']=='residence_context'and r['role_code']==4];self.assertEqual([r['axis_id']for r in ctors],list(range(1,46)))
        self.assertEqual(sorted(r['axis_id']for r in self.rows if r['record_kind']=='branch_created'),list(range(2,46)))
        self.assertEqual(next(r['axis_id']for r in ctors if r['event_index']==36),13)
    def test_single_header_scope_edit_and_changed_parent_pins_refused(self):
        header,meta=producer.derive_header();self.assertEqual(header,(producer.HERE/'interpolated_axillary_replay.hpp').read_bytes());self.assertEqual(len(meta['edits']),1);self.assertEqual(meta['edits'][0]['old'],'p!=float(.4)')
        self.assertIn(b's.mechanism!=2||(!std::isfinite(p)||p<=0||p>=1)||s.role!=6||s.lp!=1',header)
        for name,func in [('PARENT_HEADER_SHA256',producer.derive_header),('PARENT_SHA256',producer.load_parent),('PARENT_EXTRACTOR_SHA256',producer.load_parent)]:
            with patch.object(producer,name,'0'*64),self.assertRaises(ValueError):func()
    def test_finite_native_float_probabilities_not_magic_constants(self):
        # Validator probes only: these authored values are never oracle outputs.
        for p in [f32(.125),f32(.39866667),f32(.9),f32(.999999)]:
            rows=copy.deepcopy(self.rows)
            for r in rows:
                if r['record_kind']in ['axillary_begin','axillary_draw','axillary_end']:
                    r['p']=p
                    if r['record_kind']=='axillary_end':r['result']=int(r['uniform_float']<p)
            self.assertEqual(len(producer.validate_rows(rows,self.values)),142)
        import capture_stage2_lifetime_profile_replay as old
        with self.assertRaises(ValueError):old.validate_rows(self.rows,self.values)
    def test_endpoints_nonfloat32_and_invalid_probabilities_refused(self):
        for p in [0,1,-.1,1.1,.1,float('nan'),float('inf')]:
            rows=copy.deepcopy(self.rows)
            for r in rows:
                if r['record_kind']in ['axillary_begin','axillary_draw','axillary_end']:r['p']=p
            with self.subTest(p=p),self.assertRaises(ValueError):producer.validate_rows(rows,self.values)
        with tempfile.TemporaryDirectory()as directory:
            path=Path(directory)/'tape';lines=self.paths['tape'].read_text().splitlines();i=next(i for i,line in enumerate(lines)if line.split()[6]=='6');fields=lines[i].split();fields[9]='0.1';lines[i]=' '.join(fields);path.write_text('\n'.join(lines)+'\n')
            with self.assertRaises(ValueError):producer.tape_rows(path)
    def test_other_sites_context_and_results_refused(self):
        for key,value in [('mechanism_source_code',1),('lateral_production_index',2),('query_reference_age',99),('current_reference_age',99),('birth_time',99),('result',9)]:
            rows=copy.deepcopy(self.rows);next(r for r in rows if r['record_kind']=='axillary_end')[key]=value
            with self.subTest(key=key),self.assertRaises(ValueError):producer.validate_rows(rows,self.values)
        rows=copy.deepcopy(self.rows)
        for r in rows:
            if r['record_kind']in ['axillary_begin','axillary_draw','axillary_end']:r['mechanism_source_code']=1
        with self.assertRaises(ValueError):producer.validate_rows(rows,self.values)
    def test_strict_tape_and_horizon_guards(self):
        self.assertEqual(producer.validate_rows(self.rows,self.values,self.tape),self.tape)
        for tape in [self.tape[:-1],self.tape+[self.tape[-1]]]:
            with self.assertRaises(ValueError):producer.validate_rows(self.rows,self.values,tape)
        tape=copy.deepcopy(self.tape);tape[126]['test_cursor_zero_based']=99
        with self.assertRaises(ValueError):producer.validate_rows(self.rows,self.values,tape)
        for where,key,value in [(0,'horizon',1),(-1,'requested_stage',1)]:
            rows=copy.deepcopy(self.rows);rows[where][key]=value
            with self.assertRaises(ValueError):producer.validate_rows(rows,self.values)
    def test_raw_and_capture_provenance_tampering_refused(self):
        with tempfile.TemporaryDirectory()as directory:
            raw=Path(directory)/'raw';raw.write_bytes(self.paths['raw'].read_bytes()+b'\n')
            with self.assertRaises(ValueError):extractor.extract(raw,self.paths['capture_manifest'],self.paths['tape'],self.paths['record_values'])
            cap=json.loads(self.paths['capture_manifest'].read_text());cap['producer_sha256']='0'*64;path=Path(directory)/'cap';path.write_text(json.dumps(cap))
            with self.assertRaises(ValueError):extractor.extract(self.paths['raw'],path,self.paths['tape'],self.paths['record_values'])
    def test_import_and_extraction_isolation_in_both_orders(self):
        script=r"""
import sys,tomllib
from pathlib import Path
root=Path(sys.argv[1]);sys.path.insert(0,str(root/'reference/legacy/cpp'))
import capture_stage2_lifetime_profile_replay as old
before=old.provenance()
for name in sys.argv[2:]:
    if name=='new':import extract_interpolated_axillary_profile_replay as extract;group='interpolated_axillary_profile_replay';expected=142
    else:import extract_stage2_pruning_profile_replay as extract;group='stage2_profile_replay';expected=126
    f=root/'test/fixtures'/group;index=tomllib.loads((f/'index.toml').read_text());case=next(c for c in index['cases']if c['profile']=='merisier')
    data=extract.extract(*(f/case[k]['path']for k in ['raw','capture_manifest','tape','record_values']))
    assert len(data['calls'])==expected
    assert old.provenance()==before
print('isolated')
"""
        for order in [('old','new','old'),('new','old','new')]:
            run=subprocess.run([sys.executable,'-c',script,str(ROOT),*order],capture_output=True,text=True,timeout=15);self.assertEqual(run.returncode,0,run.stderr);self.assertEqual(run.stdout.strip(),'isolated')

if __name__=='__main__':unittest.main()
