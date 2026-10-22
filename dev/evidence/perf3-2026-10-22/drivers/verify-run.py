from pathlib import Path
import json,hashlib,argparse
p=argparse.ArgumentParser();p.add_argument('name');a=p.parse_args()
arc=Path(__file__).parent;repo=Path('/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl');folder=arc/a.name
d=json.loads((folder/'source-before.json').read_text());sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
changed=[k for k,v in d['sha256'].items() if sha(repo/k)!=v];assert not changed,changed
assert sha(Path(d['driver']))==d['driver_sha256']
for path,digest in d.get('external_helper_sha256',{}).items():assert sha(Path(path))==digest
(folder/'source-unchanged.json').write_text(json.dumps({'status':'unchanged','input_count':len(d['sha256']),'driver_unchanged':True,'external_helpers_unchanged':True,'before_sha256':sha(folder/'source-before.json')},indent=2)+'\n')
print(a.name,'all pinned inputs unchanged')
