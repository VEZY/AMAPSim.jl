from pathlib import Path
import gzip,hashlib,json,shutil
arc=Path(__file__).resolve().parent;repo=arc.parents[2]/'AMAPSim.jl';dest=repo/'dev/evidence/perf3-upstream-2026-10-22';selected=[]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def keep(p,relative,compress=False):
 q=dest/relative;q.parent.mkdir(parents=True,exist_ok=True)
 data=p.read_bytes()
 if compress:data=gzip.compress(data,mtime=0)
 if q.exists():assert q.read_bytes()==data,(str(q),str(p))
 else:q.write_bytes(data)
 selected.append({'source_path':str(p),'path':str(relative),'bytes':q.stat().st_size,'sha256':sha(q),'source_sha256':sha(p),'gzip':compress})
for folder in sorted(arc.iterdir()):
 if folder.is_dir() and folder.name!='environments':
  for p in sorted(folder.iterdir()):
   if p.is_file() and p.name!='vpalm-signatures.jls':
    # Canonical payloads are losslessly compressed, retain both actual files.
    zipped=p.name=='vpalm-signatures.toml'
    keep(p,Path('runs')/folder.name/(p.name+('.gz' if zipped else '')),zipped)
for p in sorted((arc/'environments').rglob('*')):
 if p.is_file():keep(p,Path('environments')/p.relative_to(arc/'environments'))
for p in sorted(arc.glob('*')):
 if p.is_file() and p.name not in ('kaimon-allowed-projects.json','kaimon-resources.json') and p.suffix in ('.jl','.py','.json','.toml'):
  keep(p,Path('drivers' if p.suffix in ('.jl','.py') else 'audits')/p.name)
# Reuse the previously committed frozen input receipt rather than duplicate its3.7MiB binary.
keep(arc.parent/'perf3-geometry-2026-10-22/inputs/frozen-inputs.bin.toml',Path('audits/frozen-inputs.bin.toml'))
(dest/'selected-artifacts.json').write_text(json.dumps({'schema_version':1,'artifacts':selected,'omitted':'Frozen input3.7MiB binary is local and reproducible via previous PERF-3 driver. VPalm JLS is redundant with complete losslessly compressed canonical TOML. Generated documentation site and node outputs are excluded.'},indent=2,sort_keys=True)+'\n')
print('retained',len(selected),'artifacts',sum(x['bytes'] for x in selected),'bytes')
