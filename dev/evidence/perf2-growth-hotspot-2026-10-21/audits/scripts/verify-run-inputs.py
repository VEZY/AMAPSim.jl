from pathlib import Path
import json,hashlib,argparse
p=argparse.ArgumentParser();p.add_argument('name');a=p.parse_args();arc=Path(__file__).parent;repo=Path('/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl');folder=arc/a.name
snap=json.loads((folder/'source-before.json').read_text());bad=[key for key,wanted in snap['sha256'].items() if hashlib.sha256((repo/key).read_bytes()).hexdigest()!=wanted];assert not bad,bad
assert hashlib.sha256(Path(snap['driver']).read_bytes()).hexdigest()==snap['driver_sha256']
(folder/'source-unchanged.json').write_text(json.dumps({'status':'unchanged','file_count':len(snap['sha256']),'driver_unchanged':True,'before_sha256':hashlib.sha256((folder/'source-before.json').read_bytes()).hexdigest()},indent=2)+'\n');print(a.name,'inputs unchanged')
