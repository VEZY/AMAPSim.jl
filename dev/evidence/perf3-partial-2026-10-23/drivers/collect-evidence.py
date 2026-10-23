from pathlib import Path
import hashlib, json, shutil, subprocess, gzip
arc=Path(__file__).resolve().parent
repo=Path("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl")
pg=Path("/Users/rvezy/Documents/dev/AMAPSim/PlantGeom-incremental")
out=repo/"dev/evidence/perf3-partial-2026-10-23"
out.mkdir(parents=True,exist_ok=True)
manifest=[]
def copy(source,relative):
    source=Path(source);target=out/relative;target.parent.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(source,target)
    manifest.append(dict(source=str(source),target=str(relative),sha256=hashlib.sha256(target.read_bytes()).hexdigest()))
for name in ("comparison.jl","benchmark-driver.jl","benchmark-driver-final.jl","focused-tests.jl","plantgeom-regression.jl","compatibility-tests.jl","manage-run.py","audit-comparison.py","collect-evidence.py","validation-plan.md","readme-data.py"):
    copy(arc/name,Path("drivers")/name)
for name in ("kaimon-environment.json","environment-rebase.json","audit-initial.json","summary-initial.md","audit-final.json","summary-final.md"):
    copy(arc/name,Path("audits")/name)
for source in sorted((arc/"environment").glob("*.toml")):
    copy(source,Path("environment")/source.name)
for launch in sorted(arc.glob("*/launch-args.json")):
    folder=launch.parent
    if not (folder/"close-result.json").is_file():raise RuntimeError(f"unclosed Julia child: {folder}")
    for source in sorted(folder.iterdir()):
        if source.is_file() and (source.suffix in (".json",".toml",".jl",".log") or source.name.endswith(".partial")):
            copy(source,Path("runs")/folder.name/source.name)
def git(root,*args):return subprocess.check_output(["git",*args],cwd=root,text=True)
patch=out/"plantgeom-changes.patch.gz"
patch.write_bytes(gzip.compress(git(pg,"diff","5a3d5b0..HEAD").encode(),mtime=0))
manifest.append(dict(source="git diff 5a3d5b0..HEAD",target=patch.name,
                     sha256=hashlib.sha256(patch.read_bytes()).hexdigest()))
provenance=dict(amapsim_source_commit=git(repo,"rev-parse","HEAD").strip(),amapsim_branch=git(repo,"branch","--show-current").strip(),plantgeom_base="5a3d5b06503c51f1b77ec5b90fd9fb4e15e15be8",plantgeom_final_commit=git(pg,"rev-parse","HEAD").strip(),plantgeom_branch=git(pg,"branch","--show-current").strip(),plantgeom_main_untouched=(git(Path("/Users/rvezy/Documents/dev/PlantGeom"),"rev-parse","HEAD").strip()=="2933d88b3acb2261f9591d4257b0024434095ea0" and git(Path("/Users/rvezy/Documents/dev/PlantGeom"),"status","--porcelain")==""),initial_plantgeom_prototype_commit="c6812f106d66107108f30cc15b771043707427de",initial_accepted_audit="audits/audit-initial.json",final_audit="audits/audit-final.json",raw_archive=str(arc),artifacts=manifest)
(out/"provenance.json").write_text(json.dumps(provenance,indent=2)+"\n")
print(out)
