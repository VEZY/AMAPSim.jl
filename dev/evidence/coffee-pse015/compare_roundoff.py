"""Supplement exact coffee parity with the existing geometry tolerance, without changing outputs."""
from pathlib import Path
import argparse, csv, hashlib, importlib.util, json, math, struct, tomllib
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('base', type=Path)
parser.add_argument('candidate', type=Path)
parser.add_argument('report', type=Path)
args = parser.parse_args()
base, candidate = args.base, args.candidate
spec = importlib.util.spec_from_file_location('strict', Path(__file__).resolve().parents[2]/'compare_coffee_assets.py')
strict = importlib.util.module_from_spec(spec); spec.loader.exec_module(strict)
exact = strict.compare(base, candidate)
assert not exact['passed']
assert all(row['baseline'] == row['generated'] for row in exact['svg_sha256'].values())
assert len(exact['svg_sha256']) == 13
ATOL = RTOL = 1e-12

def difference(a, b):
    assert isinstance(a, float) and isinstance(b, float) and math.isfinite(a) and math.isfinite(b)
    delta = abs(a-b)
    bound = max(ATOL, RTOL*max(abs(a),abs(b)))
    return {'base': a, 'candidate': b, 'abs_delta': delta, 'bound': bound,
            'within_existing_bound': delta <= bound,
            'ulp_distance': abs(struct.unpack('q', struct.pack('d', a))[0] - struct.unpack('q', struct.pack('d', b))[0])}

record_allowed = {
    'final_geometry.surface_area_cm2',
    'plantgeom_comparison.realized_amapsim.leaf_elevation_degrees_median',
}
record_diffs = []
def record_compare(a,b,path):
    assert type(a) is type(b), path
    if isinstance(a,dict):
        assert a.keys() == b.keys(), path
        for key in a: record_compare(a[key], b[key], path+'.'+key)
    elif isinstance(a,list):
        assert len(a)==len(b), path
        for i,(av,bv) in enumerate(zip(a,b)): record_compare(av,bv,f'{path}[{i}]')
    elif a != b:
        assert path in record_allowed, path
        record_diffs.append({'field': path, **difference(a,b)})
a=tomllib.loads((base/'coffee-example-record.toml').read_text()); b=tomllib.loads((candidate/'coffee-example-record.toml').read_text())
for key in strict.SCIENTIFIC_FIELDS: record_compare(a[key],b[key],key)
assert {d['field'] for d in record_diffs} == record_allowed

allowed_columns = {
    'coffee-final-organs.csv': {'base_x','base_y','base_z','tip_x','tip_y','tip_z','direction_x','direction_y','direction_z','geometric_length'},
    'coffee-geometry-summary.csv': {'surface_area_cm2'},
    'coffee-plantgeom-comparison.csv': {'amapsim','relative_difference'},
}
report = {'strict_comparator_passed': exact['passed'], 'scope': 'Supplemental read-only geometry comparison; strict result and original bytes preserved',
          'base_revision':'08eac7b55b181d74428f3bfaca5964ba8896cf03', 'candidate_revision':'d7b035d6cdd6ef13df520b0200ae44c29db65d8e',
          'atol':ATOL,'rtol':RTOL,'scalar_bound':'max(atol, rtol*max(abs(base), abs(candidate)))',
          'existing_contract':'test/test-coffee-example.jl:1087-1097, geometry transform roundtrip',
          'runtime_origin':'Unresolved: dependency set and CI machine differed. This audit does not attribute the difference to a specific package or unordered reductions.',
          'exact_svg_count':13, 'scientific_record_differences':record_diffs, 'files':{}}
assert {p.name for p in base.glob('*.csv')} == {p.name for p in candidate.glob('*.csv')}
assert len(list(base.glob('*.csv'))) == 7
for left in sorted(base.glob('*.csv')):
    right=candidate/left.name
    ar=list(csv.DictReader(left.open())); br=list(csv.DictReader(right.open()))
    assert len(ar)==len(br)
    changes=[]
    for i,(x,y) in enumerate(zip(ar,br)):
        assert x.keys()==y.keys()
        for key,value in x.items():
            if value==y[key]: continue
            assert key in allowed_columns.get(left.name,set()), (left.name,key)
            if left.name=='coffee-plantgeom-comparison.csv': assert x['metric']=='leaf_elevation_degrees_median'
            changes.append({'row':i+1,'organ_id':x.get('organ_id'),'column':key,
                            'base_text':value,'candidate_text':y[key],**difference(float(value),float(y[key]))})
    report['files'][left.name]={'rows':len(ar),'sha256_base':hashlib.sha256(left.read_bytes()).hexdigest(),
       'sha256_candidate':hashlib.sha256(right.read_bytes()).hexdigest(),'differing_cells':changes,
       'all_differences_within_existing_geometry_bound':all(d['within_existing_bound'] for d in changes)}
report['supplemental_comparison_passed'] = all(d['within_existing_bound'] for d in record_diffs) and all(v['all_differences_within_existing_geometry_bound'] for v in report['files'].values())
assert report['supplemental_comparison_passed']
args.report.write_text(json.dumps(report,indent=2)+'\n')
print('Supplemental geometry comparison PASS; strict exact comparison remains FAIL; 13 SVGs and all other scientific fields exact.')
