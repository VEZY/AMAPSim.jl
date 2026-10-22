from pathlib import Path
import json,hashlib,shutil
arc=Path(__file__).resolve().parent
dest=Path('/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/dev/evidence/perf3-2026-10-22')
receipt=json.loads((arc/'perf3-independent.json').read_text())
assert receipt.get('all_checks_passed') is True and receipt.get('status')=='passed_independent_perf3_pilot_audit',receipt.get('status')
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
pins=receipt.get('artifact_sha256',receipt.get('artifact_sha256s',{}))
for path,digest in pins.items():assert sha(Path(path))==digest,path
selected=[]
def keep(p,relative):
 q=dest/relative;q.parent.mkdir(parents=True,exist_ok=True)
 if q.exists():assert sha(q)==sha(p),(q,p)
 else:shutil.copy2(p,q)
 selected.append(dict(source_path=str(p),relative_path=str(relative),bytes=q.stat().st_size,sha256=sha(q)))
for name in ['controller-tests','controller-tests2','controller-tests-final','smoke','gl-smoke','measurements','measurements-final']:
 for p in sorted((arc/name).rglob('*')):
  if p.is_file():keep(p,Path('runs')/name/p.relative_to(arc/name))
for name in ['setup.jl','setup.log','setup-launch.json','setup-launch-result.json','setup-close.json','setup-close-result.json']:
 if (arc/name).exists():keep(arc/name,Path('environment')/name)
for name in ['measure-driver.jl','ui-validation.jl','prepare-run.py','verify-run.py','audit-perf3.py','collect-evidence.py']:
 keep(arc/name,Path('drivers')/name)
keep(arc/'perf3-independent.json',Path('audits/perf3-independent.json'))
for name in ['perf3-timing-summary.json']:
 if (arc/name).exists():keep(arc/name,Path('audits')/name)
dest.mkdir(parents=True,exist_ok=True)
(dest/'selected-artifacts.json').write_text(json.dumps(dict(schema_version=1,collector_sha256=sha(Path(__file__)),artifact_count=len(selected),bytes=sum(r['bytes'] for r in selected),artifacts=selected),indent=2,sort_keys=True)+'\n')
print('copied',len(selected),'artifacts')
