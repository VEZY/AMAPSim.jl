#!/usr/bin/env python3
"""Raw-only expectation projection for the incremental endpoint replay.

For a completed source run, the existing immutable mechanism extractor receives
only its original observation kinds, copied verbatim from the actual raw stream.
Its small adapter manifest binds that projected stream to the validated source
capture; no source record or final count is fabricated. Unsupported stops reuse
the immutable endpoint-prefix extractor. No Julia input is read.
"""
from __future__ import annotations
import argparse,json
from pathlib import Path
import capture_lateral_birth_replay as wrapper
import extract_mechanisms as mechanisms
import audit_unsupported_endpoint_prefix as unsupported


def extract(raw_path:Path,capture_path:Path,tape_path:Path,values_path:Path)->dict:
    raw=raw_path.read_bytes();cap=json.loads(capture_path.read_text());legacy=wrapper.base.legacy
    for key,wanted in [('oracle','native_cpp_negative_endpoint_profile_source'),('source_tree_sha256',wrapper.base.SOURCE_TREE_SHA256),('image_sha256',legacy.IMAGE),('operation','replay'),('termsignal',0),('harness_exitcode',0),('prefix_validated',True),('topology_simplification',0),('geometry_simplification',0)]:
        if cap.get(key)!=wanted:raise ValueError('capture identity/scope differs '+key)
    if cap.get('incremental_wrapper')!=wrapper.provenance():raise ValueError('wrapper derivation differs')
    if cap['raw_sha256']!=legacy.digest(raw)or cap['uniform_tape_sha256']!=legacy.digest(tape_path.read_bytes()):raise ValueError('raw/tape changed')
    values=wrapper.chunked(values_path,wrapper._original_record);tape=wrapper.chunked(tape_path,wrapper._original_tape)
    rows=[json.loads(line)for line in raw.splitlines()if line.strip()]
    wrapper.base.validate_rows(rows,values,tape)
    terminal=next(row for row in rows if row['record_kind']=='endpoint_terminal')
    if terminal['stop_kind']=='stage_complete':
        if cap['process_exitcode']!=1 or cap['profile_completed']is not True:raise ValueError('source completion differs')
        selected=[row for row in rows if row['record_kind']in mechanisms.KINDS]
        projected=b''.join((json.dumps(row,sort_keys=True,separators=(',',':'))+'\n').encode()for row in selected)
        # This is a derived stream and adapter manifest, never a replacement
        # of the actual capture/raw provenance retained below.
        adapter=dict(schema_version=1,oracle='native_cpp_instrumented_source',stage=cap['requested_stage'],seed=cap['seed'],geometry=False,parameter_sha256=cap['parameter_sha256'],source_raw_sha256=legacy.digest(raw),source_capture_manifest_sha256=legacy.digest(capture_path.read_bytes()),runs=[dict(sha256=legacy.digest(projected),harness_exit_status=0,gaspp_exit_status=1,sanitizer_status='not_run',record_count=len(selected))])
        common=mechanisms.extract(projected,json.dumps(adapter).encode(),input_kind='unclassified')
        draws=[r for r in rows if r['record_kind']=='residence_draw'];ends=[r for r in rows if r['record_kind']=='residence_end'];residences=[]
        for draw,end in zip(draws,ends):
            record={k:v for k,v in end.items()if k not in ['record_kind','schema_version']}
            record.update(trial_index=draw['trial_index'],uniform_value=draw['value'],phase='initial_nondifferentiation'if draw['role_code']==4 else'vigor_transition_residence');residences.append(record)
        data=dict(residences=residences,events=common['events'],branches=common['branches'],manifest=common['manifest'],axes=[r for r in rows if r['record_kind']=='axis_snapshot'])
        data['terminal']={k:v for k,v in terminal.items()if k not in ['schema_version','record_kind']}
        data['terminal'].update(requested_stage_completed=True,process_exitcode=1,harness_exitcode=0,qualification='source_stage_complete')
        projection_sha=legacy.digest(projected)
    elif terminal['stop_kind']=='unsupported_random':
        if cap['process_exitcode']!=88 or cap['profile_completed']is not False:raise ValueError('unsupported stop differs')
        data=unsupported.inspect_prefix(raw,values,tape);projection_sha='not_applicable_incomplete_source'
    else:raise ValueError('no admitted completed or unsupported prefix')
    if cap['uniform_count']!=len(data['residences'])or cap['event_count']!=len(data['events']):raise ValueError('capture counters differ')
    data.update(schema_version=1,requested_stage=cap['requested_stage'],seed=cap['seed'],profile_completed=cap['profile_completed'])
    data['provenance']=dict(expected_data_origin='native_cpp_negative_endpoint_profile_source',input_sha256=cap['parameter_sha256'],uniform_tape_sha256=legacy.digest(tape_path.read_bytes()),raw_sha256=legacy.digest(raw),capture_manifest_sha256=legacy.digest(capture_path.read_bytes()),extractor_sha256=legacy.digest(Path(__file__).read_bytes()),mechanism_extractor_sha256=legacy.digest(Path(mechanisms.__file__).read_bytes()),mechanism_projected_stream_sha256=projection_sha,observation_contract='actual_source_residences_and_post_growth_before_pruning_overload; native_final_death_not_physiological_enum')
    return data


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ['raw','capture','tape','values','output']:p.add_argument('--'+name,type=Path,required=True)
    args=p.parse_args()
    try:
        if args.output.exists():raise ValueError('refuse overwrite')
        args.output.write_bytes(mechanisms.toml_bytes(extract(args.raw,args.capture,args.tape,args.values)))
    except(ValueError,OSError,KeyError)as error:p.exit(1,str(error)+'\n')
if __name__=='__main__':main()
