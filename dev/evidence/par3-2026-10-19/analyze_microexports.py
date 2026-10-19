#!/usr/bin/env python3
"""Derive a compact report from preserved archived-binary MTG microexports.

Only the documented first timestamp line is removed for repeat comparisons.
Input provenance and raw hashes are verified; failed captures retain partial-file
hashes but never receive successful zero-count or state observations.
"""
from __future__ import annotations
import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import re

VERSION = 1
CODE = re.compile(r"[\^/+<]*([A-Za-z$]+)([0-9]+)")

def sha(data):
    return hashlib.sha256(data).hexdigest()

def file_sha(p):
    return sha(p.read_bytes())

def mtg_observation(raw):
    lines=raw.decode('latin1').splitlines()
    headers=[i for i,line in enumerate(lines) if line.startswith('ENTITY-CODE')]
    if len(headers)!=1:
        return None
    i=headers[0];header=lines[i].split('\t');start=header.index('XX')
    counts={s:0 for s in ('P','B','U','C','Z','T','E')}
    axes=[];axis_by_order={};axis_e={};child_counts={};rows=[]
    for line in lines[i+1:]:
        if not line.strip() or line.lstrip().startswith('#'):continue
        fields=line.split('\t');codes=[(j,v.strip()) for j,v in enumerate(fields[:start]) if v.strip()]
        if len(codes)!=1:raise ValueError('body row must have exactly one entity code')
        order,code=codes[0];m=CODE.fullmatch(code)
        if m is None:raise ValueError(f'invalid entity code {code!r}')
        symbol=m[1];counts[symbol]=counts.get(symbol,0)+1
        row={'code':code,'code_column_zero_based':order}
        if symbol=='B':
            death=fields[header.index('DEATH')] if len(fields)>header.index('DEATH') else ''
            if order==0: path=[];bearer=None
            else:
                parent=axis_by_order[order-1];bearer=axis_e[tuple(parent)]
                key=(tuple(parent),bearer);child_counts[key]=child_counts.get(key,0)+1
                path=parent+[bearer,child_counts[key]]
            axis_by_order[order]=path
            axis_e[tuple(path)]=0
            for deeper in tuple(axis_by_order):
                if deeper>order:del axis_by_order[deeper]
            axes.append({'source_code':code,'axis_path':path,'raw_DEATH':death,'bearer_preceding_E_ordinal':bearer})
            row['raw_DEATH']=death
        elif symbol=='E':axis_e[tuple(axis_by_order[order])]+=1
        rows.append(row)
    if counts['P']!=1 or counts['B']<1:
        raise ValueError('successful nonempty control must have one P and at least one B')
    return {'raw_symbol_counts':counts,'axes':axes,'entity_code_rows':rows}

def main():
    p=argparse.ArgumentParser();p.add_argument('repo',type=Path);p.add_argument('capture_root',type=Path);p.add_argument('output',type=Path);a=p.parse_args()
    repo=a.repo.resolve(strict=True);root=a.capture_root.resolve(strict=True);out=a.output.resolve(strict=False)
    if out.exists():raise ValueError('refusing to overwrite derived report')
    prep=json.loads((root/'preparation.json').read_text())
    assert file_sha(repo/prep['protocol_repo_path'])==prep['protocol_sha256']
    spec=importlib.util.spec_from_file_location('canonicalize_mtg',repo/'reference/legacy/docker/canonicalize_mtg.py');canon=importlib.util.module_from_spec(spec);spec.loader.exec_module(canon)
    controls=[]
    for c in prep['controls']:
        assert file_sha(repo/c['input_repo_path'])==c['input_sha256']
        assert file_sha(root/c['case_definition_path'])==c['case_definition_sha256']
        row={k:c[k] for k in ('case_name','input_origin','input_repo_path','input_sha256','stage','seed','purpose','case_definition_path','case_definition_sha256')};runs=[]
        normalized=[];observations=[];all_success=True
        for number in (1,2):
            run=root/'outputs'/c['case_name']/f'run-{number}';manifest=run/'manifest.json';m=json.loads(manifest.read_text())
            assert m['binary']['gaspp']['sha256']==prep['gaspp_sha256']
            assert m['container']['docker']['image_id']==prep['image_id']
            assert m['case']['definition_sha256']==c['case_definition_sha256']
            assert m['case']['age']==c['stage'] and m['case']['seed']==c['seed']
            assert m['staged_inputs']==[dict(m['staged_inputs'][0])] and len(m['staged_inputs'])==1
            assert m['staged_inputs'][0]['sha256']==c['input_sha256']
            assert m['staged_inputs'][0]['path']=='input.fpa'
            mounts={x['mount_point']:x['mount_options'] for x in m['container']['security_runtime']['selected_mounts']}
            assert all('ro' in mounts[x] for x in ('/','/amapstudio','/amapstudio-source'))
            success=m['classification']=='success_with_validated_status_1' and m['execution']['raw_exit_status']==1 and (run/'harness_exit_status.txt').read_text().strip()=='0' and m['validation']['all_passed']
            all_success &= success
            assert len(m['raw_outputs'])==1 and m['raw_outputs'][0]['path'].endswith('.mtg')
            record=m['raw_outputs'][0];rawpath=run/record['path'];raw=rawpath.read_bytes()
            assert file_sha(rawpath)==record['sha256'] and len(raw)==record['size_bytes']
            try:
                canonical,timestamp=canon.canonicalize_bytes(raw)
                repeatability_kind='timestamp_only'
            except canon.CanonicalizationError:
                if success:raise
                canonical,timestamp=raw,None
                repeatability_kind='raw_opaque_incomplete'
            obs=mtg_observation(raw) if success else None
            normalized.append(sha(canonical));observations.append(obs)
            runs.append({'run_id':number,'classification':m['classification'],'gaspp_exit_status':m['execution']['raw_exit_status'],'harness_exit_status':int((run/'harness_exit_status.txt').read_text()),'manifest_path':str(manifest.relative_to(root)),'manifest_sha256':file_sha(manifest),'raw_mtg_path':str(rawpath.relative_to(root)),'raw_mtg_sha256':record['sha256'],'raw_mtg_size_bytes':len(raw),'timestamp_only_canonical_sha256':sha(canonical),'excluded_timestamp':timestamp,'repeatability_kind':repeatability_kind,'raw_has_entity_code_header':any(line.startswith(b'ENTITY-CODE') for line in raw.splitlines()),'readonly_inputs_verified':True})
        assert normalized[0]==normalized[1], 'non-timestamp repeat difference'
        assert observations[0]==observations[1], 'observation repeat difference'
        row.update({'runs':runs,'repeat_artifact_identical_after_timestamp_only_if_present':True,'capture_status':'complete_validated' if all_success else 'failed_both_repeats','observation':observations[0] if all_success else None})
        fixture=repo/c['input_repo_path'];source_capture=fixture.parent/'run-1.jsonl'
        if c['stage']==c['fixture_stage']:
            source_rows=[json.loads(line) for line in source_capture.read_text().splitlines()]
            source_axes=[x for x in source_rows if x['record_kind']=='axis_snapshot']
            row['separate_PAR2_source_oracle_context']={'engine':'independent_instrumented_source_not_archived_binary','input_sha256':c['input_sha256'],'raw_repo_path':str(source_capture.relative_to(repo)),'raw_sha256':file_sha(source_capture),'axes':[{'axis_id':x['axis_id'],'parent_axis_id':x['parent_axis_id'],'realized_count':x['realized_count'],'test_count':x['test_count'],'nature':x['nature']} for x in source_axes]}
        controls.append(row)
    report={'schema_version':1,'analysis_version':VERSION,'protocol_id':prep['protocol_id'],'protocol_repo_path':prep['protocol_repo_path'],'protocol_sha256':prep['protocol_sha256'],'protocol_freeze_commit':prep['protocol_freeze_commit'],'reference_binary_sha256':prep['gaspp_sha256'],'reference_image_id':prep['image_id'],'reference_source_revision':'unknown; separate from PAR2 source build','preparation_sha256':file_sha(root/'preparation.json'),'analysis_script_sha256':file_sha(Path(__file__)),'normalization_tool_repo_path':'reference/legacy/docker/canonicalize_mtg.py','normalization_tool_sha256':file_sha(repo/'reference/legacy/docker/canonicalize_mtg.py'),'normalization_scope':'Exclude exactly the documented line-1 MTG timestamp; raw files untouched; hashes of incomplete failed artifacts remain diagnostic only.','run_count':20,'validated_run_count':sum(x['capture_status']=='complete_validated' for x in controls)*2,'failed_run_count':sum(x['capture_status']=='failed_both_repeats' for x in controls)*2,'controls':controls,'limitations':prep['unavailable_controls']+['Archived engine has no internal test counter observation. PAR2 test/realized counts are separate source-engine context, not claimed archived hidden state.','All-failed and fully pruned exports crash before a body: their zero symbols must not be reported as validated zero topology.','The archive emits DEATH=1 after both authored normal termination and mortality; this field alone does not distinguish those causes in these controls.','Raw U/C/Z levels can be suppressed when decomposition is unique: absence of a raw class is not proof of absent biological hierarchy.','No distribution equivalence, geometry validation, biological calibration, cross-engine seed identity, or source-to-binary identity is inferred.']}
    out.parent.mkdir(parents=True,exist_ok=True);out.write_text(json.dumps(report,sort_keys=True,indent=2)+'\n')
    print(json.dumps({'report':str(out),'sha256':file_sha(out),'validated_runs':report['validated_run_count'],'failed_runs':report['failed_run_count']},sort_keys=True))
if __name__=='__main__':main()
