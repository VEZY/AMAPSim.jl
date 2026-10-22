from pathlib import Path
import hashlib, json, re, statistics, tomllib
arc=Path(__file__).resolve().parent
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
load=lambda p:tomllib.loads(p.read_text())
report={'schema_version':1,'successful_runs':{},'manifest_differences':{},'geometry':{}}
success=['pg-docs-migration','pg-focused-final','pg-full-optimized','amap-focused-baseline','amap-focused-candidate','vpalm-functional-baseline','vpalm-functional-candidate','vpalm-bend-baseline-final','vpalm-bend-candidate','amap-geometry-baseline','amap-geometry-candidate']
for name in success:
 folder=arc/name;receipt=json.loads((folder/'close-result.json').read_text());value=receipt['result']['content'][0]['text']
 assert value=='(running = false, exitcode = 0, termsignal = 0, timed_out = false)',(name,value)
 before=json.loads((folder/'source-before.json').read_text())
 changed=[p for p,h in before['guard_sha256'].items() if not Path(p).is_file() or sha(Path(p))!=h]
 assert not changed,(name,changed)
 assert sha(Path(before['driver']))==before['driver_sha256'],name
 report['successful_runs'][name]={'receipt':value,'guarded_files':len(before['guard_sha256']),'driver_sha256':before['driver_sha256'],'sources_unchanged':True,'process_log_sha256':sha(folder/'process.log')}
for kind in ['amap','amap-test','xpalm']:
 a=load(arc/f'environments/{kind}-baseline/Manifest.toml')['deps'];b=load(arc/f'environments/{kind}-candidate/Manifest.toml')['deps']
 diff=sorted(k for k in a.keys()|b.keys() if a.get(k)!=b.get(k));assert diff==['PlantGeom'],(kind,diff)
 report['manifest_differences'][kind]=diff
baseline=Path('/Users/rvezy/Documents/dev/PlantGeom/src');installed=Path('/Users/rvezy/.julia/packages/PlantGeom/k5Lv8/src')
assert {str(p.relative_to(baseline)):sha(p) for p in baseline.rglob('*.jl')}=={str(p.relative_to(installed)):sha(p) for p in installed.rglob('*.jl')}
report['baseline_source_identical_registered_0_20_0']=True
vpalm=[load(arc/f'vpalm-functional-{side}/vpalm-signatures.toml') for side in ['baseline','candidate']];assert vpalm[0]==vpalm[1]
report['vpalm_canonical_signatures_exact']=True
compact=[load(arc/f'amap-geometry-{side}/canonical-geometry-digests.toml') for side in ['baseline','candidate']]
assert compact[0]['prepared_inputs_sha256']==compact[1]['prepared_inputs_sha256']
assert all(x['status']=='passed_exact_comparison' for x in compact)
assert len(compact[0]['pairs'])==len(compact[1]['pairs'])==104
DIGESTS={'semantic_sha256','geometry_objects_sha256','persisted_attributes_sha256','geometry_table_sha256','per_owner_mesh_sha256','merged_mesh_sha256','geometry_rng_sha256'}
checks=0
for a,b in zip(compact[0]['pairs'],compact[1]['pairs']):
 for field in ['profile','horizon','repetition']:assert a[field]==b[field]
 for side in ['reference','candidate']:
  assert set(a[side])==set(b[side])==DIGESTS
  for field in a[side]:assert a[side][field]==b[side][field],(a['profile'],a['horizon'],a['repetition'],side,field);checks+=1
report['geometry']['cross_version_exact_digest_checks']=checks
report['geometry']['pairs_per_environment']=104
raw=[load(arc/f'amap-geometry-{side}/comparison.toml') for side in ['baseline','candidate']]
expected_grid=[(profile,i/4,repetition) for profile in ['rauh','merisier'] for i in range(13) for repetition in range(4)]
for index,d in enumerate(raw):
 assert compact[index]['comparison_sha256']==sha(arc/f"amap-geometry-{['baseline','candidate'][index]}/comparison.toml")
 assert [(r['profile'],r['horizon'],r['repetition']) for r in d['pairs']]==expected_grid
 assert d['source_files_unchanged'] and d['source_sha256_before']==d['source_sha256_after']
 for rawrow,record in zip(d['pairs'],compact[index]['pairs']):
  for side in ['reference','candidate']:
   assert {key:rawrow[side][key] for key in DIGESTS}==record[side]
 assert sha(Path(d['prepared_inputs']))==d['prepared_inputs_sha256']
 assert d['status']=='passed_exact_comparison'
 warm=[r for r in d['pairs'] if r['sample_kind']=='warm_pair']
 assert len(warm)==78
 assert all(r[s]['geometry'][f]==0 for r in warm for s in ['reference','candidate'] for f in ['compile_seconds','recompile_seconds'])
 for r in d['pairs']:
  assert r['status']=='exact_match' and r['frozen_scene_parameters_unchanged']
report['geometry']['warm_compile_recompile_zero']=True
summary={}
for profile in ['rauh','merisier']:
 rows=[[r for r in d['pairs'] if r['profile']==profile and r['sample_kind']=='warm_pair' and r['horizon']>0] for d in raw]
 assert len(rows[0])==len(rows[1])==36
 def metric(which,side,key):return [r[side]['geometry'][key] for r in rows[which]]
 def ms(values):return {'median':statistics.median(values)*1000,'minimum':min(values)*1000,'maximum':max(values)*1000}
 entry={}
 for i,label in enumerate(['released','upstream']):
  entry[label]={s:{'milliseconds':ms(metric(i,s,'seconds')),'median_allocated_bytes':statistics.median(metric(i,s,'allocated_bytes')),'median_allocation_count':statistics.median(metric(i,s,'allocation_count'))} for s in ['reference','candidate']}
 entry['upstream_effect_no_amap_adapter_ratio_median']=statistics.median(a/b for a,b in zip(metric(0,'reference','seconds'),metric(1,'reference','seconds')))
 entry['upstream_adapter_speedup_ratio_median']=statistics.median(a/b for a,b in zip(metric(1,'reference','seconds'),metric(1,'candidate','seconds')))
 entry['horizon3_ms']={label:{s:ms([r[s]['geometry']['seconds'] for r in rows[i] if r['horizon']==3]) for s in ['reference','candidate']} for i,label in enumerate(['released','upstream'])}
 summary[profile]=entry
report['geometry']['summary']=summary
report['limits']=['Same-process paired observations within each environment, one separate process per PlantGeom version; no process-level confidence intervals.', 'No new GL/render FPS or visual C++ parity claim.', 'Full PlantGeom docs build reached its 600s cap during ExpandTemplates; package doctest and automated visual regression tests passed.','VPalm is focused headless small static/dynamic contracts, not full package, visual or long-duration qualification.']
(arc/'upstream-audit.json').write_text(json.dumps(report,indent=2,sort_keys=True)+'\n')
print(json.dumps({'geometry':report['geometry'],'successful_runs':len(success)},indent=2))
