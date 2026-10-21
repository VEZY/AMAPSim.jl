#!/usr/bin/env python3
"""Project an independently captured native final physical decomposition.

The full raw is the immutable 414-U reference plus a postrun-only supplement.
The public supplement can therefore reconstruct and hash the full new capture
without duplicating the historical raw stream, input or tape.
"""
from __future__ import annotations
import argparse,hashlib,json,math,tomllib
from collections import defaultdict
from pathlib import Path
import capture_rauh_final_mtg_replay as producer

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[2]
PREVIOUS=ROOT/'test/fixtures/rauh_stage2_extended_profile_replay/rauh_stage2'
PREVIOUS_RAW_SHA256='c4decae25e830ee572429a56fba3f2351f92f0aefdba20678511b1705fc49ad5'
GROUPS={'final_mtg_growth_unit':'growth_units','final_mtg_cycle':'cycles','final_mtg_zone':'zones','final_mtg_test':'tests','final_mtg_internode':'internodes'}
KINDS=set(GROUPS)|{'final_mtg_complete'}
def sha(raw):return hashlib.sha256(raw).hexdigest()
def rows(raw):return [json.loads(line)for line in raw.splitlines()if line.strip()]
def payload(row):return {key:value for key,value in row.items()if key not in('schema_version','record_kind')}
def reconstruct(supplement):
    old=(PREVIOUS/'raw.jsonl').read_bytes()
    if sha(old)!=PREVIOUS_RAW_SHA256:raise ValueError('immutable full native reference changed')
    lines=old.splitlines(keepends=True);indices=[i for i,line in enumerate(lines)if json.loads(line)['record_kind']=='endpoint_terminal']
    if len(indices)!=1:raise ValueError('previous stage completion anchor differs')
    i=indices[0];return b''.join(lines[:i])+supplement+b''.join(lines[i:])
def validate_structure(data):
    axes={r['axis_id']:r for r in data['axes']}
    if len(axes)!=len(data['axes']):raise ValueError('duplicate final axis')
    gu={};cycles={};zones={};tests={};internodes={}
    for row in data['growth_units']:
        key=(row['axis_id'],row['gu_index_zero_based'])
        if key in gu or key[0]not in axes:raise ValueError('invalid GU owner or identity')
        gu[key]=row
    for row in data['cycles']:
        key=(row['axis_id'],row['gu_index_zero_based'],row['cycle_index_zero_based'])
        if key in cycles or key[:2]not in gu:raise ValueError('invalid cycle owner or identity')
        cycles[key]=row
    for row in data['zones']:
        key=(row['axis_id'],row['gu_index_zero_based'],row['cycle_index_zero_based'],row['zone_index_zero_based'])
        if key in zones or key[:3]not in cycles:raise ValueError('invalid zone owner or identity')
        zones[key]=row
    for row in data['tests']:
        key=tuple(row[k]for k in('axis_id','gu_index_zero_based','cycle_index_zero_based','zone_index_zero_based','test_index_within_zone_zero_based'))
        if key in tests or key[:4]not in zones or row['internode_count']not in(0,1):raise ValueError('invalid physical test')
        tests[key]=row
    for row in data['internodes']:
        key=tuple(row[k]for k in('axis_id','gu_index_zero_based','cycle_index_zero_based','zone_index_zero_based','test_index_within_zone_zero_based'))
        if key in internodes or key not in tests or tests[key]['internode_count']!=1:raise ValueError('invalid internode owner')
        if row['physiological_age_inherited_from_growth_unit']!=gu[key[:2]]['physiological_age']:raise ValueError('internode physiological age owner differs')
        for field in('test_index_within_cycle_zero_based','test_index_within_gu_zero_based','test_index_within_axis_zero_based'):
            if row[field]!=tests[key][field]:raise ValueError('internode test rank differs')
        internodes[key]=row
    if {key for key,row in tests.items()if row['internode_count']==1}!=set(internodes):raise ValueError('realized tests and internodes differ')
    def descendants(mapping,key):return [r for k,r in mapping.items()if k[:len(key)]==key]
    def count(row,key,field,mapping):
        if row[field]!=len(descendants(mapping,key)):raise ValueError('physical child count differs: '+field)
    for key,row in gu.items():
        for field,mapping in [('cycle_count',cycles),('zone_count',zones),('test_count',tests),('internode_count',internodes)]:count(row,key,field,mapping)
    for key,row in cycles.items():
        for field,mapping in [('zone_count',zones),('test_count',tests),('internode_count',internodes)]:count(row,key,field,mapping)
    for key,row in zones.items():
        for field,mapping in [('test_count',tests),('internode_count',internodes)]:count(row,key,field,mapping)
    for actor,row in axes.items():
        for field,mapping in [('growth_unit_count',gu),('test_count',tests),('realized_count',internodes)]:count(row,(actor,),field,mapping)
    for mapping in(gu,cycles,zones,tests):
        groups=defaultdict(list)
        for key in mapping:groups[key[:-1]].append(key[-1])
        if any(sorted(indices)!=list(range(len(indices)))for indices in groups.values()):raise ValueError('physical child ordinals have gaps')
    for actor in axes:
        selected=[row for key,row in sorted(tests.items())if key[0]==actor]
        if [r['test_index_within_axis_zero_based']for r in selected]!=list(range(len(selected))):raise ValueError('axis test ordinals differ')
        selected=[row for key,row in sorted(internodes.items())if key[0]==actor]
        if [r['internode_index_within_axis_zero_based']for r in selected]!=list(range(len(selected))):raise ValueError('axis internode ordinals differ')
    expected=dict(axis_count=len(axes),growth_unit_count=len(gu),cycle_count=len(cycles),zone_count=len(zones),test_count=len(tests),internode_count=len(internodes))
    if data['summary']!=expected:raise ValueError('final physical completion counters differ')
    return data
def extract(raw_path,capture_path):
    raw_path,capture_path=Path(raw_path),Path(capture_path);raw=raw_path.read_bytes();cap=json.loads(capture_path.read_bytes())
    wanted=dict(oracle=producer.ORACLE,operation='replay',profile='rauh',requested_stage=2,seed=1,profile_completed=True,prefix_validated=True,process_exitcode=1,termsignal=0,harness_exitcode=0,uniform_count=414,source_tree_sha256='30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273',topology_simplification=0,geometry_simplification=0,geometry=False)
    if any(cap.get(key)!=value for key,value in wanted.items()):raise ValueError('native completed capture contract differs')
    if cap['raw_sha256']!=sha(raw)or cap['producer_sha256']!=sha(Path(producer.__file__).read_bytes())or cap['axillary_extension']!=producer.provenance()or cap['image_sha256']!=producer.core.legacy.IMAGE:raise ValueError('native capture/tool hash differs')
    native_rows=rows(raw);tape=producer.tape_rows(PREVIOUS/'uniforms.txt');values=producer.capacity.chunked(PREVIOUS/'values.txt',producer.capacity._original_record)
    if cap['uniform_tape_sha256']!=sha((PREVIOUS/'uniforms.txt').read_bytes())or cap['parameter_sha256']!=sha((PREVIOUS/'input.fpa').read_bytes()):raise ValueError('immutable shared input or tape differs')
    producer.validate_rows(native_rows,values,tape)
    supplement=b''.join(line for line in raw.splitlines(keepends=True)if json.loads(line)['record_kind']in KINDS)
    if reconstruct(supplement)!=raw:raise ValueError('engine stream or original final axes changed')
    selected=rows(supplement)
    if not selected or selected[-1]['record_kind']!='final_mtg_complete'or sum(r['record_kind']=='final_mtg_complete'for r in selected)!=1:raise ValueError('physical snapshot is incomplete')
    for row in selected:
        if row.get('schema_version')!=1 or any(isinstance(v,float)and not math.isfinite(v)for v in row.values()):raise ValueError('invalid physical snapshot value')
    data=dict(schema_version=1,requested_stage=2,seed=1,axes=[payload(r)for r in native_rows if r['record_kind']=='axis_snapshot'])
    for kind,group in GROUPS.items():data[group]=[payload(r)for r in selected if r['record_kind']==kind]
    completion=payload(selected[-1]);horizon=completion.pop('horizon')
    if horizon!=2:raise ValueError('physical horizon differs')
    data['summary']=completion
    data['provenance']=dict(expected_data_origin=producer.ORACLE,input_sha256=cap['parameter_sha256'],uniform_tape_sha256=cap['uniform_tape_sha256'],raw_sha256=sha(raw),capture_manifest_sha256=sha(capture_path.read_bytes()),supplement_sha256=sha(supplement),base_raw_sha256=PREVIOUS_RAW_SHA256,producer_sha256=sha(Path(producer.__file__).read_bytes()),snapshot_header_sha256=sha((HERE/'rauh_final_mtg_snapshot.hpp').read_bytes()),extractor_sha256=sha(Path(__file__).read_bytes()),uniform_capacity=512,event_capacity=512,uniform_count=414,physical_scope='native direct Ss axis/GU/cycle/zone/test/internode; empty containers retained; no AnnualShoot counterpart',unavailable_fields=['growth_unit_birth_time','cycle_birth_time','zone_birth_time','unrealized_test_birth_time','internode_length'],source_only_fields=['growth_units.test_interval','cycles.intrinsic_ended'],raw_reconstruction='insert supplement before unique endpoint_terminal in immutable base raw')
    validate_structure(data);return data,supplement
def main():
    parser=argparse.ArgumentParser(description=__doc__)
    for name in('raw','capture','output','supplement'):parser.add_argument('--'+name,type=Path,required=True)
    args=parser.parse_args()
    try:
        if args.output.exists()or args.supplement.exists():raise ValueError('refuse overwrite')
        data,supplement=extract(args.raw,args.capture)
        import extract_rauh_stage2_extended_profile_replay as common
        args.output.write_bytes(common._projector()[0].mechanisms.toml_bytes(data));args.supplement.write_bytes(supplement)
    except(ValueError,OSError,KeyError)as error:parser.exit(1,str(error)+'\n')
if __name__=='__main__':main()
