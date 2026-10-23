from pathlib import Path
import hashlib,json,shutil,subprocess
arc=Path(__file__).resolve().parent
repo=Path("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl")
out=repo/"dev/evidence/perf3-persistent-2026-10-23"
out.mkdir(parents=True,exist_ok=True)
artifacts=[]
def copy(source,target):
    source=Path(source);path=out/target;path.parent.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(source,path)
    artifacts.append(dict(source=str(source),target=str(target),sha256=hashlib.sha256(path.read_bytes()).hexdigest()))
for name in ("audit-persistent.py","collect-evidence.py","manage-run.py","persistent-gate.jl","rauh-driver.jl","merisier-driver.jl","validation-plan.md"):
    copy(arc/name,Path("drivers")/name)
for name in ("audit.json","summary.md","kaimon-environment.json","environment-provenance.json","production-before.json","production-after.json"):
    copy(arc/name,Path("audits")/name)
for name in ("Project.toml","Manifest.toml"):
    copy(arc/"environment"/name,Path("environment")/name)
for launch in sorted(arc.glob("*/launch-args.json")):
    folder=launch.parent
    if not (folder/"close-result.json").is_file():raise RuntimeError("unclosed Julia child: "+str(folder))
    for source in sorted(folder.iterdir()):
        if source.is_file() and source.suffix in (".json",".toml",".jl",".log"):
            copy(source,Path("runs")/folder.name/source.name)
prototype=repo/"benchmark/persistent_geometry_view.jl"
provenance=dict(production_source_commit=subprocess.check_output(["git","rev-parse","HEAD"],cwd=repo,text=True).strip(),
    branch=subprocess.check_output(["git","branch","--show-current"],cwd=repo,text=True).strip(),
    prototype_source="benchmark/persistent_geometry_view.jl",prototype_sha256=hashlib.sha256(prototype.read_bytes()).hexdigest(),
    raw_archive=str(arc),audit="audits/audit.json",artifacts=artifacts)
(out/"provenance.json").write_text(json.dumps(provenance,indent=2)+"\n")
print(out)
