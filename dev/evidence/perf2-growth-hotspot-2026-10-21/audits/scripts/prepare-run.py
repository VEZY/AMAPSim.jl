from pathlib import Path
import argparse,json,hashlib
p=argparse.ArgumentParser();p.add_argument('name');p.add_argument('--driver',required=True);p.add_argument('--seconds',type=int,default=360);p.add_argument('--mode',choices=['optimized','tests','unoptimized'],default='optimized');p.add_argument('--trace',action='store_true');p.add_argument('--profile',choices=['rauh','merisier']);a=p.parse_args()
arc=Path(__file__).parent;folder=arc/a.name;folder.mkdir(exist_ok=True);repo=Path('/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl');driver=Path(a.driver).resolve();prefix='amapsim_gh_'+a.name.replace('-','_');log=folder/'process.log';q=lambda x:json.dumps(str(x))
flags=['--startup-file=no','--threads=1','--gcthreads=1','--compile=min' if a.mode=='tests' else '--compile=yes','-O2' if a.mode=='optimized' else '-O0','--project='+str(repo/'test'),str(driver)]
if a.mode=='unoptimized': flags[-1:-1]=['--inline=no']
if a.trace: flags[-1:-1]=['--trace-compile='+str(folder/'compile.trace'),'--trace-compile-timing']
env={} if a.profile is None else {'AMAPSIM_PERF2_PROFILE':a.profile,'AMAPSIM_PERF2_OUTPUT_DIR':str(folder)}
command=f'Cmd(vcat(Base.julia_cmd().exec,{json.dumps(flags)}))'
env['AMAPSIM_MICRO_OUTPUT_DIR']=str(folder)
if env: command='addenv('+command+','+','.join(json.dumps(k)+'=>'+json.dumps(v) for k,v in env.items())+')'
e=(f'global {prefix}_log=open({q(log)},"w"); global {prefix}_proc=run(pipeline({command};stdout={prefix}_log,stderr={prefix}_log);wait=false); global {prefix}_timeout=false; global {prefix}_hard_timer=nothing; global {prefix}_timer=Timer({a.seconds}) do _; if process_running({prefix}_proc); global {prefix}_timeout=true; kill({prefix}_proc); global {prefix}_hard_timer=Timer(5) do _; process_running({prefix}_proc) && kill({prefix}_proc,9); end; end; end; (julia=string(VERSION),source=pathof(AMAPSim),parent_pid=getpid(),child_pid=getpid({prefix}_proc),running=process_running({prefix}_proc),deadline_seconds={a.seconds})')
status=f'(running=process_running({prefix}_proc),exitcode={prefix}_proc.exitcode,termsignal={prefix}_proc.termsignal,timed_out={prefix}_timeout)'
for name,code in [('launch',e),('status',status),('close',f'process_running({prefix}_proc) && error("child still running"); close({prefix}_timer); {prefix}_hard_timer === nothing || close({prefix}_hard_timer); close({prefix}_log); '+status)]:
 (folder/(name+'-args.json')).write_text(json.dumps(dict(ses='df741517',e=code,q=False,max_output=1500)))
paths=[p for p in repo.rglob('*') if p.is_file() and (str(p.relative_to(repo)).startswith(('src/','benchmark/')) or (str(p.relative_to(repo)).startswith('test/') and p.suffix=='.jl') or str(p.relative_to(repo)) in ('dev/deterministic_replay.jl','test/test-deterministic-replay.jl','reference/legacy/cases/replay_microplant_survival.fpa') or p.name in ('Project.toml','Manifest.toml')) and '.git' not in p.parts]
hashes={str(p.relative_to(repo)):hashlib.sha256(p.read_bytes()).hexdigest() for p in paths}
(folder/'source-before.json').write_text(json.dumps({'driver':str(driver),'driver_sha256':hashlib.sha256(driver.read_bytes()).hexdigest(),'flags':flags,'sha256':hashes},indent=2)+'\n')
print(folder/'launch-args.json')
