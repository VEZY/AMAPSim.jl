"""Copy completed evidence without launching Julia or modifying raw receipts."""
from pathlib import Path
import hashlib, json, re, shutil, tomllib

ARC=Path(__file__).resolve().parent
REPO=Path('/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl')
DEST=REPO/'dev/evidence/perf3-pipeline-2026-10-23-1200s'
report=tomllib.loads((ARC/'full2/pipeline.toml').read_text())
audit=json.loads((ARC/'independent-audit.json').read_text())
assert report['status']=='passed_complete_pipeline'
assert audit['status']=='passed_independent_audit' and audit['frames']==78
assert audit['cumulative_child_seconds']<=1200
DEST.mkdir(exist_ok=False)
for name in ('full','render-cache-probe','full2'):
    target=DEST/name
    target.mkdir()
    for source in (ARC/name).iterdir():
        if source.is_file() and (source.suffix in ('.json','.toml','.png') or source.name=='process.log'):
            shutil.copy2(source,target/source.name)
for name in ('environment-reuse.json','source-comparison.json','independent-audit.json',
             'summary.json','summary.md','render-cache-source-provenance.md','render-cache-review.md',
             'audit-pipeline.py','summarize-pipeline.py'):
    shutil.copy2(ARC/name,DEST/name)
shutil.copy2(ARC/'investigate-result.json',DEST/'kaimon-environment.json')
drivers=DEST/'drivers'
drivers.mkdir()
for name in ('driver.jl','render-cache-probe.jl','manage-run.py','curate-evidence.py'):
    shutil.copy2(ARC/name,drivers/name)
budget={
    'authorization_seconds':1200,
    'actual_cumulative_seconds':audit['cumulative_child_seconds'],
    'children':audit['external_process_receipts'],
    'scope':'External child start to termination, including imports, validation diagnostics and teardown; controller startup, editing and offline artifact analysis excluded.',
    'final_launch_cap_seconds':report['hard_validation_budget_seconds'],
    'final_status':report['status'],
    'all_children_terminated':all(not r['running'] for r in audit['external_process_receipts']),
}
(DEST/'budget.json').write_text(json.dumps(budget,indent=2)+'\n')
print(DEST)
