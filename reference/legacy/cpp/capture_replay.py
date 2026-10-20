#!/usr/bin/env python3
"""Opt-in one-uniform survival replay of the pinned historical C++ source.

The original producer/header and all frozen fixtures remain unchanged. This
separate producer reuses their reviewed observer/ABI patches on an external copy,
then adds a tape hook, a Bernoulli observation and a strict completion check.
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

VERSION = 1
SOURCE_TREE_SHA256 = "30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273"
SOURCE_HASHES = {
    "VitisCore/mersenne.cpp": "20ae4dad93eb044184a0dd6fe23ae270b78af76646e1b9207f6447535f1bef22",
    "VitisCore/randomFct.cpp": "bbd40035fa20706e4f94ff4ccb1f5965d51f6e7884c91057ad5bfeb8c7b138d0",
}
HERE = Path(__file__).resolve().parent


def tape_value(path: Path) -> float:
    raw = path.read_bytes()
    if len(raw) > 127 or b"\0" in raw:
        raise ValueError("tape must contain one short ASCII number")
    tokens = raw.decode("ascii").split()
    if len(tokens) != 1:
        raise ValueError("tape requires exactly one value")
    value = float(tokens[0])
    if not math.isfinite(value) or not 0 <= value < 1:
        raise ValueError("uniform tape value must lie in [0,1)")
    return value


def replace_lines(text: str, old: str, new: str) -> str:
    variants = {old, old.replace("\n", "\r\n")}
    found = [candidate for candidate in variants if text.count(candidate)]
    if len(found) != 1 or text.count(found[0]) != 1:
        raise ValueError("replay observer anchor is not unique")
    replacement = new.replace("\n", "\r\n") if "\r\n" in found[0] else new
    return text.replace(found[0], replacement, 1)


def replay_patches(copied: Path) -> list[dict]:
    edits = []
    for name, transform in (
        ("VitisCore/mersenne.cpp", lambda text: replace_lines(
            text, "double TRandomMersenne::Random()\n\t{",
            "double TRandomMersenne::Random()\n\t{\n        double oracle_uniform_value;\n        if (oracle_uniform_replay_next(oracle_uniform_value)) return oracle_uniform_value;")),
        ("VitisCore/randomFct.cpp", lambda text: replace_lines(
            text, "if (t>=p)\n\t\treturn(0);\n\telse\n\t\treturn(1);",
            "if (t>=p) {\n        oracle_uniform_replay_bernoulli(p,t,0);\n        return(0);\n    } else {\n        oracle_uniform_replay_bernoulli(p,t,1);\n        return(1);\n    }")),
        ("gaspp.cpp", lambda text: legacy.replace_once(
            text, 'oracle_write("oracle_complete",',
            'oracle_uniform_replay_finish();\n        oracle_write("oracle_complete",')),
    ):
        path = copied / name
        raw = path.read_bytes()
        if name in SOURCE_HASHES and legacy.digest(raw) != SOURCE_HASHES[name]:
            raise ValueError(f"unreviewed replay source: {name}")
        changed = transform(raw.decode("latin-1")).encode("latin-1")
        path.write_bytes(changed)
        edits.append({"path": name, "before_sha256": legacy.digest(raw), "replay_sha256": legacy.digest(changed)})
    return edits


def validate_rows(rows: list[dict], stage: float, value: float) -> None:
    legacy.validate_capture_rows(rows, stage, False)
    draws = [row for row in rows if row["record_kind"] == "uniform_draw"]
    laws = [row for row in rows if row["record_kind"] == "bernoulli_draw"]
    completed = [row for row in rows if row["record_kind"] == "uniform_tape_complete"]
    if any(row["record_kind"] == "uniform_tape_error" for row in rows):
        raise ValueError("C++ tape reported failure")
    if len(draws) != 1 or draws[0].get("draw_index") != 1 or draws[0].get("value") != value:
        raise ValueError("one matching uniform draw is required")
    used = struct.unpack("f", struct.pack("f", value))[0]
    if len(laws) != 1 or laws[0].get("p") != 0.5 or laws[0].get("uniform_float") != used or laws[0].get("result") != int(used < 0.5):
        raise ValueError("one matching Bernoulli(p=.5) observation is required")
    if len(completed) != 1 or any(completed[0].get(key) != 1 for key in ("provided", "consumed", "bernoulli_count")):
        raise ValueError("strict tape completion is required")
    kinds = [row["record_kind"] for row in rows]
    if not kinds.index("bud_event_begin") < kinds.index("uniform_draw") < kinds.index("bernoulli_draw") < kinds.index("bud_event_end") < kinds.index("uniform_tape_complete") < kinds.index("oracle_complete"):
        raise ValueError("uniform consumption is not inside the observed growth dispatch")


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
    for name in ("oracle_trace.hpp", "uniform_replay.hpp"):
        shutil.copyfile(HERE / name, target / name)
    image = json.loads(subprocess.run(["docker", "image", "inspect", legacy.IMAGE], check=True, capture_output=True, text=True).stdout)[0]
    if image["Id"] != legacy.IMAGE or image["Architecture"] != "arm64" or image["Os"] != "linux":
        raise ValueError("compiler image differs from pinned GCC15.2 Linuxarm64")
    flags = ["-std=gnu++11", "-O0", "-g", "-fpermissive", "-DSTATIC_LIB", "-include", "/work/oracle_trace.hpp", "-include", "/work/uniform_replay.hpp", "-Wno-deprecated-declarations"]
    flags += [f"-I/work/src/{name}" for name in legacy.INCLUDES]
    flags += [f"/work/src/{name}" for name in legacy.SOURCES] + ["-o", "/work/gaspp-replay"]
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
        "schema_version": 1, "oracle": "native_cpp_uniform_replay_source", "producer_version": VERSION,
        "producer_sha256": legacy.digest(Path(__file__).read_bytes()),
        "historical_producer_sha256": legacy.digest((HERE / "capture_mechanisms.py").read_bytes()),
        "historical_header_sha256": legacy.digest((HERE / "oracle_trace.hpp").read_bytes()),
        "replay_header_sha256": legacy.digest((HERE / "uniform_replay.hpp").read_bytes()),
        "source_root": str(source), "source_tree_sha256": legacy.tree_hash(original),
        "source_inventory": original, "observed_source_inventory": observed,
        "instrumented_source_tree_sha256": legacy.tree_hash(observed), "observer_patches": observers,
        "compatibility_source_patches": compatibility, "replay_patches": patches,
        "compiler": compiler, "platform": "linux/arm64", "image_sha256": image["Id"],
        "compile_command": command, "compile_log_sha256": legacy.digest((target / "compile.log").read_bytes()),
        "binary_sha256": legacy.digest((target / "gaspp-replay").read_bytes()),
        "scientific_boundary": "One injected uniform and observed Bernoulli on instrumented source; not an archived-binary replay or distribution-equivalence test",
    }
    legacy.write_json(target / "build-manifest.json", manifest)
    print(json.dumps({"build_root": str(target), "binary_sha256": manifest["binary_sha256"]}))


def capture(args: argparse.Namespace) -> None:
    root = args.build_root.resolve()
    manifest_path = root / "build-manifest.json"
    manifest = json.loads(manifest_path.read_text())
    current = {
        "producer_sha256": Path(__file__), "historical_producer_sha256": HERE / "capture_mechanisms.py",
        "historical_header_sha256": HERE / "oracle_trace.hpp", "replay_header_sha256": HERE / "uniform_replay.hpp",
        "binary_sha256": root / "gaspp-replay",
    }
    if manifest.get("oracle") != "native_cpp_uniform_replay_source" or manifest.get("source_tree_sha256") != SOURCE_TREE_SHA256 or manifest.get("image_sha256") != legacy.IMAGE or manifest.get("platform") != "linux/arm64":
        raise ValueError("unreviewed replay oracle identity")
    if any(legacy.digest(path.read_bytes()) != manifest[key] for key, path in current.items()) or legacy.source_inventory(root / "src") != manifest["observed_source_inventory"]:
        raise ValueError("producer, hook, binary or observed source changed after build")
    parameter, tape, output = args.input.resolve(), args.uniform_tape.resolve(), args.output_root.resolve()
    value = tape_value(tape)
    if output.exists() or not math.isfinite(args.stage) or args.stage <= 0 or args.seed < 0:
        raise ValueError("new output directory, positive stage and nonnegative seed required")
    parameter_sha, tape_sha = legacy.digest(parameter.read_bytes()), legacy.digest(tape.read_bytes())
    output.mkdir(parents=True)
    shutil.copyfile(tape, output / "uniforms.txt")
    command = legacy.docker_prefix(legacy.IMAGE, [(root, "/build", True), (parameter.parent, "/input", True), (output, "/output", False)])
    command += ["env", legacy.IMAGE, "LC_ALL=C", "AMAPSIM_ORACLE_TRACE=/output/raw.jsonl", "AMAPSIM_ORACLE_GEOMETRY=0", "AMAPSIM_ORACLE_UNIFORM_TAPE=/output/uniforms.txt", "/build/gaspp-replay", f"/input/{parameter.name}", format(args.stage, ".17g"), str(args.seed), "-S0", "-s0", "-o/output/unused"]
    result = subprocess.run(command, capture_output=True, timeout=30)
    (output / "stdout.log").write_bytes(result.stdout)
    (output / "stderr.log").write_bytes(result.stderr)
    legacy.write_json(output / "process-status.json", {"process_exitcode": result.returncode, "termsignal": -result.returncode if result.returncode < 0 else 0, "validated": False, "command": command})
    if result.returncode != 1 or result.stderr:
        raise ValueError("source replay did not return clean historical status1; diagnostic capture retained")
    rows = [json.loads(line) for line in (output / "raw.jsonl").read_text().splitlines()]
    validate_rows(rows, args.stage, value)
    if legacy.digest(parameter.read_bytes()) != parameter_sha or legacy.digest(tape.read_bytes()) != tape_sha or legacy.digest((output / "uniforms.txt").read_bytes()) != tape_sha:
        raise ValueError("parameter or tape changed during capture")
    record = {
        "schema_version": 1, "oracle": manifest["oracle"], "producer_version": VERSION,
        "producer_sha256": manifest["producer_sha256"], "historical_producer_sha256": manifest["historical_producer_sha256"],
        "historical_header_sha256": manifest["historical_header_sha256"], "replay_header_sha256": manifest["replay_header_sha256"],
        "source_tree_sha256": manifest["source_tree_sha256"], "instrumented_source_tree_sha256": manifest["instrumented_source_tree_sha256"],
        "build_manifest_sha256": legacy.digest(manifest_path.read_bytes()), "binary_sha256": manifest["binary_sha256"],
        "image_sha256": manifest["image_sha256"], "compiler": manifest["compiler"], "platform": manifest["platform"],
        "parameter_sha256": parameter_sha, "stage": args.stage, "seed": args.seed,
        "uniform_tape_sha256": tape_sha, "uniform_value": value, "provided": 1, "consumed": 1,
        "geometry": False, "topology_simplification": 0, "geometry_simplification": 0,
        "raw_sha256": legacy.digest((output / "raw.jsonl").read_bytes()), "record_count": len(rows),
        "process_exitcode": 1, "termsignal": 0, "harness_exitcode": 0,
        "stdout_sha256": legacy.digest(result.stdout), "stderr_sha256": legacy.digest(result.stderr),
        "limitations": ["Injected uniform tests conditional architecture and the observed Bernoulli only", "No archived-binary identity or distribution validation", "No full semantic draw tape or geometry"],
    }
    legacy.write_json(output / "capture-manifest.json", record)
    legacy.write_json(output / "process-status.json", {"process_exitcode": 1, "termsignal": 0, "harness_exitcode": 0, "validated": True, "command": command})
    print(json.dumps({"output_root": str(output), "consumed": 1, "bernoulli_result": next(row["result"] for row in rows if row["record_kind"] == "bernoulli_draw")}))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="operation", required=True)
    make = sub.add_parser("build")
    make.add_argument("--source-root", required=True, type=Path)
    make.add_argument("--build-root", required=True, type=Path)
    run = sub.add_parser("capture")
    for name in ("build-root", "input", "uniform-tape", "output-root"):
        run.add_argument("--" + name, required=True, type=Path)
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
