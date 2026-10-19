#!/usr/bin/env python3
"""Authenticate five frozen archived writer controls; never launch a simulator.

Raw classes and rows are observations. Omitted GU/Zone containers are never
reconstructed from OPF. The prospective protocol owns all expected counts.
"""
from __future__ import annotations
import argparse,hashlib,importlib.util,json,sys,tomllib,xml.etree.ElementTree as ET
from pathlib import Path

PACKAGE=Path(__file__).resolve().parents[3]
WORKSPACE=PACKAGE.parent
DOCKER=PACKAGE/'reference/legacy/docker'
sys.path.insert(0,str(DOCKER))
import audit_ensemble_provenance as preflight
import canonicalize_mtg

PIN='8ffce42ecbd219386aabbce9c8c46c313c622914b1189bfcec301f3bcadfe4f6'
DECODER=PACKAGE/'dev/evidence/par3-2026-10-19/global-u-mask-audit.py'
spec=importlib.util.spec_from_file_location('retained_raw_mtg_decoder',DECODER)
decoder=importlib.util.module_from_spec(spec);spec.loader.exec_module(decoder)

def require(value,message):
    if not value:raise ValueError(message)

def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def load(path):return json.loads(path.read_text())
def write(path,value):
    path.parent.mkdir(parents=True,exist_ok=True)
    with path.open('x',encoding='utf-8') as f:json.dump(value,f,sort_keys=True,indent=2);f.write('\n')
def public_path(path):
    path=path.resolve()
    return path.relative_to(WORKSPACE).as_posix() if path.is_relative_to(WORKSPACE) else path.name

def opf_observation(path):
    root=ET.parse(path).getroot();local=lambda e:e.tag.rsplit('}',1)[-1].lower()
    require(local(root)=='opf' and root.attrib.get('version')=='2.0','expected OPF2 document')
    axes=[]
    def own(e):
        for child in e:
            if local(child)=='branch' and child.attrib.get('scale')=='2':continue
            yield child;yield from own(child)
    def visit(e,parent=None):
        current=parent
        if local(e)=='branch' and e.attrib.get('scale')=='2':
            descendants=list(own(e))
            geometry=[node for node in descendants if node.attrib.get('scale')=='7' and any(local(c)=='geometry' for c in node)]
            gus=[node for node in descendants if node.attrib.get('scale')=='3']
            current=dict(axis_ordinal=len(axes)+1,parent_axis_ordinal=None if parent is None else parent['axis_ordinal'],branching_order=0 if parent is None else parent['branching_order']+1,raw_class=e.attrib.get('class'),own_geometry_element_count=len(geometry),own_geometry_indexes=[next(((c.text or '').strip() for c in node if local(c)=='index'),None) for node in geometry],own_GU_records=[dict(raw_tag=local(node),raw_class=node.attrib.get('class'),phyAge=next(((c.text or '').strip() for c in node if local(c)=='phyage'),None)) for node in gus],GU_observation='direct_records' if gus else 'not_exported_no_GU_inference')
            axes.append(current)
        for child in e:visit(child,current)
    visit(root)
    return dict(axes=axes,scope='Own OPF scale7 objects containing geometry are counted literally; scale3 records are literal and never inferred when omitted.')

def check_gate(case,observation,opf):
    axes=observation['axes'];primary=[a for a in axes if a['branching_order']==0];child=[a for a in axes if a['branching_order']==1]
    checks={'raw_counts_match_frozen_prediction':observation['raw_symbol_counts']==case['expected_raw_counts'],'unique_primary_with_own_E1':len(primary)==1 and primary[0]['axis_path']==[] and primary[0]['own_E_count']==1}
    name=case['case_name'];primary=primary[0] if len(primary)==1 else None
    if 'cycles_two_active' in name or 'zones_empty_preformed' in name:
        checks['unique_child_at_primary_E1_with_own_E2']=len(axes)==2 and len(child)==1 and child[0]['axis_path']==[1,1] and child[0]['bearer_preceding_E_ordinal']==1 and child[0]['own_E_count']==2
        if 'cycles_two_active' in name:
            checks['own_C_primary1_child2']=primary is not None and len(primary['own_C_rows'])==1 and len(child)==1 and len(child[0]['own_C_rows'])==2
        else:
            checks['own_Z_primary1_child1']=primary is not None and len(primary['own_Z_rows'])==1 and len(child)==1 and len(child[0]['own_Z_rows'])==1
    else:
        checks['no_exported_child_B_or_E']=len(axes)==1
        if 'nature_two' in name:
            pp=[a for a in opf['axes'] if a['branching_order']==0];cc=[a for a in opf['axes'] if a['branching_order']==1]
            checks['OPF_primary_own_geometry1_child_own_geometry2']=len(opf['axes'])==2 and len(pp)==len(cc)==1 and pp[0]['own_geometry_element_count']==1 and cc[0]['own_geometry_element_count']==2 and cc[0]['parent_axis_ordinal']==pp[0]['axis_ordinal']
    return dict(status='qualified' if all(checks.values()) else 'invalid_or_unqualified',checks=checks,gate=case['validity_and_observation_gate'])

def run(args):
    protocol_path=args.protocol.resolve(strict=True)
    require(sha(protocol_path)==PIN,'protocol differs from prospective pin')
    protocol=tomllib.loads(protocol_path.read_text())
    require(protocol['status']=='frozen_before_capture' and len(protocol['cases'])==5,'wrong frozen cohort')
    require(protocol['topology_simplification']==protocol['geometry_simplification']==0 and protocol['stage']==3 and protocol['seed']==1 and protocol['simulation_repeats']==2,'wrong prospective settings')
    freeze_path=args.capture_root/'execution-freeze.json';freeze=load(freeze_path)
    require(freeze['protocol_sha256']==PIN and freeze['protocol_freeze_commit']=='503fd0d','capture freeze drift')
    protected=freeze['protected_file_sha256']
    require(all(sha(Path(path))==digest for path,digest in protected.items()),'protected input/tool changed before audit')
    tools=[Path(__file__).resolve(),DECODER,DOCKER/'audit_ensemble_provenance.py',DOCKER/'audit_promotion.py',DOCKER/'summarize_mtg.py',DOCKER/'canonicalize_mtg.py',DOCKER/'run_case.py',DOCKER/'run_case.sh']
    tool_guards={str(path):sha(path) for path in tools}
    require(tool_guards[str(DOCKER/'run_case.py')]==protocol['producer_sha256'] and tool_guards[str(DOCKER/'run_case.sh')]==protocol['wrapper_sha256'],'producer/wrapper drift')
    audit_root=args.audit_root.resolve();require(not audit_root.exists(),'audit destination exists')
    require(not audit_root.is_relative_to(args.capture_root.resolve()) and not audit_root.is_relative_to(args.input_root.resolve()),'audit output overlaps captured inputs')
    public_files=[args.evidence_dir/'projection-controls-observations.json',args.evidence_dir/'projection-controls-provenance.json']
    require(not any(p.exists() for p in public_files),'public proof already exists')
    audit_root.mkdir(parents=True)
    records=[];verified={};private_receipts=[]
    for case in protocol['cases']:
        definition_path=protocol_path.parent/case['definition'];definition=tomllib.loads(definition_path.read_text())
        require(sha(definition_path)==case['definition_sha256'] and sha(protocol_path.parent/case['fpa'])==case['fpa_sha256'],'case/FPA drift')
        root=args.capture_root/case['case_name'];manifest_paths=[root/f'run-{n}/manifest.json' for n in (1,2)]
        summaries=[];observations=[];opfs=[];runs=[];canonicals=[]
        raw_guards={str(p):sha(p) for p in root.rglob('*') if p.is_file()}
        for n,path in enumerate(manifest_paths,1):
            manifest=load(path)
            require(manifest['case']['definition_sha256']==case['definition_sha256'] and manifest['case']['case_name']==case['case_name'],'captured case definition differs')
            require(manifest['case']['source_bundle']==definition['source_bundle'] and manifest['case']['output_prefix']==definition['output_prefix'] and manifest['case']['bundle_files']==definition['bundle_files'],'capture source/prefix/selection drift')
            files={Path(r['path']).suffix.lower():path.parent/r['path'] for r in manifest['raw_outputs']}
            summary=preflight.summarize_mtg.summarize_mtg(files['.mtg'],files['.opf'])
            derived=audit_root/'derived'/case['case_name']/f'run-{n}';derived.mkdir(parents=True)
            summary_path=derived/'summary.json';write(summary_path,summary);summaries.append(summary_path)
            canonical=derived/'canonical.mtg';normalization=derived/'normalization.json'
            canonicalize_mtg.canonicalize_file(files['.mtg'],canonical,normalization);canonicals.append(sha(canonical))
            observations.append(decoder.mtg_observation(files['.mtg']));opfs.append(opf_observation(files['.opf']))
            runs.append(dict(repeat=n,manifest=public_path(path),manifest_sha256=sha(path),raw_exit_status=manifest['execution']['raw_exit_status'],harness_exit_status=int((path.parent/'harness_exit_status.txt').read_text()),summary=public_path(summary_path),summary_sha256=sha(summary_path),canonical_mtg_sha256=sha(canonical),raw_mtg_sha256=sha(files['.mtg']),raw_opf_sha256=sha(files['.opf'])))
        inputs=audit_root/'inputs'/case['case_name'];inputs.mkdir(parents=True)
        (inputs/'seed-1.json').write_bytes(summaries[0].read_bytes())
        index=inputs/'index.toml';index.write_text('schema_version = 1\nkind = "legacy"\ncase_name = '+json.dumps(case['case_name'])+'\nfiles = ["seed-1.json"]\n')
        report,samples=preflight.audit_ensemble(index,manifest_paths,args.input_root,parameter_file=definition['fpa'],age=3,fpa_sha256=case['fpa_sha256'],bundle_sha256=case['bundle_sha256'],gaspp_sha256=protocol['reference_binary_sha256'],image_sha256=protocol['reference_image_id'],runtime_sha256=protocol['reference_runtime_sha256'],producer_sha256=protocol['producer_sha256'],output_modes=protocol['output_modes'],runs_per_seed=2,topology_simplification=0,geometry_simplification=0)
        authenticated=audit_root/'authenticated'/case['case_name'];preflight.export_index(report,samples,authenticated)
        require(canonicals[0]==canonicals[1] and observations[0]==observations[1] and opfs[0]==opfs[1],'repeat canonical/structure observations differ')
        comparison=load(root/'comparison.json');require(comparison['compared_file_count']==6 and comparison['content_after_identified_volatile_fields_identical'] is True,'repeat output differs beyond permitted timestamp')
        wrapper=int((args.capture_root/'logs'/f"{case['case_name']}-wrapper-exit-status.txt").read_text())
        checks=check_gate(case,observations[0],opfs[0])
        require(all(sha(Path(path))==digest for path,digest in raw_guards.items()),'captured raw/log/manifest changed during audit')
        verified.update(raw_guards);verified.update(report['verified_file_sha256']);verified.update(report['tool_sha256'])
        private_receipts.append(dict(case_name=case['case_name'],authenticated_index=public_path(authenticated/'index.toml'),authenticated_index_sha256=sha(authenticated/'index.toml'),provenance=public_path(authenticated/'provenance.json'),provenance_sha256=sha(authenticated/'provenance.json')))
        records.append(dict(case_name=case['case_name'],qualification=checks,mtg=observations[0],opf=opfs[0],runs=runs,wrapper_exit_status=wrapper,repeat_raw_non_mtg_outputs_identical=all(r['status']=='identical' for r in comparison['files'] if not r['path'].endswith('.mtg')),permitted_repeat_difference='documented MTG line1 timestamp only'))
    filtered=[next(c for c in records if f'excluded_empty_{word}_gu' in c['case_name']) for word in ['one','two']]
    pair=dict(only_authored_parameter_difference='rtagelim initial physiological age2 maxGU1 versus2; FPA physical line13',both_primary_only_E1=all(len(c['mtg']['axes'])==1 and c['mtg']['axes'][0]['own_E_count']==1 for c in filtered),primary_own_E_rows_identical=filtered[0]['mtg']['axes'][0]['own_E_rows']==filtered[1]['mtg']['axes'][0]['own_E_rows'],U_declared=[any(r['symbol']=='U' for r in c['mtg']['declared_classes']) for c in filtered],primary_own_U_rows=[len(c['mtg']['axes'][0]['own_U_rows']) for c in filtered],interpretation='Matched authored-cap contrast observed on exported primary; hidden child GU records remain unobserved when omitted from OPF.')
    all_guards=protected|tool_guards|verified
    require(all(sha(Path(path))==digest for path,digest in all_guards.items()),'protected inputs/tools/captures changed during audit')
    result=dict(schema_version=1,protocol_sha256=PIN,status='all_frozen_gates_qualified' if all(c['qualification']['status']=='qualified' for c in records) else 'one_or_more_gates_invalid_or_unqualified',capture_count=10,filtered_child_pair=pair,cases=records,limits=['Archived engine source revision unknown; local source is background only.','OPF missing GU/Cycle/Zone records are unavailable, not reconstructed.','Empty preformed Zone is source-predicted; only emitted Z rows are observed.','The Nature2 child own geometry elements are observed directly; its missing GU records remain unavailable.','These five deterministic controls are not geometry parity, whole-engine parity, distribution equivalence, fitting or holdout validation.','No Julia result was used by this audit.'])
    write(public_files[0],result)
    provenance=dict(schema_version=1,status='authenticated',protocol_sha256=PIN,protocol_freeze_commit='503fd0d',protected_input_files_verified_before_and_after=len(protected),captured_files_verified_before_and_after=len(verified),raw_logs_outputs_source_inputs_unchanged=True,source_bundles_immutable=True,simulators_launched_by_auditor=False,tool_sha256={Path(path).relative_to(PACKAGE).as_posix():digest for path,digest in tool_guards.items()},authenticated_cases=private_receipts,observations_sha256=sha(public_files[0]),reproduce_argv=[sys.executable,public_path(Path(__file__)),*sys.argv[1:]])
    write(public_files[1],provenance)
    write(audit_root/'audit-receipt.json',provenance|dict(verified_file_sha256=all_guards))
    print(json.dumps(dict(status=result['status'],observations_sha256=sha(public_files[0]),provenance_sha256=sha(public_files[1]),audit_receipt_sha256=sha(audit_root/'audit-receipt.json'),gates={c['case_name']:c['qualification']['status'] for c in records}),indent=2))

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    for name in ['protocol','capture-root','input-root','audit-root','evidence-dir']:parser.add_argument('--'+name,type=Path,required=True)
    run(parser.parse_args())
