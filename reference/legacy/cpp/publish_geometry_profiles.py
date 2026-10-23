#!/usr/bin/env python3
"""Publish compact native cone references after two byte-identical C++ captures."""
from __future__ import annotations
import argparse, json, shutil, tomllib
from pathlib import Path
import capture_geometry_profiles as capture
from extract_mechanisms import toml_bytes


def publish(profile, archive, destination):
    if destination.exists(): raise ValueError('new compact fixture directory required')
    source, repeat = archive/profile, archive/(profile+'-repeat')
    for name in ('raw.jsonl','geometry.jsonl'):
        if (source/name).read_bytes()!=(repeat/name).read_bytes():
            raise ValueError('native capture repetition differs: '+name)
    case=capture.CASES[profile]
    document=tomllib.loads((source/'reference.toml').read_text())
    parameter=capture.REPO/'test/fixtures'/case['fixture']/'input.fpa'
    tape=parameter.with_name('uniforms.txt')
    if capture.sha(parameter)!=case['parameter'] or capture.sha(tape)!=case['tape']:
        raise ValueError('protected FPA/tape identity differs')
    document['input_sha256']=capture.sha(parameter)
    document['provenance']['parameter_sha256']=capture.sha(parameter)
    document['provenance']['publisher_sha256']=capture.sha(__file__)
    document['provenance']['repeated_full_native_capture_byteidentical']=True
    document['provenance']['final_discarded_geometry_uniform_count']=1
    destination.mkdir(parents=True)
    for name in ('geometry.jsonl','capture-manifest.json','process-status.json'):
        shutil.copyfile(source/name,destination/name)
    build=archive/('build-'+profile)/'geometry-build-manifest.json'
    if capture.sha(build)!=document['provenance']['build_manifest_sha256']:
        raise ValueError('native geometry build receipt changed')
    shutil.copyfile(build,destination/'geometry-build-manifest.json')
    document['artifacts'].append(dict(path='geometry-build-manifest.json',sha256=capture.sha(build)))
    (destination/'reference.toml').write_bytes(toml_bytes(document))
    files=['reference.toml','geometry.jsonl','capture-manifest.json',
           'process-status.json','geometry-build-manifest.json']
    tools=['capture_geometry_profiles.py','publish_geometry_profiles.py',
           'geometry_profiles_observer.hpp','geometry_profiles_observer.cpp']
    index=dict(schema_version=1,kind='native_geometry_profiles_replay_reference',
        expected_data_origin=capture.ORACLE,profile=profile,stage=2,
        status='independent_cpp_capture_no_julia_acceptance_implied',
        input_path=str(parameter.relative_to(capture.REPO)),input_sha256=capture.sha(parameter),
        architecture_uniform_tape_path=str(tape.relative_to(capture.REPO)),
        architecture_uniform_tape_sha256=capture.sha(tape),
        architecture_uniform_count=case['uniform_count'],
        geometry_organ_count=len(document['organs']),
        geometry_uniform_count=document['geometry_uniform_count'],
        source_capture_raw_sha256=capture.sha(source/'raw.jsonl'),
        repeated_capture_raw_sha256=capture.sha(repeat/'raw.jsonl'),
        source_architecture_prefix_byteidentical=True,repeated_capture_byteidentical=True,
        geometry_rng_contract='conditional comparison with native effective axis Alea inputs; no raw cross-language RNG identity',
        artifacts=[dict(path=name,sha256=capture.sha(destination/name))for name in files],
        tools=[dict(path='reference/legacy/cpp/'+name,sha256=capture.sha(capture.HERE/name))for name in tools])
    (destination/'index.toml').write_bytes(toml_bytes(index))
    return dict(profile=profile,destination=str(destination),organ_count=len(document['organs']),
        bytes=sum(p.stat().st_size for p in destination.iterdir()),
        reference_sha256=capture.sha(destination/'reference.toml'))


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--archive-root',type=Path,required=True)
    p.add_argument('--fixture-root',type=Path,required=True)
    args=p.parse_args()
    for profile in capture.CASES:
        print(json.dumps(publish(profile,args.archive_root.resolve(),
            args.fixture_root.resolve()/profile),sort_keys=True))
if __name__=='__main__':main()
