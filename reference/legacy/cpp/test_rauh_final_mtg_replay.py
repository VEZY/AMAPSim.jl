"""Offline physical-source reconstruction, hierarchy integrity and zero filtering."""
import copy,hashlib,json,tempfile,tomllib,unittest
from pathlib import Path
import extract_rauh_final_mtg_replay as extractor
import capture_rauh_final_mtg_replay as producer
import extract_rauh_stage2_extended_profile_replay as common
ROOT=Path(__file__).resolve().parents[3]
FIXTURE=ROOT/'test/fixtures/rauh_final_mtg_replay'

class NativeFinalMtgTests(unittest.TestCase):
    def setUp(self):
        self.index=tomllib.loads((FIXTURE/'index.toml').read_text())
        self.expected=tomllib.loads((FIXTURE/'expected.toml').read_text())
        self.supplement=(FIXTURE/'snapshot.jsonl').read_bytes()
        self.raw=extractor.reconstruct(self.supplement)
    def test_all_compact_artifact_dependency_and_tool_hashes(self):
        for section,base in [('artifacts',FIXTURE),('dependencies',ROOT),('tools',ROOT)]:
            for ref in self.index[section].values():self.assertEqual(hashlib.sha256((base/ref['path']).read_bytes()).hexdigest(),ref['sha256'])
        for name in ['capture-manifest.json','record-capture-manifest.json']:
            cap=json.loads((FIXTURE/name).read_text());self.assertEqual(hashlib.sha256(self.raw).hexdigest(),cap['raw_sha256']);self.assertEqual(cap['oracle'],producer.ORACLE);self.assertEqual(cap['uniform_count'],414);self.assertTrue(cap['profile_completed'])
        self.assertEqual(len(list(FIXTURE.iterdir())),7)
    def test_native_full_raw_is_reconstructed_without_duplication(self):
        rows=extractor.rows(self.raw);previous=(extractor.PREVIOUS/'raw.jsonl').read_bytes()
        filtered=b''.join(line for line in self.raw.splitlines(keepends=True)if json.loads(line)['record_kind']not in extractor.KINDS)
        self.assertEqual(filtered,previous)
        self.assertEqual([r for r in rows if r['record_kind']=='axis_snapshot'],[r for r in extractor.rows(previous)if r['record_kind']=='axis_snapshot'])
        self.assertTrue(all(r['record_kind']in extractor.KINDS for r in extractor.rows(self.supplement)))
    def test_independent_native_source_reextraction_is_byte_identical(self):
        with tempfile.TemporaryDirectory()as directory:
            path=Path(directory)/'raw.jsonl';path.write_bytes(self.raw)
            data,supplement=extractor.extract(path,FIXTURE/'capture-manifest.json')
        cap=json.loads((FIXTURE/'record-capture-manifest.json').read_text())
        data['provenance'].update(record_raw_sha256=cap['raw_sha256'],record_capture_manifest_sha256=hashlib.sha256((FIXTURE/'record-capture-manifest.json').read_bytes()).hexdigest())
        self.assertEqual(data,self.expected);self.assertEqual(supplement,self.supplement)
        self.assertEqual(common._projector()[0].mechanisms.toml_bytes(data),(FIXTURE/'expected.toml').read_bytes())
    def test_real_physical_containers_ranks_and_internode_birth_are_direct(self):
        data=self.expected;self.assertEqual(data['summary'],dict(axis_count=150,growth_unit_count=73,cycle_count=73,zone_count=87,test_count=195,internode_count=195))
        self.assertEqual(extractor.validate_structure(data),data)
        first=data['internodes'][0];self.assertEqual((first['axis_id'],first['gu_index_zero_based'],first['birth_time'],first['physiological_age_inherited_from_growth_unit']),(1,0,.04,1))
        self.assertEqual(sum(axis['growth_unit_count']==0 for axis in data['axes']),78)
        self.assertFalse(any(key.endswith('birth_time')for key in data['growth_units'][0]))
        self.assertIn('internode_length',data['provenance']['unavailable_fields'])
    def test_missing_containers_wrong_owners_and_wrong_counts_are_rejected(self):
        for group in ['growth_units','cycles','zones','tests','internodes']:
            data=copy.deepcopy(self.expected);data[group].pop(0)
            with self.subTest(group=group),self.assertRaises(ValueError):extractor.validate_structure(data)
        for group,key in [('cycles','gu_index_zero_based'),('zones','cycle_index_zero_based'),('tests','zone_index_zero_based'),('internodes','test_index_within_zone_zero_based')]:
            data=copy.deepcopy(self.expected);data[group][0][key]=999
            with self.subTest(group=group),self.assertRaises(ValueError):extractor.validate_structure(data)
    def test_empty_zone_is_retained_instead_of_filtered(self):
        # Authored validation-only structure; no simulated or calibrated output.
        data=copy.deepcopy(self.expected)
        row=dict(axis_id=1,gu_index_zero_based=0,cycle_index_zero_based=0,zone_index_zero_based=2,test_count=0,internode_count=0)
        data['zones'].append(row);data['cycles'][0]['zone_count']+=1;data['growth_units'][0]['zone_count']+=1;data['summary']['zone_count']+=1
        extractor.validate_structure(data)
        data['zones'].pop()
        with self.assertRaises(ValueError):extractor.validate_structure(data)
    def test_physical_test_can_be_unrealized_without_a_fabricated_birth(self):
        data=copy.deepcopy(self.expected);test=data['tests'][0];test['internode_count']=0
        data['internodes'].pop(0)
        for row in data['internodes']:
            if row['axis_id']==1:row['internode_index_within_axis_zero_based']-=1
        data['axes'][0]['realized_count']-=1;data['growth_units'][0]['internode_count']-=1;data['cycles'][0]['internode_count']-=1;data['zones'][0]['internode_count']-=1;data['summary']['internode_count']-=1
        extractor.validate_structure(data)
        self.assertNotIn('birth_time',test)
    def test_changed_snapshot_cannot_reuse_native_capture_hash(self):
        rows=extractor.rows(self.supplement);next(r for r in rows if r['record_kind']=='final_mtg_internode')['birth_time']+=.1
        changed=b''.join((json.dumps(r,separators=(',',':'))+'\n').encode()for r in rows)
        with tempfile.TemporaryDirectory()as directory:
            path=Path(directory)/'changed';path.write_bytes(extractor.reconstruct(changed))
            with self.assertRaises(ValueError):extractor.extract(path,FIXTURE/'capture-manifest.json')

if __name__=='__main__':unittest.main()
