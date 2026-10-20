#!/usr/bin/env python3
"""Bounded source stage1 replay supporting only negative endpoint residence draws.

Prescribed uniforms replace native Random; unsupported stochastic calls stop.
Old producers, headers and fixtures remain immutable.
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
INPUT_SHA256 = {"rauh": "d6579b1543f80fe5be360996e776699c2397776dca85a3a574a3e0d7e903ff56", "merisier": "cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a"}


def record_values(path: Path) -> list[float]:
    raw=path.read_bytes()
    if len(raw)>8192 or b"\0" in raw: raise ValueError("short ASCII prescribed values required")
    rows=[line for line in raw.decode("ascii").splitlines() if line.strip() and not line.lstrip().startswith("#")]
    if not 1 <= len(rows) <= 64 or any(len(line.split())!=1 for line in rows): raise ValueError("one value per line, maximum64")
    values=[float(line) for line in rows]
    if any(not math.isfinite(u) or not 0<=u<1 for u in values): raise ValueError("invalid uniform")
    return values


def tape_rows(path: Path) -> list[dict]:
    raw=path.read_bytes()
    if len(raw)>65536 or b"\0" in raw: raise ValueError("short ASCII tape required")
    rows=[]
    for line in raw.decode("ascii").splitlines():
        if not line.strip() or line.lstrip().startswith("#"): continue
        values=line.split()
        if len(values)!=13: raise ValueError("thirteen columns required")
        row={key:(int(value) if key in INTEGER_COLUMNS else float(value)) for key,value in zip(COLUMNS,values)}
        if any(not math.isfinite(v) for v in row.values()) or not 0<=row["value"]<1: raise ValueError("invalid tape value")
        if row["role_code"] not in (4,5) or any(row[key]!=v for key,v in dict(law_code=3,n=-1,p=1,d=0,trial_index=1).items()): raise ValueError("unsupported residence law")
        rows.append(row)
    if len(rows)>64: raise ValueError("uniform budget exceeded")
    return rows


def observe_residences(text: str) -> str:
    for anchor,role,query,assigned in [("this->noDifferentiationGu= binodec(",4,"this->phyAgeRef","this->noDifferentiationGu"),("noDifferentiationGu = binodec (",5,"nextPhyAgeRef","noDifferentiationGu")]:
        start=text.index(anchor); end=text.index("));",start)+3; call=text[start:end]
        if text.count(call)!=1: raise ValueError("residence call not unique")
        ready="(!oracle_endpoint_constructing(theBranc) && theBranc->getGuNumber()>0)" if role==5 else "false"
        context=f"oracle_endpoint_residence(theBranc,theBud->birthTime,this->phyAgeRef,{query},{role},{ready}?theBranc->getCurrentGuIndex():-1,{ready}?int(theBranc->getCurrentCycleIndexWithinGu()):-1,{ready}?theBranc->getTestIndexWithinGu():-1,int(theBranc->getPlant()->getConfigData().cfg_topoSimp),int(theBranc->getPlant()->getConfigData().cfg_geoSimp));"
        text=text.replace(call,context+"\n\t"+call,1)
    text=legacy.replace_once(text,"getTimeGu (phyAgeBeg-1);","getTimeGu (phyAgeBeg-1);\n\toracle_endpoint_constructor_complete(theBranc,this->phyAgeRef,this->nextPhyAgeRef,this->noDifferentiationGu,this->currentGuTestNumber,theBud->timeForATest);")
    text=legacy.replace_once(text,"return ((char)polycyc);","oracle_endpoint_polycycle(theBranc,oldstate,phyAge,polycyc,this->nbcyc);\n\treturn ((char)polycyc);")
    return text


def observe_random(text: str) -> str:
    text=legacy.replace_once(text,"return binodecf (plt, -n, p, d);","oracle_endpoint_negative_begin(n,p,d);\n\t\treturn binodecf (plt, -n, p, d);")
    anchor="cumul_threshold = (float)plt->getConfigData().getRandomGenerator()->Random();"
    text=legacy.replace_once(text,anchor,anchor+"\n    oracle_endpoint_threshold(cumul_threshold);")
    text=legacy.replace_once(text,"\t return i;","\toracle_endpoint_negative_end(parameter,probability,inf_bound,i);\n\t return i;")
    for old,new in [("limit = (float)plt->getConfigData().getRandomGenerator()->Random();","oracle_endpoint_unsupported(\"markov2\",old_state,cumul[0],0);\n\tlimit = (float)plt->getConfigData().getRandomGenerator()->Random();"),("limit =(float)plt->getConfigData().getRandomGenerator()->Random();","oracle_endpoint_unsupported(\"categorical\",nbstate,cumul[0],0);\n\tlimit =(float)plt->getConfigData().getRandomGenerator()->Random();"),("\tt = (float)plt->getConfigData().getRandomGenerator()->Random();","oracle_endpoint_unsupported(\"bernoulli\",1,p,0);\n\tt = (float)plt->getConfigData().getRandomGenerator()->Random();")]:text=legacy.replace_once(text,old,new)
    return text


def replay_patches(copied: Path) -> list[dict]:
    edits=[]
    transforms=[("VitisCore/mersenne.cpp",lambda t:replace_lines(t,"double TRandomMersenne::Random()\n\t{","double TRandomMersenne::Random()\n\t{\n        double oracle_uniform_value;\n        if (oracle_endpoint_next(oracle_uniform_value)) return oracle_uniform_value;")),("VitisCore/randomFct.cpp",observe_random),("VitisModels/AmapSimMod/GrowthEngineAMAP.cpp",observe_residences),("VitisModels/AmapSimMod/Bud.cpp",lambda t:legacy.replace_once(t,"const long oracle_axis=oracle_axis_id(brancAMAP);","const long oracle_axis=oracle_axis_id(brancAMAP);\n    oracle_endpoint_event(oracle_event_index,brancAMAP,Scheduler::instance()->getTopClock());")),("VitisModels/AmapSimMod/RamifEngineAMAP.cpp",lambda t:legacy.replace_once(t,"oracle_new_axis_id(bVert);","oracle_axis_id(bVert);")),("gaspp.cpp",lambda t:legacy.replace_once(t,'        oracle_write("oracle_complete",','        oracle_endpoint_finish();\n        oracle_write("oracle_complete",'))]
    for name,transform in transforms:
        path=copied/name;raw=path.read_bytes()
        if name in SOURCE_HASHES and legacy.digest(raw)!=SOURCE_HASHES[name]:raise ValueError("unreviewed source "+name)
        changed=transform(raw.decode("latin-1")).encode("latin-1");path.write_bytes(changed)
        edits.append(dict(path=name,before_sha256=legacy.digest(raw),replay_sha256=legacy.digest(changed)))
    return edits


def validate_rows(rows: list[dict], values: list[float], expected: list[dict]|None=None) -> list[dict]:
    if not rows or any(row.get("schema_version")!=1 for row in rows):raise ValueError("incomplete schema")
    if any(any(isinstance(v,float) and not math.isfinite(v) for v in row.values()) for row in rows):raise ValueError("nonfinite observation")
    terminals=[r for r in rows if r["record_kind"]=="endpoint_terminal"]
    if len(terminals)!=1:raise ValueError("one terminal required")
    terminal=terminals[0]
    if terminal.get("stop_kind") not in ("stage_complete","unsupported_random","event_budget"):raise ValueError("unsupported terminal")
    draws=[r for r in rows if r["record_kind"]=="residence_draw"]
    ends=[r for r in rows if r["record_kind"]=="residence_end"]
    starts=[r for r in rows if r["record_kind"]=="negative_binomial_begin"]
    if len(draws)!=len(ends) or len(starts)!=len(ends):raise ValueError("unclosed residence")
    projected=[]
    for i,(draw,end,start) in enumerate(zip(draws,ends,starts)):
        row={k:draw[k] for k in COLUMNS}
        if draw["draw_index"]!=i+1 or draw["value"]!=values[i] or any(row[k]!=v for k,v in dict(law_code=3,n=-1,p=1,d=0,trial_index=1).items()):raise ValueError("invalid residence draw")
        if any(draw[k]!=end[k] or draw[k]!=start[k] for k in ("event_index","axis_id","time","role_code","query_reference_age","current_reference_age")) or end["result"]!=0 or end["uniform_float"]!=struct.unpack("f",struct.pack("f",draw["value"]))[0] or end["cumulative_uniform_count"]!=i+1:raise ValueError("invalid source result")
        projected.append(row)
    if terminal.get("uniform_count")!=len(draws):raise ValueError("terminal count differs")
    if expected is not None and projected!=expected:raise ValueError("strict replay differs")
    if terminal["stop_kind"]=="stage_complete":legacy.validate_capture_rows(rows,1,False)
    elif rows[-1] is not terminal:raise ValueError("data beyond stopped prefix")
    if len([r for r in rows if r["record_kind"]=="bud_event_begin"])>512:raise ValueError("event budget exceeded")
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
    for name in ("oracle_trace.hpp", "negative_endpoint_replay.hpp"):
        shutil.copyfile(HERE / name, target / name)
    image = json.loads(subprocess.run(["docker", "image", "inspect", legacy.IMAGE], check=True, capture_output=True, text=True).stdout)[0]
    if image["Id"] != legacy.IMAGE or image["Architecture"] != "arm64" or image["Os"] != "linux":
        raise ValueError("compiler image differs from pinned GCC15.2 Linuxarm64")
    flags = ["-std=gnu++11", "-O0", "-g", "-fpermissive", "-DSTATIC_LIB", "-include", "/work/oracle_trace.hpp", "-include", "/work/negative_endpoint_replay.hpp", "-Wno-deprecated-declarations"]
    flags += [f"-I/work/src/{name}" for name in legacy.INCLUDES]
    flags += [f"/work/src/{name}" for name in legacy.SOURCES] + ["-o", "/work/gaspp-negative-endpoint"]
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
        "schema_version": 1, "oracle": "native_cpp_negative_endpoint_profile_source", "producer_version": VERSION,
        "producer_sha256": legacy.digest(Path(__file__).read_bytes()),
        "historical_producer_sha256": legacy.digest((HERE / "capture_mechanisms.py").read_bytes()),
        "historical_header_sha256": legacy.digest((HERE / "oracle_trace.hpp").read_bytes()),
        "replay_header_sha256": legacy.digest((HERE / "negative_endpoint_replay.hpp").read_bytes()),
        "helper_producer_sha256": legacy.digest((HERE / "capture_replay.py").read_bytes()),
        "source_root": str(source), "source_tree_sha256": legacy.tree_hash(original),
        "source_inventory": original, "observed_source_inventory": observed,
        "instrumented_source_tree_sha256": legacy.tree_hash(observed), "observer_patches": observers,
        "compatibility_source_patches": compatibility, "replay_patches": patches,
        "compiler": compiler, "platform": "linux/arm64", "image_sha256": image["Id"],
        "compile_command": command, "compile_log_sha256": legacy.digest((target / "compile.log").read_bytes()),
        "binary_sha256": legacy.digest((target / "gaspp-negative-endpoint").read_bytes()),
        "scientific_boundary": "Endpoint residence calls only; source stage1 or explicit first unsupported stochastic law, with prescribed uniforms and bounded events",
    }
    legacy.write_json(target / "build-manifest.json", manifest)
    print(json.dumps({"build_root": str(target), "binary_sha256": manifest["binary_sha256"]}))


def capture(args: argparse.Namespace) -> None:
    root = args.build_root.resolve()
    manifest_path = root / "build-manifest.json"
    manifest = json.loads(manifest_path.read_text())
    current = {"producer_sha256": Path(__file__), "historical_producer_sha256": HERE / "capture_mechanisms.py", "historical_header_sha256": HERE / "oracle_trace.hpp", "replay_header_sha256": HERE / "negative_endpoint_replay.hpp", "helper_producer_sha256": HERE / "capture_replay.py", "binary_sha256": root / "gaspp-negative-endpoint"}
    if manifest.get("oracle") != "native_cpp_negative_endpoint_profile_source" or manifest.get("source_tree_sha256") != SOURCE_TREE_SHA256 or manifest.get("image_sha256") != legacy.IMAGE or manifest.get("platform") != "linux/arm64":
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
    expected = tape_rows(supplied) if replay else None
    values = [row["value"] for row in expected] if replay else record_values(supplied)
    supplied_sha = legacy.digest(supplied.read_bytes())
    output.mkdir(parents=True)
    local_name = "uniforms.txt" if replay else "values.txt"
    shutil.copyfile(supplied, output / local_name)
    command = legacy.docker_prefix(legacy.IMAGE, [(root, "/build", True), (parameter.parent, "/input", True), (output, "/output", False)])
    variable = "AMAPSIM_ENDPOINT_TAPE" if replay else "AMAPSIM_ENDPOINT_VALUES"
    command += ["env", legacy.IMAGE, "LC_ALL=C", "AMAPSIM_ORACLE_TRACE=/output/raw.jsonl", "AMAPSIM_ORACLE_GEOMETRY=0", f"AMAPSIM_ENDPOINT_MODE={args.operation}", f"{variable}=/output/{local_name}", "/build/gaspp-negative-endpoint", f"/input/{parameter.name}", "1", "1", "-S0", "-s0", "-o/output/unused"]
    result = subprocess.run(command, capture_output=True, timeout=30)
    (output / "stdout.log").write_bytes(result.stdout)
    (output / "stderr.log").write_bytes(result.stderr)
    status = {"process_exitcode": result.returncode, "termsignal": -result.returncode if result.returncode < 0 else 0, "prefix_validated": False, "profile_completed": False, "command": command}
    legacy.write_json(output / "process-status.json", status)
    if result.returncode not in (1,88,89) or result.stderr:
        raise ValueError("unexpected source status or stderr; diagnostic retained")
    rows=[json.loads(line) for line in (output/"raw.jsonl").read_text().splitlines()]
    actual=validate_rows(rows,values,expected)
    terminal=next(r for r in rows if r["record_kind"]=="endpoint_terminal")
    wanted={"stage_complete":1,"unsupported_random":88,"event_budget":89}[terminal["stop_kind"]]
    if result.returncode!=wanted:raise ValueError("terminal/process status mismatch")
    if legacy.digest(parameter.read_bytes())!=parameter_sha or legacy.digest(supplied.read_bytes())!=supplied_sha:raise ValueError("input changed")
    if not replay:
        (output/"uniforms.txt").write_text("# "+" ".join(COLUMNS)+"\n"+"".join(" ".join(format(row[k],".17g") for k in COLUMNS)+"\n" for row in actual))
    record = {key: manifest[key] for key in ("oracle", "producer_version", "producer_sha256", "historical_producer_sha256", "historical_header_sha256", "replay_header_sha256", "helper_producer_sha256", "source_tree_sha256", "instrumented_source_tree_sha256", "binary_sha256", "image_sha256", "compiler", "platform")}
    completed=terminal["stop_kind"]=="stage_complete"
    record.update(schema_version=1,operation=args.operation,profile=profile,build_manifest_sha256=legacy.digest(manifest_path.read_bytes()),parameter_sha256=parameter_sha,requested_stage=1,seed=1,profile_completed=completed,prefix_validated=True,stop_kind=terminal["stop_kind"],uniform_count=len(actual),event_count=len([r for r in rows if r["record_kind"]=="bud_event_end"]),prescribed_values_sha256=supplied_sha if not replay else "not_applicable",uniform_tape_sha256=legacy.digest((output/"uniforms.txt").read_bytes()),raw_sha256=legacy.digest((output/"raw.jsonl").read_bytes()),record_count=len(rows),geometry=False,topology_simplification=0,geometry_simplification=0,process_exitcode=result.returncode,termsignal=0,harness_exitcode=0,stdout_sha256=legacy.digest(result.stdout),stderr_sha256=legacy.digest(result.stderr))
    legacy.write_json(output/"capture-manifest.json",record)
    status.update(prefix_validated=True,profile_completed=completed,stop_kind=terminal["stop_kind"],harness_exitcode=0)
    legacy.write_json(output/"process-status.json",status)
    print(json.dumps(dict(output_root=str(output),operation=args.operation,prefix_validated=True,profile_completed=completed,stop_kind=terminal["stop_kind"],uniform_count=len(actual))))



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
