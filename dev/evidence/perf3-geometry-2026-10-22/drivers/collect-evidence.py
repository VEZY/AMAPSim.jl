from pathlib import Path
import hashlib,json,shutil
arc=Path(__file__).resolve().parent
repo=arc.parents[2]/'AMAPSim.jl'
dest=repo/'dev/evidence/perf3-geometry-2026-10-22'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
selected=[]
def keep(p,relative):
 q=dest/relative;q.parent.mkdir(parents=True,exist_ok=True)
 if q.exists():assert sha(q)==sha(p),(str(q),str(p))
 else:shutil.copy2(p,q)
 selected.append(dict(source_path=str(p),path=str(relative),bytes=q.stat().st_size,sha256=sha(q)))
for name in ('profile','inputs','comparison','comparison-final','focused','focused-final','controller'):
 for p in sorted((arc/name).rglob('*')):
  if p.is_file() and p.name!='frozen-inputs.bin':keep(p,Path('runs')/name/p.relative_to(arc/name))
for name in ('baseline-reconstruction.jl','benchmark-before-source-normalization.jl','reconstruction-before-strict-euler-guard.jl','test-euler-before-null-expectation-fix.jl'):
 keep(arc/name,Path('sources')/name)
for name in ('profile.jl','prepare-inputs.jl','compare.jl','focused-tests.jl','controller-tests.jl','prepare-run.py','audit-geometry.py','collect-evidence.py'):
 keep(arc/name,Path('drivers')/name)
for name in ('geometry-independent.json','validation-final.json','parent-provenance-args.json','parent-provenance-result.json'):
 keep(arc/name,Path('audits')/name)
(dest/'selected-artifacts.json').write_text(json.dumps(dict(schema_version=1,artifact_count=len(selected),artifacts=selected,omitted='frozen-inputs.bin is retained in the local validation archive; its SHA and reproducible generation receipt are delivered.'),indent=2,sort_keys=True)+'\n')
print('copied',len(selected),'artifacts into',dest)
