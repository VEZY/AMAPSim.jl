from pathlib import Path
import json,argparse,hashlib
p=argparse.ArgumentParser();p.add_argument('name');p.add_argument('--driver',required=True);p.add_argument('--seconds',type=int,default=600);p.add_argument('--optimized',action='store_true');p.add_argument('--project');a=p.parse_args()
arc=Path(__file__).parent;repo=Path('/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl');folder=arc/a.name;folder.mkdir(exist_ok=False);prefix='perf3geom_'+a.name.replace('-','_');driver=Path(a.driver).resolve()
flags=['--startup-file=no','--threads=1','--gcthreads=1','--compile=yes','-O2' if a.optimized else '-O0','--project='+str(Path(a.project).resolve() if a.project else repo/'examples/interactive_growth'),str(driver)]
if not a.optimized:flags.insert(-1,'--inline=no')
command='addenv(Cmd(vcat(Base.julia_cmd().exec,'+json.dumps(flags)+')),"AMAPSIM_PERF3_OUTPUT_DIR"=>'+json.dumps(str(folder))+')'
status=f'(running=process_running({prefix}_proc),exitcode={prefix}_proc.exitcode,termsignal={prefix}_proc.termsignal,timed_out={prefix}_timeout)'
launch=f'global {prefix}_log=open({json.dumps(str(folder/"process.log"))},"w");global {prefix}_proc=run(pipeline({command};stdout={prefix}_log,stderr={prefix}_log);wait=false);global {prefix}_timeout=false;global {prefix}_hard_timer=nothing;global {prefix}_timer=Timer({a.seconds}) do _;if process_running({prefix}_proc);global {prefix}_timeout=true;kill({prefix}_proc);global {prefix}_hard_timer=Timer(5) do _;process_running({prefix}_proc)&&kill({prefix}_proc,9);end;end;end;(parent_pid=getpid(),child_pid=getpid({prefix}_proc),running=process_running({prefix}_proc),deadline_seconds={a.seconds})'
for name,code in [('launch',launch),('status',status),('close',f'process_running({prefix}_proc)&&error("still running");close({prefix}_timer);{prefix}_hard_timer===nothing||close({prefix}_hard_timer);close({prefix}_log);'+status)]:
 (folder/(name+'-args.json')).write_text(json.dumps(dict(ses='df741517',e=code,q=False,max_output=1000)))
paths=[p for p in repo.rglob('*') if p.is_file() and (str(p.relative_to(repo)).startswith(('src/','benchmark/')) or str(p.relative_to(repo)) in ('examples/interactive_growth/engine.jl','examples/interactive_growth/test_controller.jl','examples/interactive_growth/viewer.jl','examples/interactive_growth/measure.jl') or p.name in ('Project.toml','Manifest.toml','Manifest-v1.13.toml')) and '.git' not in p.parts]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
(folder/'source-before.json').write_text(json.dumps({'driver':str(driver),'driver_sha256':sha(driver),'external_helper_sha256':{str(arc/'ui-validation.jl'):sha(arc/'ui-validation.jl')} if (arc/'ui-validation.jl').exists() else {},'flags':flags,'sha256':{str(p.relative_to(repo)):sha(p) for p in paths}},indent=2)+'\n')
print(folder)
