from pathlib import Path
import json,hashlib,shutil
arc=Path(__file__).resolve().parent;repo=arc.parents[2]/'AMAPSim.jl';dest=repo/'dev/evidence/perf3-axial-2026-10-22';selected=[]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def keep(p,relative):
 q=dest/relative;q.parent.mkdir(parents=True,exist_ok=True)
 if q.exists():assert q.read_bytes()==p.read_bytes(),q
 else:shutil.copy2(p,q)
 selected.append({'source_path':str(p),'path':str(relative),'bytes':q.stat().st_size,'sha256':sha(q)})
for name in ['geometry-profile','axial-probe','local-mesh-probe','focused','controller','comparison']:
 for p in sorted((arc/name).iterdir()):
  if p.is_file():keep(p,Path('runs')/name/p.name)
for p in sorted(arc.iterdir()):
 if p.is_file() and p.suffix in ['.jl','.py']:
  keep(p,Path('sources' if p.name=='baseline-reconstruction.jl' else 'drivers')/p.name)
for name in ['diagnostic-close-audit.json','local-mesh-independent.json','axial-comparison-independent.json','validation-receipt.json']:
 keep(arc/name,Path('audits')/name)
keep(arc/'local-mesh-reuse-design.md',Path('experiments/local-mesh-reuse-design.md'))
prior=arc.parent/'perf3-upstream-2026-10-22/environments'
for name in ['amap-baseline','amap-candidate']:
 for p in sorted((prior/name).iterdir()):
  if p.is_file():keep(p,Path('environments')/name/p.name)
for name in ['Project.toml','Manifest.toml']:
 keep(repo/('test/Project.toml' if name=='Project.toml' else 'Manifest.toml'),Path('environments/test-workspace')/name)
keep(arc.parent/'perf3-geometry-2026-10-22/inputs/frozen-inputs.bin.toml',Path('audits/frozen-inputs.bin.toml'))
(dest/'selected-artifacts.json').write_text(json.dumps({'schema_version':1,'artifacts':selected,'omitted':'No repeated3.7MiB frozen binary. Source is pinned by receipt and benchmark regenerates it. Unrelated Kaimon tool/session inventories stay local.'},indent=2,sort_keys=True)+'\n')
print('artifacts',len(selected),'bytes',sum(x['bytes'] for x in selected))
