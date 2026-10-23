from pathlib import Path
import argparse,json,hashlib
p=argparse.ArgumentParser();p.add_argument('name');p.add_argument('--driver',required=True);p.add_argument('--project',required=True);p.add_argument('--seconds',type=int,default=300);p.add_argument('--optimized',action='store_true');p.add_argument('--guard',action='append',default=[]);p.add_argument('--session',required=True);p.add_argument('--baseline');a=p.parse_args()
arc=Path(__file__).parent;folder=arc/a.name;folder.mkdir(exist_ok=False);prefix='perf3incremental_'+a.name.replace('-','_');driver=Path(a.driver).resolve()
flags=['--startup-file=no','--threads=1','--gcthreads=1','--compile=yes','-O2' if a.optimized else '-O0','--project='+a.project]
if not a.optimized:flags+=['--inline=no']
flags+=[str(driver)]
extra = ',\"AMAPSIM_LATENCY_LABEL\"=>'+json.dumps(a.name) + (',\"AMAPSIM_LATENCY_BASELINE\"=>'+json.dumps(a.baseline) if a.baseline else '')
cmd='addenv(Cmd(vcat(Base.julia_cmd().exec,'+json.dumps(flags)+')),"AMAPSIM_UPSTREAM_OUTPUT_DIR"=>'+json.dumps(str(folder))+',"AMAPSIM_PERF3_OUTPUT_DIR"=>'+json.dumps(str(folder))+',"AMAPSIM_RETRY_HARD_SECONDS"=>'+json.dumps(str(a.seconds))+extra+')'
status=f'(elapsed_seconds=((iszero({prefix}_finished_ns[]) ? time_ns() : {prefix}_finished_ns[])-{prefix}_started_ns)/1e9,running=process_running({prefix}_proc),exitcode={prefix}_proc.exitcode,termsignal={prefix}_proc.termsignal,timed_out={prefix}_timeout)'
launch=f'global {prefix}_started_ns=time_ns();global {prefix}_log=open({json.dumps(str(folder/"process.log"))},"w");global {prefix}_proc=run(pipeline({cmd};stdout={prefix}_log,stderr={prefix}_log);wait=false);global {prefix}_finished_ns=Ref(UInt64(0));global {prefix}_watcher=@async begin;wait({prefix}_proc);{prefix}_finished_ns[]=time_ns();end;global {prefix}_timeout=false;global {prefix}_hard_timer=nothing;global {prefix}_timer=Timer({max(0.1,a.seconds-2)}) do _;if process_running({prefix}_proc);global {prefix}_timeout=true;kill({prefix}_proc,9);end;end;(parent_pid=getpid(),child_pid=getpid({prefix}_proc),running=process_running({prefix}_proc),deadline_seconds={a.seconds})'
for name,code in [('launch',launch),('status',status),('close',f'process_running({prefix}_proc)&&error("still running");close({prefix}_timer);{prefix}_hard_timer===nothing||close({prefix}_hard_timer);close({prefix}_log);'+status)]:
 (folder/(name+'-args.json')).write_text(json.dumps(dict(ses=a.session,e=code,q=False,max_output=1200)))
sha=lambda q:hashlib.sha256(q.read_bytes()).hexdigest()
paths=[]
for root in map(Path,a.guard):
 paths.extend(q for q in root.rglob('*') if q.is_file() and (q.suffix=='.jl' or q.name in ('Project.toml','Manifest.toml') or '/test/files/' in str(q) or '/test/references/' in str(q)) and '.git' not in q.parts and 'node_modules' not in q.parts and 'dev/evidence/' not in str(q))
(folder/'source-before.json').write_text(json.dumps(dict(driver=str(driver),driver_sha256=sha(driver),flags=flags,guard_sha256={str(q):sha(q) for q in paths}),indent=2)+'\n')
print(folder)
