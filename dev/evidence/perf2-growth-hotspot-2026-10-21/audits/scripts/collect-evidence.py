from pathlib import Path
import json,hashlib,shutil
arc=Path(__file__).resolve().parent
dest=Path('/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/dev/evidence/perf2-growth-hotspot-2026-10-21')
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
receipt=json.loads((arc/'final-validation-independent.json').read_text())
assert receipt['status']=='passed_independent_final_growth_hotspot_validation_audit' and receipt['all_checks_passed'] is True
for source_path,digest in receipt['artifact_sha256'].items():
    assert sha(Path(source_path))==digest,source_path
selected=[]
def keep(src,relative):
    target=dest/relative
    target.parent.mkdir(parents=True,exist_ok=True)
    if target.exists(): assert sha(target)==sha(src),(src,target)
    else: shutil.copy2(src,target)
    assert sha(target)==sha(src)
    selected.append(dict(source_path=str(src),relative_path=str(relative),sha256=sha(target),bytes=target.stat().st_size))
for name in ('before-rauh','before-merisier','after-rauh','after-merisier','repeat2-before-merisier','repeat2-after-merisier','repeat-before-merisier'):
    for p in sorted((arc/name).rglob('*')):
        if p.is_file():keep(p,Path('runs')/name/p.relative_to(arc/name))
for name in ('focused','global-final','replay-rauh','replay-merisier'):
    for p in sorted((arc/name).rglob('*')):
        if p.is_file():keep(p,Path('validation')/name/p.relative_to(arc/name))
for name in ('initial.json','environment.json','provenance.json','resume-environment.json','resume-provenance.json','resume-driver-change.json'):
    keep(arc/name,Path('provenance')/name)
keep(arc/'repeat-interrupted-driver.jl',Path('runs/repeat-before-merisier/interrupted-driver.jl'))
for name in ('measurements-independent.json','repeat2-independent.json','final-validation-independent.json','final-validation-independent-native-rauh.json','final-validation-independent-native-merisier.json'):
    keep(arc/name,Path('audits')/name)
for name in ('audit-measurements.py','audit-repeat.py','audit-final.py','prepare-run.py','verify-run-inputs.py','collect-evidence.py'):
    keep(arc/name,Path('audits/scripts')/name)
keep(arc.parent/'perf2-compilation-2026-10-21/audit-native-replay-reports.py',Path('audits/scripts/audit-native-replay-reports.py'))
manifest=dict(schema_version=1,collector_sha256=sha(Path(__file__)),archive_root=str(arc),selection='Completed main timings, functional gates, supplemental pair, prior interrupted driver attempt and independent audit receipts; partial/failed profiling classified in README. No experimental architecture snapshots copied.',artifact_count=len(selected),bytes=sum(x['bytes'] for x in selected),artifacts=selected)
(dest/'selected-artifacts.json').write_text(json.dumps(manifest,indent=2,sort_keys=True)+'\n')
print(json.dumps({'selected':len(selected),'bytes':manifest['bytes']}))
