"""Bounded host watchdog for this task's already-open Kaimon session.
No Julia process is started here: the existing process is evaluated through MCP.
Only that verified task process is terminated if its remaining deadline expires.
"""
from pathlib import Path
import json,subprocess,sys,time,os,signal,hashlib,tomllib
arc=Path(__file__).resolve().parent
folder=arc/'session-final'
folder.mkdir(exist_ok=False)
repo=Path('/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl')
watched=[]
for root in [repo,Path('/Users/rvezy/.julia/packages/GLMakie/r7t5p'),Path('/Users/rvezy/.julia/packages/Makie/dVJIx'),Path('/Users/rvezy/.julia/packages/PlantGeom/k5Lv8'),Path('/Users/rvezy/.julia/packages/PlantSimEngine/4MrLz'),Path('/Users/rvezy/.julia/packages/MultiScaleTreeGraph/kbBTp')]:
 watched.extend(p for p in root.rglob('*') if p.is_file() and 'dev/evidence' not in str(p) and '.git' not in p.parts and (p.suffix=='.jl' or p.name in ('Project.toml','Manifest.toml')))
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
source=arc/'session-driver.jl'
(folder/'source-before.json').write_text(json.dumps({'driver':str(source),'driver_sha256':sha(source),'session':'df741517','parent_pid':79815,'hard_seconds':249,'guard_sha256':{str(p):sha(p) for p in watched}},indent=2)+'\n')
code=f'global perf3_pipeline_task=@async Base.include(Main,{json.dumps(str(source))});(pid=getpid(),thread=Threads.threadid(),started=true)'
(folder/'launch-args.json').write_text(json.dumps({'ses':'df741517','e':code,'q':False,'mt':True,'max_output':1000}))
started=time.monotonic()
launch=subprocess.Popen([sys.executable,'/private/tmp/amapsim_replay_kaimon_rpc.py','tools/call','--tool','ex','--args-file',str(folder/'launch-args.json'),'--save',str(folder/'launch-result.json'),'--limit','1200','--timeout','280'],stdout=(folder/'launch-transport.log').open('w'),stderr=subprocess.STDOUT)
print('Existing Kaimon session main-thread validation launched; hard deadline249s',flush=True)
timed_out=False
while not (folder/'completion.toml').exists():
 if time.monotonic()-started>=249:
  timed_out=True
  os.kill(79815,signal.SIGKILL)
  break
 if launch.poll() is not None and launch.returncode != 0:
  raise RuntimeError('Kaimon launch failed; inspect launch-transport.log')
 time.sleep(0.2)
elapsed=time.monotonic()-started
if timed_out:
 result={'status':'timed_out','elapsed_seconds':elapsed,'deadline_seconds':249,'target_pid':79815}
else:
 result={'status':'completed','elapsed_seconds':elapsed,'deadline_seconds':249,'target_pid':79815,'julia_completion':tomllib.loads((folder/'completion.toml').read_text())}
try:launch.wait(timeout=5)
except subprocess.TimeoutExpired:launch.terminate()
(folder/'watchdog-result.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps(result),flush=True)
if timed_out or result['julia_completion']['status']!='passed':sys.exit(1)
