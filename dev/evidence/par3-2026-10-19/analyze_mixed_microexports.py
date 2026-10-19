#!/usr/bin/env python3
"""Verify and summarize the prospectively frozen mixed-preformation captures."""
from __future__ import annotations
import argparse, hashlib, importlib.util, json, sys
from pathlib import Path
sys.dont_write_bytecode=True

def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def load_module(name,p):
    s=importlib.util.spec_from_file_location(name,p);m=importlib.util.module_from_spec(s);s.loader.exec_module(m);return m

def main():
    p=argparse.ArgumentParser();p.add_argument('repo',type=Path);p.add_argument('root',type=Path);p.add_argument('output',type=Path);a=p.parse_args()
    repo=a.repo.resolve(strict=True);root=a.root.resolve(strict=True);out=a.output.resolve(strict=False)
    if out.exists():raise ValueError('refusing to overwrite report')
    context=json.loads((root/'execution-freeze.json').read_text());matrix=json.loads((root/'case-matrix.json').read_text());preparation=json.loads((root/'preparation.json').read_text())
    assert sha(repo/context['protocol_repo_path'])==context['protocol_sha256']
    assert sha(repo/context['input_repo_path'])==context['input_sha256']==matrix['input_sha256']
    assert sha(root/'case-matrix.json')==context['case_matrix_sha256']
    assert sha(root/'preparation.json')==matrix['preparation_sha256']
    parser=load_module('micro_contract_parser',root.parent/'analyze_microexports.py')
    canon=load_module('timestamp_only_mtg',repo/'reference/legacy/docker/canonicalize_mtg.py')
    cases=[]
    for c in matrix['cases']:
        assert sha(root/c['case_definition_path'])==c['case_definition_sha256']
        observations=[];canonical_hashes=[];runs=[];successes=[]
        for number in (1,2):
            run=root/'outputs'/c['case_name']/f'run-{number}';manifest=run/'manifest.json';m=json.loads(manifest.read_text());status=int((run/'harness_exit_status.txt').read_text())
            assert m['binary']['gaspp']['sha256']==preparation['reference_binary_sha256']
            assert m['container']['docker']['image_id']==preparation['reference_image_id']
            assert m['case']['definition_sha256']==c['case_definition_sha256']
            assert m['case']['age']==c['stage'] and m['case']['seed']==c['seed']
            assert len(m['staged_inputs'])==1 and m['staged_inputs'][0]['sha256']==context['input_sha256']
            mounts={x['mount_point']:x['mount_options'] for x in m['container']['security_runtime']['selected_mounts']}
            assert all('ro' in mounts[x] for x in ('/','/amapstudio','/amapstudio-source'))
            success=m['classification']=='success_with_validated_status_1' and m['execution']['raw_exit_status']==1 and status==0 and m['validation']['all_passed']
            assert len(m['raw_outputs'])==1;record=m['raw_outputs'][0];rawpath=run/record['path'];assert sha(rawpath)==record['sha256'];raw=rawpath.read_bytes();assert len(raw)==record['size_bytes']
            try: canonical,timestamp=canon.canonicalize_bytes(raw);kind='timestamp_only'
            except canon.CanonicalizationError:
                if success:raise
                canonical,timestamp=raw,None;kind='raw_opaque_incomplete'
            canonical_hash=hashlib.sha256(canonical).hexdigest();canonical_hashes.append(canonical_hash)
            obs=parser.mtg_observation(raw) if success else None;observations.append(obs);successes.append(success)
            runs.append({'run_id':number,'classification':m['classification'],'gaspp_exit_status':m['execution']['raw_exit_status'],'harness_exit_status':status,'manifest_path':str(manifest.relative_to(root)),'manifest_sha256':sha(manifest),'raw_mtg_path':str(rawpath.relative_to(root)),'raw_mtg_sha256':record['sha256'],'raw_mtg_size_bytes':len(raw),'repeatability_kind':kind,'timestamp_only_canonical_sha256':canonical_hash,'excluded_timestamp':timestamp,'readonly_inputs_verified':True})
        assert canonical_hashes[0]==canonical_hashes[1], 'repeat differs beyond allowed timestamp'
        assert observations[0]==observations[1], 'repeat observation differs'
        cases.append({**c,'capture_status':'complete_validated' if all(successes) else 'capture_failed','runs':runs,'repeat_artifact_identical_after_timestamp_only_if_present':True,'observation':observations[0] if all(successes) else None})
    report={'schema_version':1,'analysis_version':1,'protocol_amendment':context,'input_sha256':context['input_sha256'],'reference_binary_sha256':preparation['reference_binary_sha256'],'reference_image_id':preparation['reference_image_id'],'reference_source_revision':'unknown; not claimed identical to instrumented PAR2 source','analysis_script_sha256':sha(Path(__file__)),'parser_sha256':sha(root.parent/'analyze_microexports.py'),'normalization_tool_repo_path':'reference/legacy/docker/canonicalize_mtg.py','normalization_tool_sha256':sha(repo/'reference/legacy/docker/canonicalize_mtg.py'),'run_count':len(cases)*2,'validated_run_count':sum(c['capture_status']=='complete_validated' for c in cases)*2,'cases':cases,'limitations':['Authored stochastic diagnostic only; no holdout, distribution equivalence or biological validation.','A seed is an engine-local input and does not establish cross-engine draw identity.','Internal archived test counters are unavailable; report raw exported E, U/C/Z and DEATH separately from Julia/native counters.','The designed preformation law is one guaranteed internode plus Binomial(8,0.5), with nominal nine test positions per GU and maximum four GUs. Report actual export status rather than forcing the expected active label.','No lateral branches are requested, so bearer identity downstream of failed tests remains unobserved.','Only documented line-1 generation timestamp removed in memory for repeatability; failed or uninformative controls retained; raw artifacts untouched.']}
    out.parent.mkdir(parents=True,exist_ok=True);out.write_text(json.dumps(report,sort_keys=True,indent=2)+'\n');print(json.dumps({'report':str(out),'sha256':sha(out),'validated_runs':report['validated_run_count'],'runs':report['run_count']},sort_keys=True))
if __name__=='__main__':main()
