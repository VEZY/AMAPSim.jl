#!/usr/bin/env python3
"""Publish a new independent-C++ fixture ledger from reviewed raw captures.

The only scientific inputs are the producer's JSONL, its exact capture manifest,
and the authored FPA identified by that manifest. Each repeat is independently
projected by the raw-only extractor. Julia expectations and comparison reports
are never inputs. The destination must be new; this tool cannot update fixtures
or add comparison exceptions.
"""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import shutil
import sys
import tempfile
import tomllib
from typing import Any

VERSION = 1
# The PAR-2 baseline is the nested source corpus, not its different outer copy.
# Pin the whole inventory, beyond the four files carrying observer anchors.
REVIEWED_SOURCE_TREE_SHA256 = "30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273"
REPOSITORY = Path(__file__).resolve().parents[1]
PRODUCER = Path("reference/legacy/cpp/capture_mechanisms.py")
EXTRACTOR = Path("reference/legacy/cpp/extract_mechanisms.py")
HEADER = Path("reference/legacy/cpp/oracle_trace.hpp")
PROVENANCE_FIELDS = (
    "source_tree_sha256", "instrumented_source_tree_sha256", "binary_sha256",
    "instrumentation_sha256", "compiler", "platform", "source_revision", "image_sha256",
)
SCOPE = (
    "Authored synthetic FPA; independent historical C++ source observations of "
    "ordered mechanism events, final live-axis counts and topology, and native "
    "float geometry. This is distinct from the archived executable and does not "
    "establish biological calibration or global AMAPsim parity."
)


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def load_tool(name: str, relative: Path) -> Any:
    spec = importlib.util.spec_from_file_location(name, REPOSITORY / relative)
    if spec is None or spec.loader is None:
        raise ValueError(f"cannot load reviewed tool: {relative}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def real_file(root: Path, relative: str) -> Path:
    """Confine raw paths without allowing symlinks or parent traversal."""
    if not isinstance(relative, str) or not relative or "\\" in relative:
        raise ValueError("capture path must be a nonempty portable relative path")
    parts = relative.split("/")
    if relative.startswith("/") or any(part in ("", ".", "..") for part in parts):
        raise ValueError("capture path must be normalized and relative")
    path = root
    for part in parts:
        path /= part
        if path.is_symlink():
            raise ValueError("capture path must not traverse a symbolic link")
    if not path.is_file():
        raise ValueError(f"missing capture file: {path}")
    return path


def check_hash(value: Any, expected: str, context: str) -> None:
    if value != expected:
        raise ValueError(f"{context} does not identify the retained current bytes")


def check_build(build_bytes: bytes, producer: Any, extractor: Any) -> dict[str, Any]:
    build = extractor.load_json(build_bytes)
    if build.get("schema_version") != 1:
        raise ValueError("unsupported build manifest")
    check_hash(build.get("producer_sha256"), digest((REPOSITORY / PRODUCER).read_bytes()), "build producer")
    check_hash(build.get("instrumentation_sha256"), digest((REPOSITORY / HEADER).read_bytes()), "build instrumentation")
    if producer.VERSION != 6 or extractor.VERSION != 2:
        raise ValueError("this publisher requires the reviewed v6 producer and v2 extractor")
    if build.get("image_sha256") != producer.IMAGE or build.get("platform") != "linux/arm64":
        raise ValueError("build must use the reviewed image and platform")
    if build.get("source_tree_sha256") != REVIEWED_SOURCE_TREE_SHA256:
        raise ValueError("build differs from the reviewed complete historical source baseline")
    for field, inventory in (("source_tree_sha256", "source_inventory"), ("instrumented_source_tree_sha256", "observed_source_inventory")):
        if producer.tree_hash(build[inventory]) != build[field]:
            raise ValueError("build source inventory differs from its declared tree hash")
    for field in PROVENANCE_FIELDS:
        if not isinstance(build.get(field), str) or not build[field].strip():
            raise ValueError(f"missing build provenance: {field}")
    return build


def prepare_case(case_root: Path, case_name: str, build_bytes: bytes, build: dict[str, Any], producer: Any, extractor: Any) -> dict[str, bytes]:
    capture_path = real_file(case_root, "capture-manifest.json")
    capture_bytes = capture_path.read_bytes()
    capture = extractor.load_json(capture_bytes)
    if capture.get("schema_version") != 1 or capture.get("oracle") != "native_cpp_instrumented_source":
        raise ValueError(f"{case_name}: unsupported capture identity")
    check_hash(capture.get("build_manifest_sha256"), digest(build_bytes), "capture build")
    for field in (*PROVENANCE_FIELDS, "producer_sha256", "compatibility_source_patches"):
        if capture.get(field) != build.get(field):
            raise ValueError(f"{case_name}: capture/build provenance differs at {field}")
    input_path = Path(capture.get("parameter_path", ""))
    if not input_path.is_absolute() or input_path.is_symlink() or not input_path.is_file():
        raise ValueError(f"{case_name}: authored input must be an existing absolute regular path")
    input_bytes = input_path.read_bytes()
    if not input_bytes or input_bytes.splitlines()[0] != b"#AMAPSIM parameter file Version 2":
        raise ValueError(f"{case_name}: input must be an AMAPsim version-2 FPA")
    check_hash(capture.get("parameter_sha256"), digest(input_bytes), "capture parameter")
    runs = capture.get("runs")
    if not isinstance(runs, list) or len(runs) != 2:
        raise ValueError(f"{case_name}: exactly two independent runs are required")
    files = {"input.fpa": input_bytes, "capture-manifest.json": capture_bytes}
    raw_paths = []
    expected_payloads = []
    capture_rows = []
    for run_id, run in enumerate(runs, 1):
        if run.get("run_id") != run_id or run.get("gaspp_exit_status") != 1 or run.get("harness_exit_status") != 0:
            raise ValueError(f"{case_name}: preserve raw status1 and successful harness for each ordered run")
        if run.get("sanitizer_status") not in ("not_run", "clean"):
            raise ValueError(f"{case_name}: diagnostics require review before publishing")
        raw_path = real_file(case_root, run.get("path"))
        raw_paths.append(raw_path)
        raw_bytes = raw_path.read_bytes()
        check_hash(run.get("sha256"), digest(raw_bytes), "raw capture")
        rows = [extractor.load_json(line) for line in raw_bytes.splitlines()]
        producer.validate_capture_rows(rows, capture["stage"], capture["geometry"])
        if run.get("record_count") != len(rows):
            raise ValueError(f"{case_name}: raw record count mismatch")
        expected = extractor.extract(raw_bytes, capture_bytes, input_kind="authored_synthetic")
        payload = extractor.toml_bytes(expected)
        if tomllib.loads(payload.decode("utf-8")) != expected:
            raise ValueError(f"{case_name}: extractor TOML did not round-trip")
        expected_payloads.append(payload)
        files[f"run-{run_id}.jsonl"] = raw_bytes
        capture_rows.append({
            "run_id": run_id, "path": f"run-{run_id}.jsonl", "sha256": digest(raw_bytes),
            "normalized_sha256": digest(payload), "gaspp_exit_status": 1,
            "harness_exit_status": 0, "classification": "success_with_validated_status_1",
            "sanitizer_status": run["sanitizer_status"],
        })
    if raw_paths[0] == raw_paths[1] or files["run-1.jsonl"] != files["run-2.jsonl"]:
        raise ValueError(f"{case_name}: repeats must be distinct files with identical raw observations")
    if expected_payloads[0] != expected_payloads[1]:
        raise ValueError(f"{case_name}: independent extraction of repeats differs")
    files["expected.toml"] = expected_payloads[0]
    provenance = {field: capture[field] for field in PROVENANCE_FIELDS}
    provenance["image_sha256"] = provenance["image_sha256"].removeprefix("sha256:")
    provenance["build_manifest_sha256"] = digest(build_bytes)
    fixture = {
        "schema_version": 1, "case_name": case_name, "input_kind": "authored_synthetic",
        "oracle_kind": "native_cpp_instrumented_source", "scope": SCOPE,
        "input": {"path": "input.fpa", "sha256": digest(input_bytes), "format_version": 2},
        "expected": {"path": "expected.toml", "sha256": digest(files["expected.toml"]), "schema_version": 1},
        "producer": {"path": PRODUCER.as_posix(), "sha256": digest((REPOSITORY / PRODUCER).read_bytes()), "version": str(producer.VERSION)},
        "extractor": {"path": EXTRACTOR.as_posix(), "sha256": digest((REPOSITORY / EXTRACTOR).read_bytes()), "version": str(extractor.VERSION)},
        "producer_capture": {"path": "capture-manifest.json", "sha256": digest(capture_bytes)},
        "provenance": provenance, "captures": capture_rows,
        "observables": extractor.declarations(expected),
    }
    files["fixture.toml"] = extractor.toml_bytes(fixture)
    return files


def publish(capture_root: Path, build_manifest: Path, destination: Path, case_names: list[str]) -> dict[str, Any]:
    if not case_names or len(set(case_names)) != len(case_names):
        raise ValueError("case selection must be nonempty and unique")
    if any(not re.fullmatch(r"[a-z0-9][a-z0-9_-]*", name) for name in case_names):
        raise ValueError("case names must be portable lowercase identifiers")
    if destination.exists() or destination.is_symlink():
        raise ValueError("fixture destination must be new; published bytes are immutable")
    capture_root = capture_root.resolve(strict=True)
    build_manifest = build_manifest.resolve(strict=True)
    # Resolve existing ancestors too: a symlinked parent must not redirect a
    # nominally separate output into the read-only capture or build evidence.
    destination = destination.resolve()
    if destination.is_relative_to(capture_root) or destination.is_relative_to(build_manifest.parent):
        raise ValueError("fixture destination must not modify capture/build evidence")
    producer = load_tool("cpp_fixture_producer", PRODUCER)
    extractor = load_tool("cpp_fixture_extractor", EXTRACTOR)
    producer_before = digest((REPOSITORY / PRODUCER).read_bytes())
    extractor_before = digest((REPOSITORY / EXTRACTOR).read_bytes())
    build_bytes = build_manifest.read_bytes()
    build = check_build(build_bytes, producer, extractor)
    prepared = {}
    for name in sorted(case_names):
        directory = capture_root / name
        if directory.is_symlink() or not directory.is_dir():
            raise ValueError(f"missing regular capture directory: {name}")
        prepared[name] = prepare_case(directory, name, build_bytes, build, producer, extractor)
    destination.parent.mkdir(parents=True, exist_ok=True)
    temporary = Path(tempfile.mkdtemp(prefix=".cpp-fixtures-", dir=destination.parent))
    try:
        index = {"schema_version": 1, "fixtures": []}
        registered = {"index.toml"}
        for name, files in prepared.items():
            case_root = temporary / name
            case_root.mkdir()
            for filename, data in files.items():
                (case_root / filename).write_bytes(data)
                registered.add(f"{name}/{filename}")
            index["fixtures"].append({"case_name": name, "manifest": f"{name}/fixture.toml", "manifest_sha256": digest(files["fixture.toml"])})
        (temporary / "index.toml").write_bytes(extractor.toml_bytes(index))
        actual = {path.relative_to(temporary).as_posix() for path in temporary.rglob("*") if path.is_file()}
        if actual != registered or any(path.is_symlink() for path in temporary.rglob("*")):
            raise ValueError("staged fixture inventory contains undeclared paths")
        if producer_before != digest((REPOSITORY / PRODUCER).read_bytes()) or extractor_before != digest((REPOSITORY / EXTRACTOR).read_bytes()):
            raise ValueError("producer or extractor changed while publishing")
        if destination.exists() or destination.is_symlink():
            raise ValueError("fixture destination appeared while publishing")
        temporary.rename(destination)
        return {"schema_version": 1, "publisher_version": VERSION, "fixture_count": len(prepared), "file_count": len(registered), "index_sha256": digest((destination / "index.toml").read_bytes()), "output_root": str(destination), "producer_sha256": producer_before, "extractor_sha256": extractor_before}
    finally:
        if temporary.exists():
            shutil.rmtree(temporary)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--capture-root", required=True, type=Path)
    parser.add_argument("--build-manifest", required=True, type=Path)
    parser.add_argument("--output-root", required=True, type=Path)
    parser.add_argument("--case", required=True, action="append", dest="case_names", help="explicit reviewed authored-synthetic case selection; repeat for each case")
    args = parser.parse_args()
    try:
        result = publish(args.capture_root, args.build_manifest, args.output_root, args.case_names)
    except (ValueError, OSError, json.JSONDecodeError) as error:
        print(f"fixture publication error: {error}", file=sys.stderr)
        return 1
    print(json.dumps(result, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
