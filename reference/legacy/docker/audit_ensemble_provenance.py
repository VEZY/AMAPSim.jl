#!/usr/bin/env python3
"""Close the archived-capture -> raw MTG -> schema-5 ensemble-summary chain.

This preflight does not simulate or evaluate scientific thresholds. It exports
the existing schema-1 legacy index and byte-identical summaries into a new
directory, with a separate hash receipt. Pins are supplied by the caller.
Bundle/runtime digests use SHA-256 of the compact, sorted JSON path->SHA map.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import sys
from pathlib import Path, PurePosixPath
from typing import Any

import audit_promotion as audit
import compare_runs
import run_case
import summarize_mtg


AuditError = audit.PromotionAuditError
VERSION = 2
MODE_FLAGS = {"linetree": "-g", "opf": "-gl", "mtg": "-a"}
MODE_PLUGINS = {"linetree": "libOutputLineTreeAmapsim.so", "opf": "libOutputOpf.so",
                "mtg": "libOutputMtgAmapsim.so"}


def require(condition: bool, message: str) -> None:
    if not condition:
        raise AuditError(message)


def digest_map(records: dict[str, str]) -> str:
    payload = json.dumps(records, sort_keys=True, separators=(",", ":")).encode("utf-8")
    return hashlib.sha256(payload).hexdigest()


def bundle_digest(records: list[dict[str, Any]]) -> str:
    indexed = audit.records_by_path(records, "staged_inputs")
    return digest_map({name: entry["sha256"] for name, entry in indexed.items()})


def runtime_digest(manifest: dict[str, Any]) -> str:
    binary = manifest.get("binary", {})
    inspection = binary.get("inspection", {})
    require(inspection.get("missing_libraries") == [], "runtime has missing libraries")
    targets = inspection.get("targets")
    require(isinstance(targets, list) and bool(targets), "runtime target inventory is missing")
    records = [target.get("artifact", {}) for target in targets]
    names = [target.get("name") for target in targets]
    required = {"gaspp", "libVitisCore.so.0", "libAmapSimMod.so.0", "libMIRScript.so.0"}
    required.update(MODE_PLUGINS[mode] for mode in manifest.get("case", {}).get("output_modes", [])
                    if mode in MODE_PLUGINS)
    require(len(names) == len(set(names)) and required.issubset(names), "runtime target closure is incomplete")
    records += inspection.get("resolved_libraries", [])
    mapping: dict[str, str] = {}
    for entry in records:
        name = entry.get("path")
        require(isinstance(name, str) and name.startswith("/"), "runtime path must be absolute")
        value = audit.require_sha256(entry.get("sha256"), "runtime SHA-256")
        require(name not in mapping or mapping[name] == value, "conflicting runtime file hashes")
        mapping[name] = value
    gaspp = binary.get("gaspp", {})
    require(mapping.get(gaspp.get("path")) == gaspp.get("sha256"), "gaspp target differs from binary record")
    return digest_map(mapping)


def relative_file(root: Path, name: str, context: str) -> Path:
    require(isinstance(name, str) and bool(name), f"{context} path must be nonempty")
    relative = PurePosixPath(name)
    require(not relative.is_absolute() and relative.as_posix() == name
            and not any(part in (".", "..") for part in relative.parts),
            f"{context} path must be normalized and relative")
    current = root.resolve(strict=True)
    for part in relative.parts:
        current /= part
        require(not current.is_symlink(), f"{context} symbolic links are not accepted")
    resolved = current.resolve(strict=True)
    require(resolved.is_relative_to(root.resolve(strict=True)) and resolved.is_file(),
            f"{context} must be a regular file below its root")
    return resolved


def verify_record(root: Path, entry: dict[str, Any], verified: dict[str, str]) -> Path:
    path = relative_file(root, entry.get("path"), "file record")
    audit.require_nonnegative_integer(entry.get("size_bytes"), "file size")
    expected = audit.require_sha256(entry.get("sha256"), "file SHA-256")
    require(path.stat().st_size == entry["size_bytes"] and audit.sha256_file(path) == expected,
            f"file differs from capture manifest: {path}")
    verified[str(path)] = expected
    return path


def audit_ensemble(index_path: Path, manifest_paths: list[Path], input_root: Path, *,
                   parameter_file: str, age: int, fpa_sha256: str, bundle_sha256: str,
                   gaspp_sha256: str, image_sha256: str, runtime_sha256: str,
                   output_modes: list[str], runs_per_seed: int = 1,
                   topology_simplification: int | None = None,
                   geometry_simplification: int | None = None,
                   producer_sha256: str | None = None) -> tuple[dict[str, Any], dict[str, bytes]]:
    """Read and validate all evidence; return receipt and immutable export bytes."""
    pins = {"fpa_sha256": fpa_sha256, "bundle_sha256": bundle_sha256,
            "gaspp_sha256": gaspp_sha256, "image_sha256": image_sha256.removeprefix("sha256:"),
            "runtime_sha256": runtime_sha256}
    if producer_sha256 is not None:
        pins["producer_sha256"] = producer_sha256
    for name, value in pins.items():
        audit.require_sha256(value, name)
    simplification = {"topology_simplification": topology_simplification,
                      "geometry_simplification": geometry_simplification}
    for name, value in simplification.items():
        require(value is None or type(value) is int and 0 <= value <= 3,
                f"{name} must be an integer in 0..3 or None")
    require(type(age) is int and age > 0 and type(runs_per_seed) is int and runs_per_seed > 0,
            "age and runs_per_seed must be positive integers")
    require(bool(output_modes) and len(set(output_modes)) == len(output_modes)
            and all(mode in MODE_FLAGS for mode in output_modes) and "mtg" in output_modes,
            "output_modes must be unique supported modes including mtg")
    input_root = input_root.resolve(strict=True)
    index_path = index_path.resolve(strict=True)
    index = audit.load_toml(index_path)
    require(set(index) == {"schema_version", "case_name", "kind", "files"}
            and type(index["schema_version"]) is int and index["schema_version"] == 1
            and index["kind"] == "legacy", "expected a schema-1 legacy ensemble index")
    require(isinstance(index["case_name"], str) and bool(index["case_name"]), "index case_name is empty")
    require(isinstance(index["files"], list) and bool(index["files"]), "index files are missing")
    verified = {str(index_path): audit.sha256_file(index_path)}
    summaries: dict[int, tuple[Path, dict, bytes]] = {}
    summary_paths: set[Path] = set()
    for name in index["files"]:
        path = relative_file(index_path.parent, name, "summary index")
        require(path not in summary_paths, "duplicate summary path")
        summary_paths.add(path)
        summary = audit.load_json(path)
        require(type(summary.get("schema_version")) is int and summary["schema_version"] == 5,
                "only legacy summary schema 5 is audited")
        metadata = summary.get("legacy_run", {})
        seed = audit.require_nonnegative_integer(metadata.get("seed"), "summary seed")
        require(seed not in summaries, "duplicate summary seed")
        require(metadata.get("parameter_file") == parameter_file and type(metadata.get("age")) is int
                and metadata["age"] == age,
                "summary parameter filename or age differs from caller declaration")
        data = path.read_bytes()
        verified[str(path)] = hashlib.sha256(data).hexdigest()
        summaries[seed] = path, summary, data
    captures: dict[int, list[dict[str, Any]]] = {}
    seen: set[Path] = set()
    seen_run_roots: set[Path] = set()
    protected = {str(input_root)}
    for supplied in manifest_paths:
        require(not supplied.is_symlink(), "symlinked capture manifest is not accepted")
        path = supplied.resolve(strict=True)
        require(path not in seen, "duplicate capture manifest")
        seen.add(path)
        require(path.parent not in seen_run_roots, "repeated capture manifests reuse the same run directory")
        seen_run_roots.add(path.parent)
        manifest = audit.load_json(path)
        verified[str(path)] = audit.sha256_file(path)
        protected.add(str(path.parent))
        require(type(manifest.get("schema_version")) is int and manifest["schema_version"] == 1,
                "unsupported capture manifest schema")
        case = manifest.get("case", {})
        seed = audit.require_nonnegative_integer(case.get("seed"), "capture seed")
        require(seed in summaries, "capture seed is absent from the summary index")
        require(case.get("fpa") == parameter_file and type(case.get("age")) is int and case["age"] == age,
                "capture parameter filename or age differs from caller declaration")
        require(case.get("output_modes") == output_modes, "capture output modes differ from declaration")
        for name, value in simplification.items():
            recorded = case.get(name)
            require(recorded is None if value is None else
                    type(recorded) is int and recorded == value,
                    f"capture {name} differs from explicit declaration")
        if producer_sha256 is not None:
            require(manifest.get("harness", {}).get("producer_sha256") == producer_sha256,
                    "capture producer differs from explicit pin")
        execution, validation = manifest.get("execution", {}), manifest.get("validation", {})
        status = execution.get("raw_exit_status")
        expected_class = {0: "success", 1: "success_with_validated_status_1"}
        require(type(status) is int and status in expected_class
                and manifest.get("classification") == expected_class[status], "capture is not a validated success")
        require(all(validation.get(key) is True for key in ("all_passed", "logs_acceptable", "libraries_acceptable")),
                "capture output/log/library validation did not pass")
        require(manifest.get("binary", {}).get("gaspp", {}).get("sha256") == pins["gaspp_sha256"],
                "gaspp differs from explicit pin")
        require(manifest.get("container", {}).get("docker", {}).get("image_id") == "sha256:" + pins["image_sha256"],
                "image differs from explicit pin")
        require(runtime_digest(manifest) == pins["runtime_sha256"], "runtime closure differs from explicit pin")
        expected_command = [manifest["binary"]["gaspp"]["path"], "/work/case/" + parameter_file,
                            str(age), str(seed), *(MODE_FLAGS[mode] for mode in output_modes),
                            *([] if topology_simplification is None else [f"-S{topology_simplification}"]),
                            *([] if geometry_simplification is None else [f"-s{geometry_simplification}"]),
                            "-o/outputs/raw/" + str(case.get("output_prefix"))]
        require(execution.get("command_argv") == expected_command and execution.get("working_directory") == "/work/case",
                "execution command differs from capture declaration")
        inputs = audit.records_by_path(manifest.get("staged_inputs"), "staged_inputs")
        require(parameter_file in inputs and inputs[parameter_file]["sha256"] == pins["fpa_sha256"],
                "FPA differs from explicit pin")
        require(bundle_digest(list(inputs.values())) == pins["bundle_sha256"], "input bundle differs from explicit pin")
        bundle = audit.resolve_within(input_root, case.get("source_bundle"), "source_bundle")
        require(bundle.is_dir(), "source bundle is not a directory")
        candidate = input_root
        for part in PurePosixPath(case['source_bundle']).parts:
            candidate /= part
            require(not candidate.is_symlink(), "symlinked source bundle is not accepted")
        for entry in inputs.values():
            verify_record(bundle, entry, verified)
        declared = case.get("bundle_files")
        if declared is None:
            require(not any(p.is_symlink() for p in bundle.rglob('*')), "symlinked bundle resource")
            declared = [p.relative_to(bundle).as_posix() for p in bundle.rglob('*') if p.is_file()]
        require(isinstance(declared, list) and len(declared) == len(set(declared))
                and set(declared) == set(inputs), "staged inputs differ from complete declared bundle")
        outputs = audit.records_by_path(manifest.get("raw_outputs"), "raw_outputs")
        resolved_outputs = {name: verify_record(path.parent, entry, verified) for name, entry in outputs.items()}
        mtgs = [target for target in resolved_outputs.values() if target.suffix.lower() == '.mtg']
        require(len(mtgs) == 1, "capture must contain exactly one raw MTG")
        for stream in ("stdout", "stderr"):
            verify_record(path.parent, execution.get(stream, {}), verified)
        logs = '\n'.join((path.parent / execution[stream]['path']).read_text(encoding='latin-1')
                         for stream in ('stdout', 'stderr')).lower()
        require(not any(marker in logs for marker in run_case.FATAL_LOG_PATTERNS),
                "captured logs contain a fatal marker")
        harness = relative_file(path.parent, 'harness_exit_status.txt', 'harness status')
        require(harness.read_text().strip() == '0', "capture harness did not exit successfully")
        verified[str(harness)] = audit.sha256_file(harness)
        captures.setdefault(seed, []).append({"manifest": path, "mtg": mtgs[0], "outputs": resolved_outputs})
    require(set(captures) == set(summaries), "every summary seed requires capture manifests")
    samples, rows = {}, []
    for seed, (path, summary, data) in sorted(summaries.items()):
        runs = captures[seed]
        require(len(runs) == runs_per_seed, f"seed {seed} does not have exactly {runs_per_seed} captures")
        matching = [run for run in runs if audit.sha256_file(run["mtg"]) == summary.get("source", {}).get("sha256")]
        require(bool(matching), "summary source MTG is not one of the authenticated captures")
        run = matching[0]
        companion = summary.get("companion_opf")
        opf = None
        if companion is not None:
            found = [target for target in run["outputs"].values()
                     if target.suffix.lower() == '.opf' and audit.sha256_file(target) == companion.get("sha256")]
            require(len(found) == 1, "summary companion OPF is not in its capture")
            opf = found[0]
        try:
            regenerated = summarize_mtg.summarize_mtg(run["mtg"], opf)
        except summarize_mtg.SummaryError as error:
            raise AuditError(f"cannot reproduce summary: {error}") from error
        require(json.dumps(regenerated, sort_keys=True) == json.dumps(summary, sort_keys=True),
                "schema-5 summary differs from independent raw-only recomputation")
        for other in runs:
            require(set(run['outputs']) == set(other['outputs']), "repeated raw-output inventories differ")
            for name, target in run['outputs'].items():
                if target.suffix.lower() != '.mtg':
                    require(verified[str(target)] == verified[str(other['outputs'][name])],
                            "repeated non-MTG raw outputs are not byte-identical")
            if run["mtg"].read_bytes() != other["mtg"].read_bytes():
                diagnostic = compare_runs.difference_diagnostic(run["mtg"], other["mtg"])
                require(diagnostic.get("content_after_timestamp", {}).get("identical") is True,
                        "repeated MTGs differ beyond the recognized timestamp")
        name = f"seed-{seed}.json"
        samples[name] = data
        rows.append({"seed": seed, "summary": str(path), "summary_sha256": verified[str(path)],
                     "export_path": name, "captures": [
                         {"manifest": str(item["manifest"]), "manifest_sha256": verified[str(item["manifest"])],
                          "raw_mtg": str(item["mtg"]), "raw_mtg_sha256": verified[str(item["mtg"])]}
                         for item in runs]})
    tools = [Path(__file__), Path(audit.__file__), Path(summarize_mtg.__file__),
             Path(compare_runs.__file__), Path(run_case.__file__)]
    report = {"schema_version": 1, "status": "validated", "scope": "archived executable provenance preflight; no scientific acceptance",
              "case_name": index["case_name"], "age": age, "parameter_file": parameter_file,
              "pins": pins, "runs_per_seed": runs_per_seed, "output_modes": output_modes,
              **{name: value for name, value in simplification.items() if value is not None},
              "input_index": str(index_path), "input_index_sha256": verified[str(index_path)],
              "samples": rows, "protected_roots": sorted(protected), "verified_file_sha256": verified,
              "tool_sha256": {str(tool.resolve()): audit.sha256_file(tool) for tool in tools},
              "digest_contract": "SHA256 of UTF-8 compact sorted JSON object mapping paths to lowercase SHA256 strings"}
    return report, samples


def export_index(report: dict[str, Any], samples: dict[str, bytes], destination: Path) -> None:
    destination = destination.resolve()
    require(not destination.exists(), "export destination already exists")
    for name in report['protected_roots']:
        require(not destination.is_relative_to(Path(name)), "export destination overlaps read-only evidence")
    for name, expected in {**report['verified_file_sha256'], **report['tool_sha256']}.items():
        require(audit.sha256_file(Path(name)) == expected, f"evidence changed before export: {name}")
    require(set(samples) == {row['export_path'] for row in report['samples']}, "export sample set differs from audit")
    for row in report['samples']:
        require(hashlib.sha256(samples[row['export_path']]).hexdigest() == row['summary_sha256'], "export bytes differ from audited summary")
    index = 'schema_version = 1\nkind = "legacy"\ncase_name = ' + json.dumps(report['case_name']) + '\nfiles = ' + json.dumps(list(samples)) + '\n'
    exported_report = report | {'exported_index_sha256': hashlib.sha256(index.encode('utf-8')).hexdigest()}
    destination.mkdir(parents=True, exist_ok=False)
    try:
        for name, data in samples.items():
            (destination / name).write_bytes(data)
        (destination / 'index.toml').write_text(index, encoding='utf-8')
        (destination / 'provenance.json').write_text(json.dumps(exported_report, indent=2, sort_keys=True) + '\n', encoding='utf-8')
    except BaseException:
        shutil.rmtree(destination)
        raise


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('legacy_index', type=Path)
    parser.add_argument('output_directory', type=Path)
    parser.add_argument('--capture-manifest', type=Path, action='append', required=True)
    parser.add_argument('--input-root', type=Path, required=True)
    parser.add_argument('--parameter-file', required=True)
    parser.add_argument('--age', type=int, required=True)
    parser.add_argument('--runs-per-seed', type=int, default=1)
    parser.add_argument('--output-modes', nargs='+', choices=tuple(MODE_FLAGS), required=True)
    parser.add_argument('--topology-simplification', type=int, choices=range(4))
    parser.add_argument('--geometry-simplification', type=int, choices=range(4))
    parser.add_argument('--producer-sha256')
    for pin in ('fpa', 'bundle', 'gaspp', 'image', 'runtime'):
        parser.add_argument(f'--{pin}-sha256', required=True)
    args = parser.parse_args(argv)
    try:
        report, samples = audit_ensemble(args.legacy_index, args.capture_manifest, args.input_root,
            parameter_file=args.parameter_file, age=args.age, fpa_sha256=args.fpa_sha256,
            bundle_sha256=args.bundle_sha256, gaspp_sha256=args.gaspp_sha256,
            image_sha256=args.image_sha256, runtime_sha256=args.runtime_sha256,
            output_modes=args.output_modes, runs_per_seed=args.runs_per_seed,
            topology_simplification=args.topology_simplification,
            geometry_simplification=args.geometry_simplification,
            producer_sha256=args.producer_sha256)
        export_index(report, samples, args.output_directory)
    except (AuditError, OSError, ValueError, TypeError, KeyError) as error:
        print(f'ensemble provenance audit failed: {error}', file=sys.stderr)
        return 1
    print(json.dumps({'status': 'validated', 'sample_count': len(samples), 'index': str(args.output_directory / 'index.toml')}))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
