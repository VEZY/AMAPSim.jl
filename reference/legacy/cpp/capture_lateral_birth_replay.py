#!/usr/bin/env python3
"""Incremental256-uniform wrapper around the immutable endpoint producer.

The only compiled-header change is the reviewed input capacity64->256. All
source patches, transformations, limits512events/30s and strict replay stay in
the hash-pinned original producer. This wrapper changes no historical file.
"""
from __future__ import annotations
import argparse,json,shutil,subprocess,sys,tempfile
from pathlib import Path
import capture_negative_endpoint_replay as base

VERSION=1
HERE=Path(__file__).resolve().parent
BASE_SHA256='397e661414e677d14ce3bc1394d2037188d1044efbdce708f3e6c77191d61dd3'
HEADER_SHA256='874b4b8054559669f81f906fc16ea79f8b6ba9cc08459865685d03a9a140403f'
OLD='if(s.values.size()>=64)'
NEW='if(s.values.size()>=256)'
LIMIT=256
_original_record=base.record_values
_original_tape=base.tape_rows


def derive_header()->bytes:
    if base.legacy.digest((HERE/'capture_negative_endpoint_replay.py').read_bytes())!=BASE_SHA256:raise ValueError('base producer changed')
    raw=(HERE/'negative_endpoint_replay.hpp').read_bytes()
    if base.legacy.digest(raw)!=HEADER_SHA256 or raw.count(OLD.encode())!=1:raise ValueError('base header changed or anchor not unique')
    return raw.replace(OLD.encode(),NEW.encode(),1)


def chunked(path:Path,reader)->list:
    raw=path.read_bytes()
    if len(raw)>65535 or b'\0'in raw:raise ValueError('short ASCII input required')
    lines=[line for line in raw.decode('ascii').splitlines()if line.strip()and not line.lstrip().startswith('#')]
    if len(lines)>LIMIT or(reader is _original_record and not lines):raise ValueError('uniform capacity exceeded or no prescribed values')
    result=[]
    with tempfile.TemporaryDirectory(prefix='amapsim-lateral-parser-')as directory:
        part=Path(directory)/'part.txt'
        for i in range(0,len(lines),64):
            part.write_text('\n'.join(lines[i:i+64])+'\n',encoding='ascii')
            result.extend(reader(part))
    return result


def provenance()->dict:
    return dict(wrapper_version=VERSION,base_producer_sha256=BASE_SHA256,base_header_sha256=HEADER_SHA256,derived_header_sha256=base.legacy.digest(derive_header()),header_derivation=dict(old=OLD,new=NEW,match_count=1),uniform_capacity=LIMIT,event_capacity=512)


def bind(toolroot:Path):
    expected=derive_header()
    for name in ['capture_mechanisms.py','oracle_trace.hpp','capture_replay.py']:
        if(toolroot/name).read_bytes()!=(HERE/name).read_bytes():raise ValueError('retained dependency differs '+name)
    if(toolroot/'negative_endpoint_replay.hpp').read_bytes()!=expected:raise ValueError('derived header differs')
    # These are explicit dependency-injection seams in this separate Python
    # process; the immutable base producer and its actual source patches run.
    base.HERE=toolroot
    base.__file__=__file__
    base.VERSION=VERSION
    base.record_values=lambda path:chunked(path,_original_record)
    base.tape_rows=lambda path:chunked(path,_original_tape)


def build(args):
    source=args.source_root.resolve();target=args.build_root.resolve()
    if target==source or target.is_relative_to(source)or target.exists():raise ValueError('new build outside original source required')
    toolroot=target.with_name(target.name+'-derived-tools')
    if toolroot.exists():raise ValueError('new derived tools directory required')
    toolroot.mkdir(parents=True)
    for name in ['capture_mechanisms.py','oracle_trace.hpp','capture_replay.py']:shutil.copyfile(HERE/name,toolroot/name)
    (toolroot/'negative_endpoint_replay.hpp').write_bytes(derive_header())
    bind(toolroot);base.build(args)
    retained=target/'wrapper-tools';shutil.copytree(toolroot,retained)
    manifest_path=target/'build-manifest.json';manifest=json.loads(manifest_path.read_text())
    manifest['incremental_wrapper']=provenance()
    manifest['scientific_boundary']='Pinned source stage1, only negative residence endpoint uniforms; prescribed256-uniform pattern; no historical files changed'
    base.legacy.write_json(manifest_path,manifest)
    print(json.dumps(dict(build_manifest_sha256=base.legacy.digest(manifest_path.read_bytes()),incremental_wrapper=manifest['incremental_wrapper'])))


def capture(args):
    root=args.build_root.resolve();manifest=json.loads((root/'build-manifest.json').read_text())
    if manifest.get('incremental_wrapper')!=provenance():raise ValueError('incremental derivation/pins differ')
    bind(root/'wrapper-tools');base.capture(args)
    cap_path=args.output_root.resolve()/'capture-manifest.json'
    cap=json.loads(cap_path.read_text());cap['incremental_wrapper']=provenance()
    base.legacy.write_json(cap_path,cap)


def main()->int:
    p=argparse.ArgumentParser(description=__doc__);sub=p.add_subparsers(dest='operation',required=True)
    b=sub.add_parser('build');b.add_argument('--source-root',type=Path,required=True);b.add_argument('--build-root',type=Path,required=True)
    for mode in ['record','replay']:
        r=sub.add_parser(mode)
        for name in ['build-root','input','output-root']:r.add_argument('--'+name,type=Path,required=True)
        r.add_argument('--uniform-tape'if mode=='replay'else'--uniform-values',type=Path,required=True)
        r.add_argument('--stage',type=float,required=True);r.add_argument('--seed',type=int,required=True)
    args=p.parse_args()
    try:(build if args.operation=='build'else capture)(args)
    except(ValueError,OSError,subprocess.SubprocessError,json.JSONDecodeError)as error:
        print('incremental replay error: '+str(error),file=sys.stderr);return 1
    return 0
if __name__=='__main__':raise SystemExit(main())
