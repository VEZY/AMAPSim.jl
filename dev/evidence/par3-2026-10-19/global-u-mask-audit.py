#!/usr/bin/env python3
"""Authenticate and inspect the frozen deterministic global-U-mask controls.

No simulator is launched. Missing exported levels remain unavailable; this
bounded test neither reconstructs omitted GU records nor changes any model.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import shutil
import sys
import tomllib
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[3]
DOCKER = PACKAGE / "reference/legacy/docker"
sys.path.insert(0, str(DOCKER))
import audit_ensemble_provenance as preflight

CODE = re.compile(r"[\^/+<]*([A-Za-z$]+)([0-9]+)")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read_toml(path):
    return tomllib.loads(path.read_text(encoding="utf-8"))


def write_json(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def mtg_observation(path):
    lines = path.read_text(encoding="latin-1").splitlines()
    class_start = next(i for i, line in enumerate(lines) if line.startswith("CLASSES:"))
    class_end = next(i for i in range(class_start + 1, len(lines)) if lines[i].startswith("DESCRIPTION"))
    classes = [dict(symbol=fields[0], scale=int(fields[1]))
               for line in lines[class_start + 1:class_end] if (fields := line.split())
               and len(fields) >= 2 and re.fullmatch(r"[A-Z$]+", fields[0]) and fields[1].isdigit()]
    positions = [i for i, line in enumerate(lines) if line.startswith("ENTITY-CODE")]
    require(len(positions) == 1, "expected one MTG entity-code header")
    header = lines[positions[0]].split("\t")
    code_columns = header.index("XX")
    axes, axis_by_order, child_counts, rows = [], {}, Counter(), []
    counts = Counter()
    for line in lines[positions[0] + 1:]:
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        fields = line.split("\t")
        codes = [(i, field.strip()) for i, field in enumerate(fields[:code_columns]) if field.strip()]
        require(len(codes) == 1, "MTG row needs one entity code")
        order, code = codes[0]
        match = CODE.fullmatch(code)
        require(match is not None, "invalid MTG entity code")
        symbol = match[1]
        counts[symbol] += 1
        features = {name: fields[i].strip() if i < len(fields) else ""
                    for i, name in enumerate(header) if name in ("XX", "YY", "ZZ", "Dia", "STEP", "DEATH")}
        row = dict(code=code, symbol=symbol, code_column_zero_based=order, features=features)
        if symbol == "B":
            if order == 0:
                require(not axes, "more than one order-0 primary")
                axis_path, bearer, parent_path = [], None, None
            else:
                require(order - 1 in axis_by_order, "lateral axis has no visible parent")
                parent = axis_by_order[order - 1]
                bearer = len(parent["own_E_rows"])
                require(bearer > 0, "child has no preceding bearer E")
                parent_path = parent["axis_path"]
                key = (tuple(parent_path), bearer)
                child_counts[key] += 1
                axis_path = parent_path + [bearer, child_counts[key]]
            axis = dict(axis_path=axis_path, branching_order=order, parent_axis_path=parent_path,
                        bearer_preceding_E_ordinal=bearer, source_code=code,
                        raw_DEATH=features["DEATH"], own_E_rows=[], own_U_rows=[], own_C_rows=[], own_Z_rows=[])
            axes.append(axis)
            axis_by_order[order] = axis
            for deeper in list(axis_by_order):
                if deeper > order:
                    del axis_by_order[deeper]
        elif symbol != "P":
            require(order in axis_by_order, "row has no owning visible axis")
            axis = axis_by_order[order]
            key = f"own_{symbol}_rows"
            if key in axis:
                axis[key].append(row)
        rows.append(row)
    for axis in axes:
        axis["own_E_count"] = len(axis["own_E_rows"])
        axis["own_U_count"] = len(axis["own_U_rows"])
        axis["U_observation"] = "exported_rows" if any(c["symbol"] == "U" for c in classes) else "level_not_exported_no_GU_inference"
    return dict(declared_classes=classes, raw_symbol_counts=dict(sorted(counts.items())), axes=axes, rows=rows)


def opf_observation(path):
    root = ET.parse(path).getroot()
    local = lambda element: element.tag.split("}")[-1].lower()
    axes = []

    def visit(element, parent_axis=None):
        axis = parent_axis
        if local(element) == "branch" and element.attrib.get("scale") == "2":
            axis = dict(raw_axis_ordinal=len(axes) + 1,
                        parent_raw_axis_ordinal=None if parent_axis is None else parent_axis["raw_axis_ordinal"],
                        branching_order=0 if parent_axis is None else parent_axis["branching_order"] + 1,
                        raw_class=element.attrib.get("class"), own_exported_branches=[])
            axes.append(axis)
        if local(element) == "branch" and axis is not None:
            axis["own_exported_branches"].append({
                "raw_scale": element.attrib.get("scale"),
                "direct_features": {local(child): (child.text or "").strip() for child in element
                                    if local(child) in ("phyage", "step", "topoid")},
            })
        for child in element:
            visit(child, axis)
    visit(root)
    return dict(axes=axes, interpretation="Literal OPF branch scales/features only; absent GU records are not reconstructed.")


def replay_prior_summaries(roots):
    records, guards = [], {}
    for root in roots:
        paths = sorted(root.glob('*/run-*/derived/summary.json'))
        require(len(paths) == 4, 'expected four retained summaries per prior cohort')
        for path in paths:
            manifest_path = path.parents[1] / 'manifest.json'
            manifest = json.loads(manifest_path.read_text())
            files = {Path(row['path']).suffix.lower(): manifest_path.parent / row['path'] for row in manifest['raw_outputs']}
            regenerated = preflight.summarize_mtg.summarize_mtg(files['.mtg'], files['.opf'])
            data = (json.dumps(regenerated,ensure_ascii=False,indent=2,sort_keys=True)+'\n').encode('utf-8')
            require(data == path.read_bytes(), 'prior summary replay is not byte-identical')
            records.append(dict(cohort=root.name, summary=str(path), summary_sha256=sha(path),
                                raw_mtg_sha256=sha(files['.mtg']), raw_opf_sha256=sha(files['.opf']), byte_identical=True))
            guards.update({str(p): sha(p) for p in (path,manifest_path,files['.mtg'],files['.opf'])})
    return dict(schema_version=1, summarizer_sha256=sha(Path(preflight.summarize_mtg.__file__)),
                summary_count=len(records), all_byte_identical=True, summaries=records), guards


def run(args):
    protocol_path = args.protocol.resolve(strict=True)
    require(sha(protocol_path) == args.protocol_sha256, "protocol differs from explicit pin")
    protocol = read_toml(protocol_path)
    require(protocol["amendment_id"] == "global-u-level-mask-authored-controls-v1"
            and protocol["status"] == "frozen_before_capture", "wrong frozen amendment")
    require(protocol["topology_simplification"] == protocol["geometry_simplification"] == 0
            and protocol["simulation_repeats"] == 2 and protocol["stage"] == 3
            and protocol["seed"] == 1, "unexpected prospective controls")
    require(sha(DOCKER / "run_case.py") == protocol["producer_sha256"]
            and sha(DOCKER / "run_case.sh") == protocol["wrapper_sha256"], "producer/wrapper drift")
    require(sha(Path(preflight.__file__)) == args.auditor_sha256, "auditor differs from explicit pin")
    require(sha(Path(preflight.summarize_mtg.__file__)) == args.summarizer_sha256, "summarizer differs from explicit pin")
    require(sha(PACKAGE / protocol["base_input"]) == protocol["base_input_sha256"], "authored base changed")
    cases, guards = [], {str(protocol_path): sha(protocol_path), str(Path(__file__).resolve()): sha(Path(__file__))}
    for case in protocol["cases"]:
        definition_path = protocol_path.parent / case["definition"]
        fpa_path = protocol_path.parent / case["fpa"]
        require(sha(definition_path) == case["definition_sha256"] and sha(fpa_path) == case["fpa_sha256"], "case/FPA drift")
        definition = read_toml(definition_path)
        require(definition["case_name"] == case["case_name"] and definition["age"] == 3 and definition["seed"] == 1
                and definition["topology_simplification"] == definition["geometry_simplification"] == 0
                and definition["output_modes"] == protocol["output_modes"], "definition differs from protocol")
        cases.append((case, definition, fpa_path))
        guards.update({str(path): sha(path) for path in (definition_path, fpa_path)})
    require(len(cases) == 2, "expected two controls")
    first, second = [fpa.read_text().splitlines() for _, _, fpa in cases]
    require([(i + 1, a, b) for i, (a, b) in enumerate(zip(first, second, strict=True)) if a != b]
            == [(13, "0 2 1 1 2 1", "0 2 1 1 2 2")], "pair contrast changed")
    if args.plan_only:
        return dict(status="frozen_plan_validated_no_simulation", protocol_sha256=args.protocol_sha256, cases=[c[0]["case_name"] for c in cases])
    destination, evidence = args.output_root.resolve(), args.evidence_directory.resolve(strict=True)
    require(not destination.exists(), "audit destination already exists")
    require(not destination.is_relative_to(args.capture_root.resolve())
            and not destination.is_relative_to(args.input_root.resolve()), "audit destination overlaps inputs")
    public_paths = [evidence / name for name in ("global-u-mask-observations.json", "global-u-mask-provenance.json",
                                               "global-u-mask-prior-summary-replay.json")]
    require(not any(path.exists() for path in public_paths), "public evidence already exists")
    prior_replay, prior_guards = replay_prior_summaries([
        args.capture_root.resolve().parent/'legacy', args.capture_root.resolve().parent/'legacy-unsimplified'])
    destination.mkdir(parents=True)
    records, chain_guards = [], prior_guards
    try:
        for case, definition, _ in cases:
            root = args.capture_root.resolve(strict=True) / case["case_name"]
            manifests = [root / f"run-{n}/manifest.json" for n in (1, 2)]
            summaries = []
            for path in manifests:
                manifest = json.loads(path.read_text())
                require(manifest["case"]["definition_sha256"] == case["definition_sha256"]
                        and manifest["case"]["case_name"] == case["case_name"]
                        and manifest["case"]["source_bundle"] == definition["source_bundle"]
                        and manifest["case"]["output_prefix"] == definition["output_prefix"]
                        and manifest["case"]["bundle_files"] == definition["bundle_files"], "captured case definition drift")
                files = {Path(row["path"]).suffix.lower(): path.parent / row["path"] for row in manifest["raw_outputs"]}
                summary_path = destination/'derived'/case['case_name']/path.parent.name/'summary.json'
                summary_path.parent.mkdir(parents=True)
                write_json(summary_path, preflight.summarize_mtg.summarize_mtg(files['.mtg'],files['.opf']))
                summaries.append(summary_path)
            inputs = destination / "inputs" / case["case_name"]
            inputs.mkdir(parents=True)
            shutil.copyfile(summaries[0], inputs / "seed-1.json")
            index = inputs / "index.toml"
            index.write_text('schema_version = 1\nkind = "legacy"\ncase_name = ' + json.dumps(case["case_name"])
                             + '\nfiles = ["seed-1.json"]\n', encoding="utf-8")
            receipt, samples = preflight.audit_ensemble(index, manifests, args.input_root,
                parameter_file=definition["fpa"], age=3, fpa_sha256=case["fpa_sha256"], bundle_sha256=case["bundle_sha256"],
                gaspp_sha256=protocol["reference_binary_sha256"], image_sha256=protocol["reference_image_id"],
                runtime_sha256=protocol["reference_runtime_sha256"], producer_sha256=protocol["producer_sha256"],
                output_modes=protocol["output_modes"], runs_per_seed=2, topology_simplification=0, geometry_simplification=0)
            observations, opfs, statuses = [], [], []
            for path, summary_path in zip(manifests, summaries, strict=True):
                manifest = json.loads(path.read_text())
                files = {Path(row["path"]).suffix.lower(): path.parent / row["path"] for row in manifest["raw_outputs"]}
                summary = json.loads(summary_path.read_text())
                require(json.dumps(preflight.summarize_mtg.summarize_mtg(files['.mtg'], files['.opf']), sort_keys=True)
                        == json.dumps(summary, sort_keys=True), "derived summary differs from raw-only recomputation")
                observations.append(mtg_observation(files['.mtg']))
                opfs.append(opf_observation(files['.opf']))
                statuses.append(dict(raw_exit_status=manifest["execution"]["raw_exit_status"],
                                     harness_exit_status=int((path.parent / "harness_exit_status.txt").read_text()),
                                     manifest_sha256=sha(path), derived_summary=str(summary_path),
                                     derived_summary_sha256=sha(summary_path),
                                     original_summary_status_sha256=sha(path.parent/'derived/summary-status.json')))
                chain_guards[str(summary_path)] = sha(summary_path)
            require(observations[0] == observations[1] and opfs[0] == opfs[1], "repeated direct observations differ")
            authenticated = destination / "authenticated" / case["case_name"]
            preflight.export_index(receipt, samples, authenticated)
            chain_guards.update(receipt["verified_file_sha256"])
            chain_guards.update(receipt["tool_sha256"])
            observation = observations[0]
            primaries = [axis for axis in observation['axes'] if axis['branching_order'] == 0]
            children = [axis for axis in observation['axes'] if axis['branching_order'] == 1]
            valid = len(observation['axes']) == 2 and len(primaries) == len(children) == 1
            if valid:
                primary, child = primaries[0], children[0]
                valid = (primary['axis_path'] == [] and primary['own_E_count'] == 1
                         and child['parent_axis_path'] == [] and child['bearer_preceding_E_ordinal'] == 1
                         and child['axis_path'] == [1, 1] and child['own_E_count'] == case['expected_child_growth_units'])
            records.append(dict(case_name=case['case_name'], expected_child_growth_units=case['expected_child_growth_units'],
                prerequisites_valid=valid, mtg=observation, opf=opfs[0], runs=statuses,
                authenticated_index=str(authenticated/'index.toml'), authenticated_index_sha256=sha(authenticated/'index.toml'),
                provenance_receipt=str(authenticated/'provenance.json'), provenance_receipt_sha256=sha(authenticated/'provenance.json')))
        valid = all(record['prerequisites_valid'] for record in records)
        if valid:
            control, variant = records
            primary_control, child_control = control['mtg']['axes']
            primary_variant, child_variant = variant['mtg']['axes']
            observed_mask = (not any(c['symbol'] == 'U' for c in control['mtg']['declared_classes'])
                and primary_control['own_U_count'] == child_control['own_U_count'] == 0
                and any(c['symbol'] == 'U' for c in variant['mtg']['declared_classes'])
                and primary_variant['own_U_count'] == 1 and child_variant['own_U_count'] == 2)
            p0 = [row['features']['STEP'] for row in primary_control['own_U_rows']]
            p1 = [row['features']['STEP'] for row in primary_variant['own_U_rows']]
            primary = dict(own_E_count_unchanged=primary_control['own_E_count'] == primary_variant['own_E_count'],
                raw_E_rows_unchanged=primary_control['own_E_rows'] == primary_variant['own_E_rows'],
                U_STEP_control=p0, U_STEP_variant=p1,
                U_STEP_comparison='equal' if p0 and p1 and p0 == p1 else 'different' if p0 and p1 else 'unavailable_exported_level_missing')
        else:
            observed_mask, primary = None, None
        result = dict(schema_version=1, status='discriminator_valid' if valid else 'discriminator_invalid',
            global_U_mask_supported_in_this_control=observed_mask, protocol_sha256=args.protocol_sha256,
            primary_comparison=primary, cases=records,
            limits=['Only the declared deterministic U contrast is tested; no general C/Z mask or hidden-axis rule established.',
                    'Source timing is a predeclared prediction; observed output is not an internal event trace.',
                    'Missing U/OPF decomposition records are not evidence that logical growth units are absent.',
                    'No Julia simulation, model edit, parameter adjustment, geometry acceptance, distribution or holdout claim.'])
        require(all(sha(Path(path)) == value for path, value in {**guards, **chain_guards}.items()), 'inputs/tools changed during audit')
        provenance = dict(schema_version=1, status='authenticated', guard_sha256=guards,
            tool_sha256={str(DOCKER/name): sha(DOCKER/name) for name in ('audit_ensemble_provenance.py','run_case.py','run_case.sh')},
            no_simulators_launched=True, raw_logs_outputs_and_source_inputs_unchanged=True,
            summarizer_sha256=args.summarizer_sha256, prior_summaries_replayed_byte_identically=prior_replay['summary_count'],
            initial_summary_errors_preserved='Capture derived/summary-status.json files remain untouched; new summaries are separate offline products.',
            observations_sha256=hashlib.sha256((json.dumps(result,indent=2,sort_keys=True)+'\n').encode()).hexdigest(),
            reproduce_argv=[sys.executable,str(Path(__file__).resolve()),*sys.argv[1:]])
        write_json(destination/'global-u-mask-observations.json',result)
        write_json(destination/'global-u-mask-provenance.json',provenance)
        write_json(destination/'global-u-mask-prior-summary-replay.json',prior_replay)
        require(not any(path.exists() for path in public_paths), 'public evidence appeared during audit')
        for path in public_paths:
            shutil.copyfile(destination/path.name,path)
        return dict(status=result['status'], global_U_mask_supported_in_this_control=observed_mask,
                    observations=str(public_paths[0]), observations_sha256=sha(public_paths[0]))
    except BaseException:
        shutil.rmtree(destination)
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--protocol',type=Path,default=PACKAGE/'reference/legacy/par3-contract-amendment4.toml')
    for name in ('capture-root','input-root','output-root','evidence-directory'):
        parser.add_argument('--'+name,type=Path,required=True)
    parser.add_argument('--protocol-sha256',required=True)
    parser.add_argument('--auditor-sha256',required=True)
    parser.add_argument('--summarizer-sha256',required=True)
    parser.add_argument('--plan-only',action='store_true')
    args = parser.parse_args()
    try:
        result = run(args)
    except (OSError,ValueError,KeyError,preflight.AuditError,ET.ParseError) as error:
        print(f'global U-mask audit failed: {error}',file=sys.stderr)
        return 1
    print(json.dumps(result,sort_keys=True))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
