#!/usr/bin/env python3
"""Postrun geometry supplement to the pinned stage-2 architectural replays.

The retained architectural observer, prescribed uniforms and native equations are
unchanged. Geometry runs only after the old final MTG/terminal observations. It
uses the historical MT stream selection/reset logic, records every native draw,
and exports actual cone frames rather than inferring frames from endpoints.
"""
from __future__ import annotations
import argparse, hashlib, json, math, re, shutil, subprocess
from pathlib import Path
import capture_mechanisms as legacy
from extract_mechanisms import toml_bytes

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
ORACLE = 'native_cpp_geometry_profile_source'
CASES = {
    'rauh': dict(build='rauh-zero-final-mtg-replay-2026-10-21/build-final-fixed',
        replay='rauh-zero-final-mtg-replay-2026-10-21/cpp/rauh/replay',
        fixture='rauh_stage2_extended_profile_replay/rauh_stage2',
        binary='655494b661f84b56861e6aad0a69559fc9fc91440345f8814495552b963175cf',
        parameter='d6579b1543f80fe5be360996e776699c2397776dca85a3a574a3e0d7e903ff56',
        tape='25a8e5d75271427c71297b0152ed1188e86463288d76edc6624f254044652500',
        uniform_count=414),
    'merisier': dict(build='merisier-stage2-state-replay-2026-10-21/build-final',
        replay='merisier-stage2-state-replay-2026-10-21/cpp/replay',
        fixture='categorical_profile_replay/merisier_stage2',
        binary='df0a4e89e33482d1bede3f29170454a072595db193570c0f2f18bbf746a6dda8',
        parameter='cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a',
        tape='b57469fbbb3b44e81f7a157920801ae7db6d1884a85e93381dc52d66245d7e19',
        uniform_count=229),
}

def sha(path): return hashlib.sha256(Path(path).read_bytes()).hexdigest()
def write_json(path, value): Path(path).write_text(json.dumps(value, indent=2, sort_keys=True)+'\n')
def once(text, old, new):
    if text.count(old) != 1: raise ValueError('nonunique geometry observer anchor '+repr(old))
    return text.replace(old,new,1)

def build(profile, archive, output):
    case=CASES[profile]; parent=archive/case['build']
    manifest_path=parent/'build-manifest.json'; manifest=json.loads(manifest_path.read_text())
    if sha(parent/'gaspp-negative-endpoint')!=case['binary'] or manifest['binary_sha256']!=case['binary']:
        raise ValueError('cached architectural binary differs')
    if legacy.source_inventory(parent/'src') != manifest['observed_source_inventory']:
        raise ValueError('cached architectural source differs')
    if output.exists(): raise ValueError('new geometry build directory required')
    shutil.copytree(parent,output,ignore=shutil.ignore_patterns('gaspp-negative-endpoint','compile.log'))
    for name in ('geometry_profiles_observer.hpp','geometry_profiles_observer.cpp'):
        shutil.copyfile(HERE/name,output/name)
    edits=[]
    for name in ('gaspp.cpp','VitisCore/mersenne.cpp','VitisModels/AmapSimMod/GeomBrancAMAP.cpp'):
        path=output/'src'/name;before=sha(path);text=path.read_bytes().decode('latin1')
        if name=='gaspp.cpp':
            text=once(text,'        oracle_endpoint_finish();',
                '        oracle_endpoint_finish();\n        oracle_geometry_capture(plant);')
        elif name.endswith('mersenne.cpp'):
            pattern=r'if \((oracle_[A-Za-z_]+\(oracle_uniform_value\))\) return oracle_uniform_value;'
            matches=list(re.finditer(pattern,text))
            if len(matches)!=1: raise ValueError('architectural uniform interceptor differs')
            text=re.sub(pattern,r'if (!oracle_geometry_active() && \1) return oracle_uniform_value;',text,count=1)
            text=once(text,'uint32 r = BRandom();','const int geometry_counter_before=mti;\n        uint32 r = BRandom();')
            if text.count('return convert.f - 1.0;')!=2: raise ValueError('native uniform conversion differs')
            text=text.replace('return convert.f - 1.0;',
                'return oracle_geometry_uniform(convert.f - 1.0,currentIdx,geometry_counter_before,mti);')
            text=once(text,'return rd;',
                'return oracle_geometry_uniform(rd,currentIdx,geometry_counter_before,mti);')
        else:
            marker='float GeomBrancAMAP::computeAlea()';start=text.index(marker)
            end=text.index('\nVector3 GeomBrancAMAP::computeDeviationAxeRot',start)
            body=text[start:end]
            statement='alea = (float)v_plt->getConfigData().getRandomGenerator()->Random();'
            if body.count(statement)!=4: raise ValueError('native four-draw geometry contract differs')
            body=body.replace(statement,'oracle_geometry_alea_begin(getBranc());\n    '+statement,1)
            body=once(body,'return alea;','oracle_geometry_alea_end(alea);\n    return alea;')
            text=text[:start]+body+text[end:]
        path.write_bytes(text.encode('latin1'));edits.append(dict(path=name,before_sha256=before,after_sha256=sha(path)))
    flags=['-std=gnu++11','-O0','-g','-fpermissive','-DSTATIC_LIB',
        '-include','/work/oracle_trace.hpp','-include','/work/negative_endpoint_replay.hpp',
        '-include','/work/geometry_profiles_observer.hpp','-Wno-deprecated-declarations']
    flags += ['-I/work']+[f'-I/work/src/{name}' for name in legacy.INCLUDES]
    flags += [f'/work/src/{name}' for name in legacy.SOURCES]
    flags += ['/work/geometry_profiles_observer.cpp','-o','/work/gaspp-geometry-profiles']
    command=legacy.docker_prefix(legacy.IMAGE,[(output,'/work',False)])+['g++',legacy.IMAGE,*flags]
    with (output/'geometry-compile.log').open('wb') as log:
        result=subprocess.run(command,stdout=log,stderr=subprocess.STDOUT,timeout=180)
    if result.returncode: raise ValueError('geometry compilation failed; log retained')
    observed=legacy.source_inventory(output/'src')
    result=dict(schema_version=1,expected_data_origin=ORACLE,profile=profile,
        parent_build_manifest_sha256=sha(manifest_path),parent_binary_sha256=case['binary'],
        source_tree_sha256=manifest['source_tree_sha256'],
        observed_source_inventory=observed,instrumented_source_tree_sha256=legacy.tree_hash(observed),
        observer_edits=edits,image_sha256=legacy.IMAGE,compiler=manifest['compiler'],
        platform=manifest['platform'],compile_command=command,
        binary_sha256=sha(output/'gaspp-geometry-profiles'),
        producer_sha256=sha(__file__),header_sha256=sha(HERE/'geometry_profiles_observer.hpp'),
        observer_sha256=sha(HERE/'geometry_profiles_observer.cpp'))
    write_json(output/'geometry-build-manifest.json',result)
    if legacy.source_inventory(parent/'src') != manifest['observed_source_inventory']:
        raise ValueError('parent source changed during derived build')
    return result

def capture(profile,archive,build_root,output):
    if output.exists(): raise ValueError('new capture output directory required')
    case=CASES[profile]; manifest_path=build_root/'geometry-build-manifest.json'
    manifest=json.loads(manifest_path.read_text())
    if manifest['profile']!=profile or sha(build_root/'gaspp-geometry-profiles')!=manifest['binary_sha256']:
        raise ValueError('geometry build identity differs')
    for field,name in [('producer_sha256','capture_geometry_profiles.py'),
                       ('header_sha256','geometry_profiles_observer.hpp'),
                       ('observer_sha256','geometry_profiles_observer.cpp')]:
        if sha(HERE/name)!=manifest[field]: raise ValueError('geometry observer changed after build')
    if legacy.source_inventory(build_root/'src')!=manifest['observed_source_inventory']:
        raise ValueError('derived source changed after build')
    fixture=REPO/'test/fixtures'/case['fixture'];parameter=fixture/'input.fpa';tape=fixture/'uniforms.txt'
    if sha(parameter)!=case['parameter'] or sha(tape)!=case['tape']: raise ValueError('architectural fixture changed')
    baseline=archive/case['replay']/'raw.jsonl'
    baseline_raw=baseline.read_bytes()
    output.mkdir(parents=True);shutil.copyfile(tape,output/'uniforms.txt')
    command=legacy.docker_prefix(legacy.IMAGE,[(build_root,'/build',True),
        (fixture,'/input',True),(output,'/output',False)])+['env',legacy.IMAGE,
        'LC_ALL=C','AMAPSIM_ORACLE_TRACE=/output/raw.jsonl','AMAPSIM_ORACLE_GEOMETRY=0',
        'AMAPSIM_ENDPOINT_MODE=replay','AMAPSIM_ENDPOINT_TAPE=/output/uniforms.txt',
        '/build/gaspp-geometry-profiles','/input/input.fpa','2','1','-S0','-s0','-o/output/unused']
    result=subprocess.run(command,capture_output=True,timeout=30)
    (output/'stdout.log').write_bytes(result.stdout);(output/'stderr.log').write_bytes(result.stderr)
    write_json(output/'process-status.json',dict(command=command,process_exitcode=result.returncode,
        termsignal=-result.returncode if result.returncode<0 else 0))
    if result.returncode!=1 or result.stderr: raise ValueError('unexpected native geometry status/stderr')
    raw=(output/'raw.jsonl').read_bytes(); lines=raw.splitlines(keepends=True)
    rows=[json.loads(line) for line in lines]
    geometry_lines=[line for line,row in zip(lines,rows) if row['record_kind'].startswith('geometry_')]
    projected=b''.join(line for line,row in zip(lines,rows) if not row['record_kind'].startswith('geometry_'))
    if projected!=baseline_raw: raise ValueError('architectural observations changed before geometry supplement')
    geometry=[json.loads(line) for line in geometry_lines]
    (output/'geometry.jsonl').write_bytes(b''.join(geometry_lines))
    begin=[row for row in geometry if row['record_kind']=='geometry_begin']
    complete=[row for row in geometry if row['record_kind']=='geometry_complete']
    organs=[row for row in geometry if row['record_kind']=='geometry_organ']
    uniforms=[row for row in geometry if row['record_kind']=='geometry_uniform']
    alea=[row for row in geometry if row['record_kind']=='geometry_axis_random_draw']
    if len(begin)!=1 or len(complete)!=1 or not organs: raise ValueError('incomplete geometry supplement')
    if complete[0]['organ_count']!=len(organs) or complete[0]['uniform_count']!=len(uniforms):
        raise ValueError('geometry completion counts disagree')
    if complete[0]['alea_call_count']!=len(alea) or any(r['draw_index']!=i+1 for i,r in enumerate(uniforms)):
        raise ValueError('geometry draw ordering/counts disagree')
    if len({(r['axis_id'],r['axis_internode_index_zero_based']) for r in organs})!=len(organs):
        raise ValueError('duplicate native geometry owner')
    if any(not 0<=r['value']<1 for r in uniforms): raise ValueError('invalid native geometry uniform')
    native_axes=[row for row in rows if row['record_kind']=='axis_snapshot']
    native_axis_ids={row['axis_id'] for row in native_axes}
    axis_alea=[row for row in alea if row['axis_id'] in native_axis_ids]
    if len({row['axis_id'] for row in axis_alea})!=len(axis_alea): raise ValueError('repeated real-axis geometry alea')
    virtual=[row for row in alea if row['axis_id']==0]
    virtual_values={row['value'] for row in virtual}
    if any(row['stream_index']!=2 for row in virtual) or len(virtual_values)>1:
        raise ValueError('virtual deviation stream is not one shared effective draw')
    provenance=dict(expected_data_origin=ORACLE,profile=profile,requested_stage=2,seed=1,
        architecture_uniform_count=case['uniform_count'],architecture_uniform_tape_sha256=sha(tape),
        architecture_reference_raw_sha256=sha(baseline),architecture_prefix_byteidentical=True,
        geometry_rng_contract='native MT streams unchanged; all native geometry draws observed; fourth Float32 computeAlea value is the effective axis input',
        geometry_uniform_count=len(uniforms),geometry_alea_call_count=len(alea),
        geometry_rng_stream_before=begin[0]['stream_before'],geometry_rng_counter_before=begin[0]['counter_before'],
        geometry_rng_stream_after=complete[0]['stream_after'],geometry_rng_counter_after=complete[0]['counter_after'],
        geometry_raw_sha256=sha(output/'geometry.jsonl'),full_raw_sha256=sha(output/'raw.jsonl'),
        native_geometry_float_precision='Float32 frames/endpoints/diameters; length getter double',
        build_manifest_sha256=sha(manifest_path),binary_sha256=manifest['binary_sha256'],
        source_tree_sha256=manifest['source_tree_sha256'],
        instrumented_source_tree_sha256=manifest['instrumented_source_tree_sha256'],
        image_sha256=manifest['image_sha256'],platform=manifest['platform'],
        producer_sha256=sha(__file__),header_sha256=manifest['header_sha256'],observer_sha256=manifest['observer_sha256'],
        geometry_equations_changed=False,geometry_effective_inputs_imposed=False,
        units='native historical FPA length units; no conversion',
        limitations=['independent instrumented historical source, not archived binary identity',
            'no cross-language raw RNG state equivalence claimed',
            'no native tessellated vertices/faces exported; actual cones and full frames only'])
    write_json(output/'capture-manifest.json',provenance)
    artifact_names=['geometry.jsonl','capture-manifest.json','process-status.json']
    document=dict(schema_version=1,expected_data_origin=ORACLE,profile=profile,stage=2,
        architecture_uniform_count=case['uniform_count'],architecture_uniform_tape_sha256=sha(tape),
        geometry_rng_status='native_full_draw_trace_and_effective_inputs',
        geometry_uniform_count=len(uniforms),provenance=provenance,
        organs=[{k:v for k,v in row.items() if k not in ('schema_version','record_kind')} for row in organs],
        axes=[{k:v for k,v in row.items() if k not in ('schema_version','record_kind')} for row in native_axes],
        axis_random_draws=[{k:v for k,v in row.items() if k not in ('schema_version','record_kind')} for row in axis_alea],
        artifacts=[dict(path=name,sha256=sha(output/name)) for name in artifact_names])
    if virtual_values: document['bearer_deviation_random_draw']=next(iter(virtual_values))
    (output/'reference.toml').write_bytes(toml_bytes(document))
    return dict(profile=profile,organ_count=len(organs),axis_count=len(native_axes),
        real_axis_alea_count=len(axis_alea),virtual_axis_alea_count=len(virtual),
        geometry_uniform_count=len(uniforms),architecture_prefix_byteidentical=True,
        reference_sha256=sha(output/'reference.toml'))

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('operation',choices=['build','capture'])
    parser.add_argument('--profile',choices=list(CASES),required=True)
    parser.add_argument('--archive-root',type=Path,required=True)
    parser.add_argument('--build-root',type=Path,required=True)
    parser.add_argument('--output-root',type=Path)
    args=parser.parse_args()
    if args.operation=='build': result=build(args.profile,args.archive_root.resolve(),args.build_root.resolve())
    else:
        if args.output_root is None: parser.error('--output-root is required for capture')
        result=capture(args.profile,args.archive_root.resolve(),args.build_root.resolve(),args.output_root.resolve())
    printable = {k: result[k] for k in ('profile','binary_sha256','instrumented_source_tree_sha256')} if args.operation=='build' else result
    print(json.dumps(printable,sort_keys=True))
if __name__=='__main__': main()
