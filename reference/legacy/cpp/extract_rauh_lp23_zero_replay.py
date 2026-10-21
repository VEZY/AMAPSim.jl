#!/usr/bin/env python3
"""Source-only ordered zero-draw supplement; reconstruct the immutable base raw.

No Julia result is read. Rows retain the native parameters, aliases and ordinal
source positions. Only published context fields may later be compared to Julia.
"""
from __future__ import annotations
import argparse, hashlib, json, tomllib
from pathlib import Path
import capture_rauh_lp23_zero_replay as producer
import extract_rauh_stage2_extended_profile_replay as serializer

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
PREVIOUS = ROOT / 'test/fixtures/rauh_stage2_extended_profile_replay/rauh_stage2'
BASE_RAW_SHA256 = 'c4decae25e830ee572429a56fba3f2351f92f0aefdba20678511b1705fc49ad5'
BASE_ZERO = ROOT / 'test/fixtures/rauh_stage2_state_replay/zero-draws.toml'
BASE_ZERO_SHA256 = '15128641e60a247ff489a2a6c36e75b75ef3b19358f247b74af78eb8f148bb34'
PRODUCER_SHA256 = 'b0925b9bf166b4d419544c6d930a001267286ac9766cf5409857125c24179c23'


def sha(raw): return hashlib.sha256(raw).hexdigest()
def rows(raw): return [json.loads(line) for line in raw.splitlines() if line.strip()]
def base_raw():
    raw = (PREVIOUS / 'raw.jsonl').read_bytes()
    if sha(raw) != BASE_RAW_SHA256: raise ValueError('immutable native base changed')
    return raw


def split_raw(raw):
    retained = []; insertions = []; base_line = 1
    for line in raw.splitlines(keepends=True):
        row = json.loads(line)
        if producer.is_lp23(row):
            if row.get('record_kind') not in ('categorical_deterministic', 'categorical_semantic'):
                raise ValueError('LP23 supplement includes an active call')
            insertions.append(dict(before_base_line_one_based=base_line, raw_line=line.decode('ascii')))
        else:
            retained.append(line); base_line += 1
    if b''.join(retained) != base_raw(): raise ValueError('native engine stream changed outside LP23 zero observations')
    return b''.join((json.dumps(row, sort_keys=True, separators=(',', ':')) + '\n').encode('ascii') for row in insertions)


def reconstruct(supplement):
    insertions = rows(supplement); original = base_raw().splitlines(keepends=True)
    result = []; cursor = 1
    for insertion in insertions:
        index = insertion.get('before_base_line_one_based')
        if type(index) is not int or not cursor <= index <= len(original) + 1 or set(insertion) != {'before_base_line_one_based', 'raw_line'}:
            raise ValueError('invalid insertion position')
        result.extend(original[cursor - 1:index - 1]); cursor = index
        line = insertion['raw_line'].encode('ascii'); parsed = rows(line)
        if len(parsed) != 1 or not line.endswith(b'\n') or not producer.is_lp23(parsed[0]) or parsed[0].get('record_kind') not in ('categorical_deterministic', 'categorical_semantic'):
            raise ValueError('invalid native LP23 insertion')
        result.append(line)
    result.extend(original[cursor - 1:])
    return b''.join(result)


def zero_draws(native_rows):
    zeros = []; uniforms = 0
    for index, row in enumerate(native_rows, 1):
        kind = row['record_kind']
        if kind in ('residence_draw', 'preformation_binomial_draw'):
            uniforms += 1
            if row['draw_index'] != uniforms: raise ValueError('uniform ordinal differs')
        if kind not in ('preformation_binomial_deterministic', 'categorical_deterministic'): continue
        item = dict(row)
        if kind == 'categorical_deterministic':
            if index >= len(native_rows) or native_rows[index]['record_kind'] != 'categorical_semantic':
                raise ValueError('missing adjacent categorical semantics')
            semantic = native_rows[index]
            for field in ('semantic_source_state', 'semantic_result_one_based', 'categorical_previous_family'):
                item[field] = semantic[field]
        item.update(zero_draw_index=len(zeros) + 1, source_record_index=index,
                    uniforms_before=uniforms, law_kind='binomial_deterministic' if kind.startswith('preformation') else 'categorical_deterministic')
        zeros.append(item)
    return zeros, uniforms


def validate_old_zero_rows(zeros):
    raw = BASE_ZERO.read_bytes()
    if sha(raw) != BASE_ZERO_SHA256: raise ValueError('immutable180 zero reference changed')
    old = tomllib.loads(raw.decode())['zero_draws']
    def payload(row): return {key: value for key, value in row.items() if key not in ('zero_draw_index', 'source_record_index')}
    preserved = [row for row in zeros if not producer.is_lp23(row)]
    if [payload(row) for row in preserved] != [payload(row) for row in old]:
        raise ValueError('old zero observation payload/order changed')
    return len(old)


def extract(raw_path, capture_path):
    raw = Path(raw_path).read_bytes(); cap_raw = Path(capture_path).read_bytes(); cap = json.loads(cap_raw)
    wanted = dict(oracle=producer.ORACLE, operation='replay', profile='rauh', requested_stage=2, seed=1,
                  profile_completed=True, prefix_validated=True, process_exitcode=1, termsignal=0,
                  harness_exitcode=0, uniform_count=414, topology_simplification=0,
                  geometry_simplification=0, geometry=False,
                  source_tree_sha256='30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273')
    if any(cap.get(key) != value for key, value in wanted.items()): raise ValueError('native completed capture contract differs')
    if cap['raw_sha256'] != sha(raw) or cap['producer_sha256'] != PRODUCER_SHA256 or sha(Path(producer.__file__).read_bytes()) != PRODUCER_SHA256 or cap['axillary_extension'] != producer.provenance() or cap['image_sha256'] != producer.core.legacy.IMAGE:
        raise ValueError('native capture/tool provenance differs')
    if cap['parameter_sha256'] != sha((PREVIOUS / 'input.fpa').read_bytes()) or cap['uniform_tape_sha256'] != sha((PREVIOUS / 'uniforms.txt').read_bytes()):
        raise ValueError('shared FPA/tape differs')
    native = rows(raw)
    values = producer.capacity.chunked(PREVIOUS / 'values.txt', producer.capacity._original_record)
    producer.validate_rows(native, values, producer.tape_rows(PREVIOUS / 'uniforms.txt'))
    supplement = split_raw(raw)
    if reconstruct(supplement) != raw: raise ValueError('supplement reconstruction differs')
    zeros, uniforms = zero_draws(native); preserved = validate_old_zero_rows(zeros)
    counts = {str(lp): sum(row.get('role_code') == 7 and row['lateral_production_index'] == lp for row in zeros) for lp in (1, 2, 3)}
    events = sum(row['record_kind'] == 'bud_event_begin' for row in native)
    data = dict(schema_version=1, uniform_count=uniforms, event_count=events, zero_draws=zeros,
                provenance=dict(expected_data_origin=producer.ORACLE, raw_sha256=sha(raw),
                    capture_manifest_sha256=sha(cap_raw), producer_sha256=PRODUCER_SHA256,
                    header_sha256=sha((HERE / 'rauh_lp23_zero_replay.hpp').read_bytes()),
                    extractor_sha256=sha(Path(__file__).read_bytes()), base_raw_sha256=BASE_RAW_SHA256,
                    base_zero_draws_sha256=BASE_ZERO_SHA256, supplement_sha256=sha(supplement),
                    previous_zero_payloads_exact=True, previous_zero_count=preserved,
                    previous_raw_without_lp23_exact=True, uniform_capacity=512, event_capacity=512,
                    scope='source1262 delayed MARKOV LP1/2/3 shortcuts only; Cycle135 deterministic preformation; no new draws; raw aliases retained'),
                summary=dict(binomial_zero_count=sum(row['role_code'] == 8 for row in zeros),
                    categorical_zero_count=sum(row['role_code'] == 7 for row in zeros),
                    categorical_by_lateral_production=counts, zero_count=len(zeros)))
    return data, supplement


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('raw', 'capture', 'output', 'supplement'): parser.add_argument('--' + name, type=Path, required=True)
    args = parser.parse_args()
    try:
        if args.output.exists() or args.supplement.exists(): raise ValueError('refuse overwrite')
        data, supplement = extract(args.raw, args.capture)
        args.output.write_bytes(serializer._projector()[0].mechanisms.toml_bytes(data)); args.supplement.write_bytes(supplement)
    except (ValueError, OSError, KeyError) as error: parser.exit(1, str(error) + '\n')
if __name__ == '__main__': main()
