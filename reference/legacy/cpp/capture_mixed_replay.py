#!/usr/bin/env python3
"""Opt-in context-checked mixed-law microplant replay of the pinned historical C++ source.

The original producer/header and all frozen fixtures remain unchanged. This
separate producer reuses their reviewed observer/ABI patches on an external copy,
then adds a tape hook, mixed-law/context observations and a strict completion check.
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
INT_COLUMNS = {"event_index", "axis_id", "gu_index_zero_based", "cycle_index_zero_based", "test_cursor_zero_based", "role_code", "law_code", "d", "trial_index"}


def tape_rows(path: Path) -> list[dict]:
    raw = path.read_bytes()
    if len(raw) > 8191 or b"\0" in raw:
        raise ValueError("mixed tape must be short ASCII text")
    rows = []
    for line in raw.decode("ascii").splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        tokens = line.split()
        if len(tokens) != len(COLUMNS):
            raise ValueError("mixed tape needs exactly thirteen columns")
        row = {key: (int(value) if key in INT_COLUMNS else float(value)) for key, value in zip(COLUMNS, tokens)}
        if any(not math.isfinite(value) for value in row.values()) or row["event_index"] < 1 or row["axis_id"] < 1 or row["time"] <= 0 or row["gu_index_zero_based"] < 0 or row["cycle_index_zero_based"] < 0 or row["test_cursor_zero_based"] < -1 or not 0 <= row["value"] < 1 or row["p"] != .5 or row["d"] != 0:
            raise ValueError("invalid mixed tape value or context")
        if not ((row["role_code"] == 1 and row["law_code"] == 1 and row["n"] == 2 and row["trial_index"] in (1, 2)) or (row["role_code"] in (2, 3) and row["law_code"] == 2 and row["n"] == 1 and row["trial_index"] == 1)):
            raise ValueError("unsupported mixed tape law")
        rows.append(row)
    if not 1 <= len(rows) <= 64:
        raise ValueError("mixed tape requires one to sixty-four rows")
    return rows


def observe_mixed_random(text: str) -> str:
    text = replace_lines(text, "long bernouilli (Plant * plt, float p) /* proba */\n{\n\tfloat t;",
        "long bernouilli (Plant * plt, float p) /* proba */\n{\n\tfloat t;\n    oracle_mixed_bernoulli_begin(p);")
    text = replace_lines(text, "if (t>=p)\n\t\treturn(0);\n\telse\n\t\treturn(1);",
        "if (t>=p) {\n        oracle_mixed_bernoulli_result(p,t,0);\n        return(0);\n    } else {\n        oracle_mixed_bernoulli_result(p,t,1);\n        return(1);\n    }")
    text = replace_lines(text, "if (n>=0)\n\t{", "if (n>=0)\n\t{\n        oracle_mixed_binomial_begin(n,p,d);")
    return replace_lines(text, "\treturn (t+d);\n}", "\toracle_mixed_binomial_end(n,p,d,t,t+d);\n\treturn (t+d);\n}")


def observe_survival(text: str) -> str:
    lines = text.splitlines(keepends=True)
    for role, indent in ((2, "\t"), (3, "\t\t\t\t")):
        statement = indent + "theBud->death = (char)(1-bernouilli(theBranc->getPlant(), pbvie));"
        matching = [index for index, line in enumerate(lines) if line.rstrip("\r\n") == statement]
        if len(matching) != 1:
            raise ValueError("survival observer anchor is not unique")
        index = matching[0]
        ending = lines[index][len(statement):] or ("\r\n" if "\r\n" in text else "\n")
        lines[index] = indent + f"oracle_mixed_set_context({role},theBranc);" + ending + lines[index]
    return "".join(lines)


def replay_patches(copied: Path) -> list[dict]:
    edits = []
    for name, transform in (
        ("VitisCore/mersenne.cpp", lambda text: replace_lines(text,
            "double TRandomMersenne::Random()\n\t{",
            "double TRandomMersenne::Random()\n\t{\n        double oracle_uniform_value;\n        if (oracle_mixed_replay_next(oracle_uniform_value)) return oracle_uniform_value;")),
        ("VitisCore/randomFct.cpp", observe_mixed_random),
        ("VitisModels/AmapSimMod/Bud.cpp", lambda text: legacy.replace_once(text,
            "const long oracle_axis=oracle_axis_id(brancAMAP);",
            "const long oracle_axis=oracle_axis_id(brancAMAP);\n    oracle_mixed_event_begin(oracle_event_index,oracle_axis,Scheduler::instance()->getTopClock());")),
        ("VitisModels/AmapSimMod/CycleAMAP.cpp", lambda text: replace_lines(text,
            "\tPreformEntnNumber = binodec ((Plant*)theBranc->getPlant(), prefn, prefp, prefd);",
            "\toracle_mixed_set_context(1,theBranc);\n\tPreformEntnNumber = binodec ((Plant*)theBranc->getPlant(), prefn, prefp, prefd);")),
        ("VitisModels/AmapSimMod/GrowthEngineAMAP.cpp", observe_survival),
        ("gaspp.cpp", lambda text: legacy.replace_once(text, 'oracle_write("oracle_complete",',
            'oracle_mixed_replay_finish();\n        oracle_write("oracle_complete",')),
    ):
        path = copied / name
        raw = path.read_bytes()
        if name in SOURCE_HASHES and legacy.digest(raw) != SOURCE_HASHES[name]:
            raise ValueError(f"unreviewed mixed replay source: {name}")
        changed = transform(raw.decode("latin-1")).encode("latin-1")
        path.write_bytes(changed)
        edits.append({"path": name, "before_sha256": legacy.digest(raw), "replay_sha256": legacy.digest(changed)})
    return edits


def validate_rows(rows: list[dict], stage: float, schedule: list[dict]) -> None:
    legacy.validate_capture_rows(rows, stage, False)
    select = lambda kind: [row for row in rows if row["record_kind"] == kind]
    draws, requests = select("mixed_draw"), select("mixed_draw_request")
    results = [row for row in rows if row["record_kind"] in ("mixed_trial", "mixed_bernoulli")]
    if select("mixed_tape_error") or len(draws) != len(schedule) or len(requests) != len(schedule) or len(results) != len(schedule):
        raise ValueError("mixed tape or draw/result count differs")
    begins = {row["event_index"]: row for row in select("bud_event_begin")}
    ends = {row["event_index"]: row for row in select("bud_event_end")}
    positions = {id(row): index for index, row in enumerate(rows)}
    for index, (draw, request, result, expected) in enumerate(zip(draws, requests, results, schedule), 1):
        if draw.get("draw_index") != index or any(draw.get(key) != value for key, value in expected.items()):
            raise ValueError("actual source draw context differs from predeclared tape")
        if any(request.get(key) != value for key, value in expected.items() if key != "value"):
            raise ValueError("source request differs from consumed draw")
        begin = begins.get(draw["event_index"], {})
        end = ends.get(draw["event_index"], {})
        if not begin or not end or any(begin.get(key) != draw[key] for key in ("axis_id", "time")) or not positions[id(begin)] < positions[id(request)] < positions[id(draw)] < positions[id(result)] < positions[id(end)]:
            raise ValueError("draw context or request/result ordering differs from actual dispatch")
        used = struct.unpack("f", struct.pack("f", expected["value"]))[0]
        result_keys = [key for key in COLUMNS if key not in ("n", "d", "value")]
        if any(result.get(key) != expected[key] for key in result_keys) or result.get("uniform_float") != used or result.get("result") != int(used < .5) or result["record_kind"] != ("mixed_trial" if draw["law_code"] == 1 else "mixed_bernoulli"):
            raise ValueError("mixed law result or actual source context differs")
    laws, starts, finish = select("mixed_binomial"), select("mixed_binomial_begin"), select("mixed_tape_complete")
    binomial_draws = [row for row in draws if row["law_code"] == 1]
    if len(laws) != 1 or len(starts) != 1 or len(binomial_draws) != 2 or len(finish) != 1:
        raise ValueError("bounded mixed profile requires one two-trial positive binomial")
    law = laws[0]
    successes = sum(int(struct.unpack("f", struct.pack("f", row["value"]))[0] < .5) for row in binomial_draws)
    if any(law.get(key) != value for key, value in {"n": 2, "rounded_n": 2, "p": .5, "d": 0, "trial_count": 2, "success_count": successes, "result": successes}.items()) or any(starts[0].get(key) != value for key, value in {"n": 2, "p": .5, "d": 0}.items()):
        raise ValueError("actual positive binomial aggregate differs")
    if not positions[id(starts[0])] < positions[id(binomial_draws[0])] < positions[id(binomial_draws[1])] < positions[id(law)]:
        raise ValueError("positive binomial aggregate is outside its source trials")
    context_keys = ("event_index", "axis_id", "time", "gu_index_zero_based", "cycle_index_zero_based", "test_cursor_zero_based", "role_code")
    if any(record.get(key) != binomial_draws[0][key] for record in (starts[0], law) for key in context_keys):
        raise ValueError("positive binomial aggregate context differs from its source trials")
    if any(finish[0].get(key) != value for key, value in {"provided": len(schedule), "consumed": len(schedule), "binomial_count": 1, "bernoulli_count": len(schedule)-2}.items()) or not positions[id(finish[0])] < len(rows)-1:
        raise ValueError("mixed tape completion differs")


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
    for name in ("oracle_trace.hpp", "mixed_replay.hpp"):
        shutil.copyfile(HERE / name, target / name)
    image = json.loads(subprocess.run(["docker", "image", "inspect", legacy.IMAGE], check=True, capture_output=True, text=True).stdout)[0]
    if image["Id"] != legacy.IMAGE or image["Architecture"] != "arm64" or image["Os"] != "linux":
        raise ValueError("compiler image differs from pinned GCC15.2 Linuxarm64")
    flags = ["-std=gnu++11", "-O0", "-g", "-fpermissive", "-DSTATIC_LIB", "-include", "/work/oracle_trace.hpp", "-include", "/work/mixed_replay.hpp", "-Wno-deprecated-declarations"]
    flags += [f"-I/work/src/{name}" for name in legacy.INCLUDES]
    flags += [f"/work/src/{name}" for name in legacy.SOURCES] + ["-o", "/work/gaspp-mixed-replay"]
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
        "schema_version": 1, "oracle": "native_cpp_mixed_replay_source", "producer_version": VERSION,
        "producer_sha256": legacy.digest(Path(__file__).read_bytes()),
        "historical_producer_sha256": legacy.digest((HERE / "capture_mechanisms.py").read_bytes()),
        "historical_header_sha256": legacy.digest((HERE / "oracle_trace.hpp").read_bytes()),
        "replay_header_sha256": legacy.digest((HERE / "mixed_replay.hpp").read_bytes()),
        "helper_producer_sha256": legacy.digest((HERE / "capture_replay.py").read_bytes()),
        "source_root": str(source), "source_tree_sha256": legacy.tree_hash(original),
        "source_inventory": original, "observed_source_inventory": observed,
        "instrumented_source_tree_sha256": legacy.tree_hash(observed), "observer_patches": observers,
        "compatibility_source_patches": compatibility, "replay_patches": patches,
        "compiler": compiler, "platform": "linux/arm64", "image_sha256": image["Id"],
        "compile_command": command, "compile_log_sha256": legacy.digest((target / "compile.log").read_bytes()),
        "binary_sha256": legacy.digest((target / "gaspp-mixed-replay").read_bytes()),
        "scientific_boundary": "Context-checked positive binomial and survival Bernoulli on one bounded mixed microplant; not archived-binary or distribution equivalence",
    }
    legacy.write_json(target / "build-manifest.json", manifest)
    print(json.dumps({"build_root": str(target), "binary_sha256": manifest["binary_sha256"]}))


def capture(args: argparse.Namespace) -> None:
    root = args.build_root.resolve()
    manifest_path = root / "build-manifest.json"
    manifest = json.loads(manifest_path.read_text())
    current = {
        "producer_sha256": Path(__file__), "historical_producer_sha256": HERE / "capture_mechanisms.py",
        "historical_header_sha256": HERE / "oracle_trace.hpp", "replay_header_sha256": HERE / "mixed_replay.hpp",
        "binary_sha256": root / "gaspp-mixed-replay", "helper_producer_sha256": HERE / "capture_replay.py",
    }
    if manifest.get("oracle") != "native_cpp_mixed_replay_source" or manifest.get("source_tree_sha256") != SOURCE_TREE_SHA256 or manifest.get("image_sha256") != legacy.IMAGE or manifest.get("platform") != "linux/arm64":
        raise ValueError("unreviewed replay oracle identity")
    if any(legacy.digest(path.read_bytes()) != manifest[key] for key, path in current.items()) or legacy.source_inventory(root / "src") != manifest["observed_source_inventory"]:
        raise ValueError("producer, hook, binary or observed source changed after build")
    parameter, tape, output = args.input.resolve(), args.uniform_tape.resolve(), args.output_root.resolve()
    schedule = tape_rows(tape)
    if output.exists() or not math.isfinite(args.stage) or args.stage <= 0 or args.seed < 0:
        raise ValueError("new output directory, positive stage and nonnegative seed required")
    parameter_sha, tape_sha = legacy.digest(parameter.read_bytes()), legacy.digest(tape.read_bytes())
    output.mkdir(parents=True)
    shutil.copyfile(tape, output / "uniforms.txt")
    command = legacy.docker_prefix(legacy.IMAGE, [(root, "/build", True), (parameter.parent, "/input", True), (output, "/output", False)])
    command += ["env", legacy.IMAGE, "LC_ALL=C", "AMAPSIM_ORACLE_TRACE=/output/raw.jsonl", "AMAPSIM_ORACLE_GEOMETRY=0", "AMAPSIM_ORACLE_MIXED_TAPE=/output/uniforms.txt", "/build/gaspp-mixed-replay", f"/input/{parameter.name}", format(args.stage, ".17g"), str(args.seed), "-S0", "-s0", "-o/output/unused"]
    result = subprocess.run(command, capture_output=True, timeout=30)
    (output / "stdout.log").write_bytes(result.stdout)
    (output / "stderr.log").write_bytes(result.stderr)
    legacy.write_json(output / "process-status.json", {"process_exitcode": result.returncode, "termsignal": -result.returncode if result.returncode < 0 else 0, "validated": False, "command": command})
    if result.returncode != 1 or result.stderr:
        raise ValueError("source replay did not return clean historical status1; diagnostic capture retained")
    rows = [json.loads(line) for line in (output / "raw.jsonl").read_text().splitlines()]
    validate_rows(rows, args.stage, schedule)
    if legacy.digest(parameter.read_bytes()) != parameter_sha or legacy.digest(tape.read_bytes()) != tape_sha or legacy.digest((output / "uniforms.txt").read_bytes()) != tape_sha:
        raise ValueError("parameter or tape changed during capture")
    record = {
        "schema_version": 1, "oracle": manifest["oracle"], "producer_version": VERSION,
        "producer_sha256": manifest["producer_sha256"], "historical_producer_sha256": manifest["historical_producer_sha256"],
        "historical_header_sha256": manifest["historical_header_sha256"], "replay_header_sha256": manifest["replay_header_sha256"], "helper_producer_sha256": manifest["helper_producer_sha256"],
        "source_tree_sha256": manifest["source_tree_sha256"], "instrumented_source_tree_sha256": manifest["instrumented_source_tree_sha256"],
        "build_manifest_sha256": legacy.digest(manifest_path.read_bytes()), "binary_sha256": manifest["binary_sha256"],
        "image_sha256": manifest["image_sha256"], "compiler": manifest["compiler"], "platform": manifest["platform"],
        "parameter_sha256": parameter_sha, "stage": args.stage, "seed": args.seed,
        "uniform_tape_sha256": tape_sha, "schedule": schedule, "provided": len(schedule), "consumed": len(schedule),
        "geometry": False, "topology_simplification": 0, "geometry_simplification": 0,
        "raw_sha256": legacy.digest((output / "raw.jsonl").read_bytes()), "record_count": len(rows),
        "process_exitcode": 1, "termsignal": 0, "harness_exitcode": 0,
        "stdout_sha256": legacy.digest(result.stdout), "stderr_sha256": legacy.digest(result.stderr),
        "limitations": ["Context-checked draws test one mixed-law microplant and conditional architecture only", "No archived-binary identity or distribution validation", "No full semantic draw tape or geometry"],
    }
    legacy.write_json(output / "capture-manifest.json", record)
    legacy.write_json(output / "process-status.json", {"process_exitcode": 1, "termsignal": 0, "harness_exitcode": 0, "validated": True, "command": command})
    print(json.dumps({"output_root": str(output), "consumed": len(schedule), "binomial_result": next(row["result"] for row in rows if row["record_kind"] == "mixed_binomial")}))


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
