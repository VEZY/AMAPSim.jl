#!/usr/bin/env python3
"""Opt-in initialization-only profile prefix record/replay of the pinned historical C++ source.

The original producer/header and all frozen fixtures remain unchanged. This
separate producer reuses their reviewed observer/ABI patches on an external copy,
then adds a tape hook, one initial negative-binomial observation and a deliberate checkpoint and a strict completion check.
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
import shutil
import struct
import subprocess
import sys

import capture_mechanisms as legacy
from capture_replay import replace_lines

VERSION = 1
SOURCE_TREE_SHA256 = "30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273"
SOURCE_HASHES = {
    "VitisCore/mersenne.cpp": "20ae4dad93eb044184a0dd6fe23ae270b78af76646e1b9207f6447535f1bef22",
    "VitisCore/randomFct.cpp": "bbd40035fa20706e4f94ff4ccb1f5965d51f6e7884c91057ad5bfeb8c7b138d0",
}
HERE = Path(__file__).resolve().parent


COLUMNS = ("event_index", "axis_id", "time", "gu_index_zero_based", "cycle_index_zero_based", "test_cursor_zero_based", "role_code", "law_code", "n", "p", "d", "trial_index", "value")
INTEGER_COLUMNS = {"event_index", "axis_id", "gu_index_zero_based", "cycle_index_zero_based", "test_cursor_zero_based", "role_code", "law_code", "d", "trial_index"}
CHECKPOINT_EXIT = 87
INPUT_SHA256 = {"rauh": "d6579b1543f80fe5be360996e776699c2397776dca85a3a574a3e0d7e903ff56", "merisier": "cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a"}


def record_value(path: Path) -> float:
    raw = path.read_bytes()
    if len(raw) > 127 or b"\0" in raw:
        raise ValueError("one short ASCII value required")
    tokens = raw.decode("ascii").split()
    if len(tokens) != 1:
        raise ValueError("one prescribed uniform required")
    value = float(tokens[0])
    if not math.isfinite(value) or not 0 <= value < 1:
        raise ValueError("uniform outside [0,1)")
    return value


def tape_row(path: Path) -> dict:
    raw = path.read_bytes()
    if len(raw) > 1023 or b"\0" in raw:
        raise ValueError("one short ASCII context row required")
    lines = [line for line in raw.decode("ascii").splitlines() if line.strip() and not line.lstrip().startswith("#")]
    if len(lines) != 1 or len(lines[0].split()) != 13:
        raise ValueError("exactly one thirteen-column row required")
    row = {key: (int(value) if key in INTEGER_COLUMNS else float(value)) for key, value in zip(COLUMNS, lines[0].split())}
    if any(not math.isfinite(value) for value in row.values()) or not 0 <= row["value"] < 1:
        raise ValueError("invalid context value")
    expected = dict(event_index=0, axis_id=1, time=0, gu_index_zero_based=-1, cycle_index_zero_based=-1, test_cursor_zero_based=-1, role_code=4, law_code=3, n=-1, p=1, d=0, trial_index=1)
    if any(row[key] != value for key, value in expected.items()):
        raise ValueError("unsupported initialization context")
    return row


def observe_initialization(text: str) -> str:
    start = text.index("this->noDifferentiationGu= binodec(")
    end = text.index("));", start) + 3
    call = text[start:end]
    if text.count(call) != 1:
        raise ValueError("initial nondifferentiation call is not unique")
    newline = "\r\n" if "\r\n" in call else "\n"
    before = "oracle_short_init_context(theBranc,theBud->birthTime,this->phyAgeRef,int(theBranc->getPlant()->getConfigData().cfg_topoSimp),int(theBranc->getPlant()->getConfigData().cfg_geoSimp));"
    return text.replace(call, before + newline + "\t" + call + newline + "\toracle_short_initialization_checkpoint(this->noDifferentiationGu);", 1)


def observe_negative(text: str) -> str:
    text = legacy.replace_once(text, "return binodecf (plt, -n, p, d);", "oracle_short_negative_begin(n,p,d);\n\t\treturn binodecf (plt, -n, p, d);")
    threshold = "cumul_threshold = (float)plt->getConfigData().getRandomGenerator()->Random();"
    text = legacy.replace_once(text, threshold, threshold + "\n    oracle_short_threshold(cumul_threshold);")
    return legacy.replace_once(text, "\t return i;", "\toracle_short_negative_end(parameter,probability,inf_bound,i);\n\t return i;")


def replay_patches(copied: Path) -> list[dict]:
    edits = []
    for name, transform in (
        ("VitisCore/mersenne.cpp", lambda text: replace_lines(text,
            "double TRandomMersenne::Random()\n\t{",
            "double TRandomMersenne::Random()\n\t{\n        double oracle_uniform_value;\n        if (oracle_short_replay_next(oracle_uniform_value)) return oracle_uniform_value;")),
        ("VitisCore/randomFct.cpp", observe_negative),
        ("VitisModels/AmapSimMod/GrowthEngineAMAP.cpp", observe_initialization),
    ):
        path = copied / name
        raw = path.read_bytes()
        if name in SOURCE_HASHES and legacy.digest(raw) != SOURCE_HASHES[name]:
            raise ValueError(f"unreviewed profile source: {name}")
        changed = transform(raw.decode("latin-1")).encode("latin-1")
        path.write_bytes(changed)
        edits.append({"path": name, "before_sha256": legacy.digest(raw), "replay_sha256": legacy.digest(changed)})
    return edits


def validate_prefix_rows(rows: list[dict], value: float, expected: dict | None = None) -> dict:
    kinds = ["initialization_context", "negative_binomial_begin", "initialization_draw_request", "initialization_draw", "negative_binomial_threshold", "negative_binomial_end", "initialization_checkpoint"]
    if [row.get("record_kind") for row in rows] != kinds or any(row.get("schema_version") != 1 for row in rows):
        raise ValueError("incomplete, unsupported or post-checkpoint prefix")
    context = dict(phase="initial_nondifferentiation", event_index=0, axis_id=1, time=0, gu_index_zero_based=-1, cycle_index_zero_based=-1, test_cursor_zero_based=-1, role_code=4, reference_age=0)
    for row in rows:
        if any(row.get(key) != wanted for key, wanted in context.items()) or any(isinstance(v, float) and not math.isfinite(v) for v in row.values()):
            raise ValueError("initial source context differs")
    draw, end, checkpoint = rows[3], rows[5], rows[6]
    law = dict(law_code=3, n=-1, p=1, d=0)
    for row in (rows[1], rows[2], draw, end, checkpoint):
        if any(row.get(key) != wanted for key, wanted in law.items()):
            raise ValueError("first source law differs")
    if rows[0].get("topology_simplification") != 0 or rows[0].get("geometry_simplification") != 0 or rows[0].get("growth_unit_available") is not False:
        raise ValueError("initialization scope differs")
    used = struct.unpack("f", struct.pack("f", value))[0]
    if draw.get("value") != value or draw.get("draw_index") != 1 or draw.get("trial_index") != 1 or rows[2].get("trial_index") != 1 or rows[4].get("uniform_float") != used or end.get("uniform_float") != used or end.get("success_parameter") != 1 or end.get("result") != 0:
        raise ValueError("negative binomial source threshold/result differs")
    if checkpoint.get("result") != end["result"] or checkpoint.get("uniform_count") != 1 or checkpoint.get("profile_completed") is not False or checkpoint.get("stage_reached") != 0 or checkpoint.get("event_count") != 0 or checkpoint.get("trial_index") != 1:
        raise ValueError("not the deliberate first-initialization checkpoint")
    projected = {key: draw[key] for key in COLUMNS}
    if expected is not None and projected != expected:
        raise ValueError("strict source replay differs from recorded context")
    return projected


def build(args: argparse.Namespace) -> None:
    protected = args.source_root.resolve()
    source = protected / "src" if (protected / "src/VitisCore").is_dir() else protected
    target = args.build_root.resolve()
    if target == protected or target.is_relative_to(protected) or target.exists():
        raise ValueError("build needs a new directory outside the original source tree")
    original = legacy.source_inventory(source)
    if legacy.tree_hash(original) != SOURCE_TREE_SHA256:
        raise ValueError("replay requires the pinned nested source30459")
    target.mkdir(parents=True)
    copied = target / "src"
    shutil.copytree(source, copied, ignore=shutil.ignore_patterns(".svn", ".deps", ".libs", "*.o", "*.lo", "*.la"))
    observers = legacy.instrument(source, copied)
    compatibility = legacy.compatibility(source, copied)
    patches = replay_patches(copied)
    for name in ("oracle_trace.hpp", "short_profile_replay.hpp"):
        shutil.copyfile(HERE / name, target / name)
    image = json.loads(subprocess.run(["docker", "image", "inspect", legacy.IMAGE], check=True, capture_output=True, text=True).stdout)[0]
    if image["Id"] != legacy.IMAGE or image["Architecture"] != "arm64" or image["Os"] != "linux":
        raise ValueError("compiler image differs from pinned GCC15.2 Linuxarm64")
    flags = ["-std=gnu++11", "-O0", "-g", "-fpermissive", "-DSTATIC_LIB", "-include", "/work/oracle_trace.hpp", "-include", "/work/short_profile_replay.hpp", "-Wno-deprecated-declarations"]
    flags += [f"-I/work/src/{name}" for name in legacy.INCLUDES]
    flags += [f"/work/src/{name}" for name in legacy.SOURCES] + ["-o", "/work/gaspp-short-profile-prefix"]
    command = legacy.docker_prefix(legacy.IMAGE, [(target, "/work", False)]) + ["g++", legacy.IMAGE, *flags]
    with (target / "compile.log").open("wb") as log:
        result = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT, timeout=180)
    if result.returncode:
        raise ValueError("replay compilation failed; compile.log retained")
    compiler = subprocess.run(legacy.docker_prefix(legacy.IMAGE, []) + ["g++", legacy.IMAGE, "--version"], check=True, capture_output=True, text=True).stdout
    if legacy.source_inventory(source) != original:
        raise ValueError("original source changed during compilation")
    observed = legacy.source_inventory(copied)
    manifest = {
        "schema_version": 1, "oracle": "native_cpp_initialization_prefix_source", "producer_version": VERSION,
        "producer_sha256": legacy.digest(Path(__file__).read_bytes()),
        "historical_producer_sha256": legacy.digest((HERE / "capture_mechanisms.py").read_bytes()),
        "historical_header_sha256": legacy.digest((HERE / "oracle_trace.hpp").read_bytes()),
        "replay_header_sha256": legacy.digest((HERE / "short_profile_replay.hpp").read_bytes()),
        "helper_producer_sha256": legacy.digest((HERE / "capture_replay.py").read_bytes()),
        "source_root": str(source), "source_tree_sha256": legacy.tree_hash(original),
        "source_inventory": original, "observed_source_inventory": observed,
        "instrumented_source_tree_sha256": legacy.tree_hash(observed), "observer_patches": observers,
        "compatibility_source_patches": compatibility, "replay_patches": patches,
        "compiler": compiler, "platform": "linux/arm64", "image_sha256": image["Id"],
        "compile_command": command, "compile_log_sha256": legacy.digest((target / "compile.log").read_bytes()),
        "binary_sha256": legacy.digest((target / "gaspp-short-profile-prefix").read_bytes()),
        "scientific_boundary": "First initial nondifferentiation negative law only; deliberate checkpoint before any growth event, not a completed plant",
    }
    legacy.write_json(target / "build-manifest.json", manifest)
    print(json.dumps({"build_root": str(target), "binary_sha256": manifest["binary_sha256"]}))


def capture(args: argparse.Namespace) -> None:
    root = args.build_root.resolve()
    manifest_path = root / "build-manifest.json"
    manifest = json.loads(manifest_path.read_text())
    current = {"producer_sha256": Path(__file__), "historical_producer_sha256": HERE / "capture_mechanisms.py", "historical_header_sha256": HERE / "oracle_trace.hpp", "replay_header_sha256": HERE / "short_profile_replay.hpp", "helper_producer_sha256": HERE / "capture_replay.py", "binary_sha256": root / "gaspp-short-profile-prefix"}
    if manifest.get("oracle") != "native_cpp_initialization_prefix_source" or manifest.get("source_tree_sha256") != SOURCE_TREE_SHA256 or manifest.get("image_sha256") != legacy.IMAGE or manifest.get("platform") != "linux/arm64":
        raise ValueError("unreviewed prefix oracle identity")
    if any(legacy.digest(path.read_bytes()) != manifest[key] for key, path in current.items()) or legacy.source_inventory(root / "src") != manifest["observed_source_inventory"]:
        raise ValueError("producer, header, binary or observed source changed")
    parameter, output = args.input.resolve(), args.output_root.resolve()
    if output.exists() or args.stage != 1 or args.seed != 1:
        raise ValueError("new output directory, requested stage1 and seed1 required")
    parameter_sha = legacy.digest(parameter.read_bytes())
    if parameter_sha not in INPUT_SHA256.values():
        raise ValueError("only the pinned unchanged authentic inputs are supported")
    profile = next(name for name, sha in INPUT_SHA256.items() if sha == parameter_sha)
    replay = args.operation == "replay"
    supplied = (args.uniform_tape if replay else args.uniform_values).resolve()
    expected = tape_row(supplied) if replay else None
    value = expected["value"] if replay else record_value(supplied)
    supplied_sha = legacy.digest(supplied.read_bytes())
    output.mkdir(parents=True)
    local_name = "uniforms.txt" if replay else "values.txt"
    shutil.copyfile(supplied, output / local_name)
    command = legacy.docker_prefix(legacy.IMAGE, [(root, "/build", True), (parameter.parent, "/input", True), (output, "/output", False)])
    variable = "AMAPSIM_ORACLE_SHORT_TAPE" if replay else "AMAPSIM_ORACLE_SHORT_VALUES"
    command += ["env", legacy.IMAGE, "LC_ALL=C", "AMAPSIM_ORACLE_TRACE=/output/raw.jsonl", "AMAPSIM_ORACLE_GEOMETRY=0", f"AMAPSIM_ORACLE_SHORT_MODE={args.operation}", f"{variable}=/output/{local_name}", "/build/gaspp-short-profile-prefix", f"/input/{parameter.name}", "1", "1", "-S0", "-s0", "-o/output/unused"]
    result = subprocess.run(command, capture_output=True, timeout=30)
    (output / "stdout.log").write_bytes(result.stdout)
    (output / "stderr.log").write_bytes(result.stderr)
    status = {"process_exitcode": result.returncode, "termsignal": -result.returncode if result.returncode < 0 else 0, "prefix_validated": False, "profile_completed": False, "command": command}
    legacy.write_json(output / "process-status.json", status)
    if result.returncode != CHECKPOINT_EXIT or result.stderr:
        raise ValueError("prefix did not reach clean deliberate checkpoint87; diagnostic retained")
    rows = [json.loads(line) for line in (output / "raw.jsonl").read_text().splitlines()]
    actual = validate_prefix_rows(rows, value, expected)
    if legacy.digest(parameter.read_bytes()) != parameter_sha or legacy.digest(supplied.read_bytes()) != supplied_sha or legacy.digest((output / local_name).read_bytes()) != supplied_sha:
        raise ValueError("input or supplied tape changed")
    if not replay:
        (output / "uniforms.txt").write_text("# " + " ".join(COLUMNS) + "\n" + " ".join(format(actual[key], ".17g") for key in COLUMNS) + "\n")
    record = {key: manifest[key] for key in ("oracle", "producer_version", "producer_sha256", "historical_producer_sha256", "historical_header_sha256", "replay_header_sha256", "helper_producer_sha256", "source_tree_sha256", "instrumented_source_tree_sha256", "binary_sha256", "image_sha256", "compiler", "platform")}
    record.update(schema_version=1, operation=args.operation, profile=profile, build_manifest_sha256=legacy.digest(manifest_path.read_bytes()), parameter_sha256=parameter_sha, requested_stage=1, seed=1, stage_reached=0, event_count=0, profile_completed=False, checkpoint_reached=True, prefix_validated=True, uniform_count=1, prescribed_values_sha256=supplied_sha if not replay else "not_applicable", uniform_tape_sha256=legacy.digest((output / "uniforms.txt").read_bytes()), raw_sha256=legacy.digest((output / "raw.jsonl").read_bytes()), record_count=len(rows), geometry=False, topology_simplification=0, geometry_simplification=0, process_exitcode=CHECKPOINT_EXIT, termsignal=0, harness_exitcode=0, stdout_sha256=legacy.digest(result.stdout), stderr_sha256=legacy.digest(result.stderr))
    legacy.write_json(output / "capture-manifest.json", record)
    status.update(prefix_validated=True, checkpoint_reached=True, stage_reached=0, event_count=0, harness_exitcode=0)
    legacy.write_json(output / "process-status.json", status)
    print(json.dumps({"output_root": str(output), "operation": args.operation, "prefix_validated": True, "profile_completed": False, "process_exitcode": CHECKPOINT_EXIT, "uniform_count": 1}))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="operation", required=True)
    make = sub.add_parser("build")
    make.add_argument("--source-root", required=True, type=Path)
    make.add_argument("--build-root", required=True, type=Path)
    for operation in ("record", "replay"):
        run = sub.add_parser(operation)
        for name in ("build-root", "input", "output-root"):
            run.add_argument("--" + name, required=True, type=Path)
        run.add_argument("--uniform-tape" if operation == "replay" else "--uniform-values", required=True, type=Path)
        run.add_argument("--stage", required=True, type=float)
        run.add_argument("--seed", required=True, type=int)
    args = parser.parse_args()
    try:
        (build if args.operation == "build" else capture)(args)
    except (ValueError, OSError, subprocess.SubprocessError, json.JSONDecodeError) as error:
        print(f"replay error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
