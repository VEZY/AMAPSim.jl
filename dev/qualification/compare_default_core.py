"""Compare independently loaded ordinary AMAPSim controls without Julia serialization.

Usage: python3 compare_default_core.py RECORD_ROOT OUTPUT_JSON
Raw records remain outside the repository. Each component digest includes full
logical status/geometry/history/RNG data; actual floating bits/types are retained.
"""
import hashlib
import json
from pathlib import Path
import sys
import tomllib

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def compare(root):
    reports = []
    for path in sorted((root / 'original').glob('*/result.toml')):
        other = root / 'candidate' / path.parent.name / 'result.toml'
        a, b = (tomllib.loads(p.read_text()) for p in (path, other))
        excluded = {'source_root'}
        # Initial witness cases preceded the work-counter addition; do not
        # manufacture counters or equate missing observations to zero events.
        for key in a.keys() & b.keys() - excluded:
            assert a[key] == b[key], (path.parent.name, key)
        for row in a['rows']:
            name = f"boundary-{row['step']}.record"
            assert digest(path.parent / name) == digest(other.parent / name), (path.parent.name, name)
        reports.append({'case': path.parent.name, 'report': a,
            'candidate_source_root': b['source_root'], 'exact_full_boundary_records': len(a['rows']),
            'original_report_sha256': digest(path), 'candidate_report_sha256': digest(other)})
    warmups = {}
    for arm in ('original', 'candidate'):
        rows = []
        for path in sorted((root / arm).glob('*/excluded-warmup.toml')):
            report = tomllib.loads(path.read_text())
            assert report['timed'] is False
            for trial in report['rows']:
                for phase in ('construction', 'preparation', 'execution'):
                    assert trial[phase]['compile_seconds'] == 0
                    assert trial[phase]['recompile_seconds'] == 0
            rows.append({'case': path.parent.name, 'trials': len(report['rows']),
                'report_sha256': digest(path), 'all_phase_compile_recompile_seconds': 0})
        warmups[arm] = rows
    return {'status': 'pass', 'scope': 'ordinary default MTG/PSE, source-only change at fixed PSE484',
        'private_normalization': 'plan NamedTuple versus ApicalPlan container only; all28 named fields, actual types, bits, values retained',
        'whole_model_binary_serialization_compared': False,
        'raw_records_root': str(root), 'cases': reports, 'excluded_warmups': warmups,
        'accepted_performance_samples': 0}

if __name__ == '__main__':
    report = compare(Path(sys.argv[1]))
    Path(sys.argv[2]).write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps({'status': report['status'], 'cases': len(report['cases']),
        'boundaries': sum(x['exact_full_boundary_records'] for x in report['cases'])}))
