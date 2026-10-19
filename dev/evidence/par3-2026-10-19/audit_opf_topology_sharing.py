#!/usr/bin/env python3
"""Compare raw OPF topology identifiers between separately retained captures."""
from __future__ import annotations
import argparse,collections,hashlib,json
from pathlib import Path
import xml.etree.ElementTree as ET

def artifact(path):return {'filename':path.name,'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'size_bytes':path.stat().st_size}
def groups(path):
    root=ET.parse(path).getroot();local=lambda e:e.tag.split('}')[-1].lower();groups=collections.defaultdict(list)
    for branch in root.iter():
        if local(branch)!='branch' or branch.attrib.get('scale')!='2':continue
        ids=[(c.text or '').strip() for c in branch if local(c)=='topoid']
        if len(ids)!=1 or not ids[0]:raise ValueError('scale2 branch must expose one own nonempty topoId')
        groups[branch.attrib.get('class','').strip()].append(ids[0])
    result={}
    for name,ids in sorted(groups.items()):
        counts=collections.Counter(ids);multiplicities=collections.Counter(counts.values())
        result[name]={'scale2_branch_count':len(ids),'distinct_topoId_count':len(counts),'topoId_multiplicity_histogram':{str(k):v for k,v in sorted(multiplicities.items())},'maximum_topoId_multiplicity':max(counts.values())}
    return result

def main():
    p=argparse.ArgumentParser();p.add_argument('default_opf',type=Path);p.add_argument('unsimplified_opf',type=Path);p.add_argument('output',type=Path);a=p.parse_args()
    if a.output.exists():raise ValueError('refusing to overwrite sharing report')
    report={'schema_version':1,'analysis_script':artifact(Path(__file__)),'raw_columns':['branch/@scale','branch/@class','branch/topoId'],'default':{'source':artifact(a.default_opf),'classes':groups(a.default_opf)},'explicit_unsimplified':{'source':artifact(a.unsimplified_opf),'classes':groups(a.unsimplified_opf)},'limits':['Read-only observation of emitted OPF IDs; no source-to-archived-binary revision identity asserted.','The default invocation omitted -S/-s; its numeric setting is not inferred from source defaults. The new invocation is separately authenticated as -S0 -s0.','Differences between cohort counts are diagnostic at one fixed seed, not distribution equivalence or same-seed draw correspondence.']}
    a.output.parent.mkdir(parents=True,exist_ok=True);a.output.write_text(json.dumps(report,sort_keys=True,indent=2)+'\n');print(json.dumps({'report':str(a.output),'sha256':artifact(a.output)['sha256']},sort_keys=True))
if __name__=='__main__':main()
