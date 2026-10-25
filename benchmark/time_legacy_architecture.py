#!/usr/bin/env python3
r"""Small, architecture-only timing of the external historical C++ AMAPsim.

Build outside the source tree with a GCC-compatible compiler, then time fresh
processes without geometry, file output, or per-event observers. Example:

    python benchmark/time_legacy_architecture.py \
        --source-root /external/thevitisnew --build-dir /tmp/amapsim-cpp-timing \
        --cxx /opt/homebrew/bin/g++-15 --profile rauh --stage 14

The same verified build can be reused for another case. For a repeat of an
already recorded case, choose a new --output-dir; existing results are preserved.
Historical C++ sources and binaries are not copied into this repository.
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import math
import os
from pathlib import Path
import platform
import shutil
import signal
import statistics
import subprocess
import time

REPO = Path(__file__).resolve().parents[1]
PROFILES = {
    "rauh": "rauh_stage2_extended_profile_replay/rauh_stage2",
    "merisier": "categorical_profile_replay/merisier_stage2",
}
SOURCE_SUFFIXES = {".cpp", ".h", ".hpp", ".inl", ".hh", ".hxx", ".ipp"}
COUNTS = (
    "axis_count_all", "axis_count_woody", "axis_count_simple",
    "realized_count_all", "realized_count_woody", "realized_count_simple",
    "test_count_all",
)
FLAGS = [
    "-std=gnu++11", "-O2", "-DNDEBUG", "-fpermissive", "-DSTATIC_LIB",
    "-Wno-deprecated-declarations",
]
DARWIN_FINITE = """#pragma once
#include <cmath>
// GNU finite(double) is not exposed by Darwin's C++ math headers.
inline int finite(double value) { return std::isfinite(value); }
"""
GROWTH_PROBE = r'''Scheduler::instance()->run_simulation();
    const auto bench_growth_end=std::chrono::steady_clock::now();
    const double growth_seconds=std::chrono::duration<double>(bench_growth_end-bench_growth_start).count();
    const double init_growth_seconds=std::chrono::duration<double>(bench_growth_end-bench_init_start).count();
    long axes_all=0,axes_woody=0,axes_simple=0,realized_all=0,realized_woody=0,realized_simple=0,tests_all=0;
    const std::vector<Plant *> plants=PlotManager::instance()->getPlants();
    for (std::size_t pi=0;pi<plants.size();++pi) {
        Plant *plant=plants[pi];
        if (plant->getTopology().nbBranc>0 && plant->getTopology().getTrunc()!=NULL) {
            for (Branc *raw=plant->getTopology().seekTree(TopoManager::RESET);raw;raw=plant->getTopology().seekTree(TopoManager::NEXT)) {
                BrancAMAP *axis=static_cast<BrancAMAP *>(raw);
                ++axes_all; const long realized=axis->getCurrentEntnNumberWithinBranch();
                realized_all+=realized;tests_all+=axis->getTestNumberWithinBranch();
                if (axis->nature==SimpleImmediateOrgan) {++axes_simple;realized_simple+=realized;}
                else {++axes_woody;realized_woody+=realized;}
            }
        }
    }
    printf("BENCH_JSON {\"growth_seconds\":%.17g,\"init_growth_seconds\":%.17g,\"axis_count_all\":%ld,\"axis_count_woody\":%ld,\"axis_count_simple\":%ld,\"realized_count_all\":%ld,\"realized_count_woody\":%ld,\"realized_count_simple\":%ld,\"test_count_all\":%ld,\"horizon\":%.17g}\n",growth_seconds,init_growth_seconds,axes_all,axes_woody,axes_simple,realized_all,realized_woody,realized_simple,tests_all,Scheduler::instance()->getHotStop());
'''


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def write_json(path: Path, value: object) -> None:
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def legacy_support():
    path = REPO / "reference/legacy/cpp/capture_mechanisms.py"
    spec = importlib.util.spec_from_file_location("legacy_timing_support", path)
    if spec is None or spec.loader is None:
        raise RuntimeError("cannot load the reviewed legacy build support")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def build(args, legacy) -> tuple[Path, dict]:
    source = args.source_root.resolve()
    if (source / "src/VitisCore").is_dir():
        source /= "src"
    if not (source / "VitisCore").is_dir():
        raise ValueError("source-root must contain src/VitisCore or VitisCore")
    destination = args.build_dir.resolve()
    if destination.is_relative_to(source) or source.is_relative_to(destination):
        raise ValueError("build-dir must be outside the historical source tree")
    cxx = shutil.which(args.cxx)
    if cxx is None:
        raise ValueError(f"compiler not found: {args.cxx}")
    cxx = str(Path(cxx).resolve())
    manifest_path = destination / "build.json"
    binary = destination / "gaspp-architecture-timing"
    original = legacy.source_inventory(source)
    producer_sha = sha(Path(__file__))
    if destination.exists():
        if not manifest_path.is_file():
            raise ValueError("existing build-dir has no validated build.json")
        manifest = json.loads(manifest_path.read_text())
        if (manifest["producer_sha256"] != producer_sha
                or manifest["source_root"] != str(source)
                or manifest["source_inventory"] != original
                or manifest["cxx"] != cxx
                or manifest["platform"] != f"{platform.system()}/{platform.machine()}"
                or sha(binary) != manifest["binary_sha256"]
                or legacy.source_inventory(destination / "src") != manifest["observed_source_inventory"]):
            raise ValueError("existing build, source, compiler, or timing producer changed")
        shim = manifest.get("darwin_finite_shim")
        if shim and sha(destination / "darwin_finite.hpp") != shim["sha256"]:
            raise ValueError("Darwin compatibility shim changed")
        return binary, manifest

    destination.mkdir(parents=True)
    copied = destination / "src"
    for path in source.rglob("*"):
        if path.is_file() and path.suffix in SOURCE_SUFFIXES:
            target = copied / path.relative_to(source)
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, target)
    compatibility = legacy.compatibility(source, copied)
    gaspp = copied / "gaspp.cpp"
    if sha(source / "gaspp.cpp") != legacy.SOURCE_HASHES["gaspp.cpp"]:
        raise ValueError("unreviewed gaspp.cpp timer anchors")
    text = gaspp.read_bytes().decode("latin1")
    text = legacy.replace_once(text, '#include "PlotManager.h"',
        '#include "PlotManager.h"\n#include "BrancAMAP.h"\n#include <chrono>')
    text = legacy.replace_once(text, '\tread_arguments(argc, argv, &omgr);',
        '\tconst auto bench_init_start=std::chrono::steady_clock::now();\n'
        '\tread_arguments(argc, argv, &omgr);\n'
        '\tconst auto bench_growth_start=std::chrono::steady_clock::now();')
    text = legacy.replace_once(text, "Scheduler::instance()->run_simulation();", GROWTH_PROBE)
    gaspp.write_bytes(text.encode("latin1"))
    command = [cxx]
    shim = None
    if platform.system() == "Darwin":
        header = destination / "darwin_finite.hpp"
        header.write_text(DARWIN_FINITE)
        command += ["-include", str(header)]
        shim = {"sha256": sha(header), "meaning": "GNU finite(double) delegates to std::isfinite(double)"}
    command += FLAGS
    command += ["-I" + str(copied / name) for name in legacy.INCLUDES]
    command += [str(copied / name) for name in legacy.SOURCES]
    command += ["-o", str(binary)]
    started = time.perf_counter()
    with (destination / "compile.log").open("wb") as log:
        compiled = subprocess.Popen(command, stdout=log, stderr=subprocess.STDOUT,
            start_new_session=True)
        try:
            compiled.communicate(timeout=args.build_timeout)
        except subprocess.TimeoutExpired:
            os.killpg(compiled.pid, signal.SIGKILL)
            compiled.wait()
            raise RuntimeError(f"C++ build exceeded {args.build_timeout} seconds; log retained")
    if legacy.source_inventory(source) != original:
        raise RuntimeError("original historical source changed during build")
    if compiled.returncode:
        raise RuntimeError(f"C++ build failed; see {destination / 'compile.log'}")
    manifest = {
        "schema_version": 1, "producer_sha256": producer_sha,
        "source_root": str(source), "source_inventory": original,
        "source_tree_sha256": legacy.tree_hash(original),
        "observed_source_inventory": legacy.source_inventory(copied),
        "compatibility_source_patches": compatibility,
        "darwin_finite_shim": shim, "cxx": cxx,
        "compiler": subprocess.check_output([cxx, "--version"], text=True),
        "platform": f"{platform.system()}/{platform.machine()}",
        "compile_command": command, "compile_seconds": time.perf_counter() - started,
        "binary_sha256": sha(binary), "original_source_unchanged": True,
        "instrumentation": "gaspp chrono timers; final counters after both timed regions; no event observer",
    }
    write_json(manifest_path, manifest)
    return binary, manifest


def capture(args, binary: Path, manifest: dict, legacy) -> dict:
    parameter = REPO / "test/fixtures" / PROFILES[args.profile] / "input.fpa"
    parameter_sha = sha(parameter)
    output = (args.output_dir or args.build_dir).resolve()
    output.mkdir(parents=True, exist_ok=True)
    stem = f"cpp-{args.profile}-stage{args.stage:g}"
    if any(output.glob(stem + "*")):
        raise ValueError("case output already exists; choose a new --output-dir")
    command = [str(binary), str(parameter), str(args.stage), "1", "-S0", "-s0",
        "-o" + str(output / "unused")]
    runs = []
    for repetition in range(1, args.repetitions + 1):
        started = time.perf_counter()
        process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            start_new_session=True, cwd=output)
        try:
            stdout, stderr = process.communicate(timeout=args.timeout)
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGKILL)
            stdout, stderr = process.communicate()
            (output / f"{stem}-run{repetition}.stdout.log").write_bytes(stdout)
            (output / f"{stem}-run{repetition}.stderr.log").write_bytes(stderr)
            write_json(output / f"{stem}-timeout.json", {
                "command": command, "timeout_seconds": args.timeout,
                "returncode": process.returncode, "completed_runs": runs,
            })
            raise RuntimeError(f"C++ case exceeded {args.timeout} seconds")
        wall = time.perf_counter() - started
        (output / f"{stem}-run{repetition}.stdout.log").write_bytes(stdout)
        (output / f"{stem}-run{repetition}.stderr.log").write_bytes(stderr)
        records = [line[len("BENCH_JSON "):] for line in stdout.decode(errors="replace").splitlines()
            if line.startswith("BENCH_JSON ")]
        # Historical gaspp deliberately exits with status 1 after a successful run.
        if process.returncode != 1 or len(records) != 1:
            raise RuntimeError("unexpected C++ status or missing completion record; logs retained")
        row = json.loads(records[0])
        if not math.isclose(row["horizon"], args.stage, rel_tol=1e-7, abs_tol=1e-6):
            raise RuntimeError("C++ completion horizon differs from the requested stage")
        if any(not math.isfinite(row[key]) or row[key] < 0
                for key in ("growth_seconds", "init_growth_seconds", *COUNTS)):
            raise RuntimeError("invalid C++ timing or structural count")
        row.update(repetition=repetition, process_wall_seconds=wall,
            process_returncode=process.returncode)
        runs.append(row)
        if repetition == 1 and row["growth_seconds"] >= args.slow_threshold:
            break
    if any(any(row[key] != runs[0][key] for key in COUNTS) for row in runs):
        raise RuntimeError("repeated native runs differ in structural counts")
    if sha(parameter) != parameter_sha or legacy.source_inventory(Path(manifest["source_root"])) != manifest["source_inventory"]:
        raise RuntimeError("reference parameter or original C++ source changed during capture")
    result = {
        "schema_version": 1, "profile": args.profile, "stage": args.stage, "seed": 1,
        "command": command, "platform": manifest["platform"], "compiler": manifest["compiler"],
        "input_sha256": parameter_sha, "binary_sha256": sha(binary),
        "build_manifest_sha256": sha(args.build_dir.resolve() / "build.json"),
        "producer_sha256": sha(Path(__file__)), "runs": runs,
        "median_growth_seconds": statistics.median(row["growth_seconds"] for row in runs),
        "median_init_growth_seconds": statistics.median(row["init_growth_seconds"] for row in runs),
        "timing_boundary": "growth: Scheduler::run_simulation; init_growth: read_arguments plus growth; counters and printing afterward",
        "count_definition": "simple means native NatureAxe::SimpleImmediateOrgan, not an automatic Leaf label; realized counts sum getCurrentEntnNumberWithinBranch across live axes",
        "limitations": ["native RNG seed 1, not a cross-language replay", "source-built C++, not archived binary identity", "architecture only; no geometry or file-output observer"],
    }
    write_json(output / (stem + ".json"), result)
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--source-root", type=Path, required=True)
    parser.add_argument("--build-dir", type=Path, required=True)
    parser.add_argument("--cxx", default="g++", help="native GCC-compatible compiler executable")
    parser.add_argument("--build-only", action="store_true")
    parser.add_argument("--profile", choices=PROFILES)
    parser.add_argument("--stage", type=float)
    parser.add_argument("--repetitions", type=int, default=3)
    parser.add_argument("--timeout", type=float, default=60.0)
    parser.add_argument("--build-timeout", type=float, default=180.0)
    parser.add_argument("--slow-threshold", type=float, default=10.0,
        help="use one repetition if the first growth measurement exceeds this many seconds")
    parser.add_argument("--output-dir", type=Path)
    args = parser.parse_args()
    if os.name != "posix":
        parser.error("this native historical-source runner requires a POSIX host")
    if not args.build_only and (args.profile is None or args.stage is None):
        parser.error("--profile and --stage are required unless --build-only is used")
    if args.stage is not None and (not math.isfinite(args.stage) or args.stage <= 0):
        parser.error("--stage must be finite and positive")
    if args.repetitions < 1 or any(not math.isfinite(value) or value <= 0
            for value in (args.timeout, args.build_timeout, args.slow_threshold)):
        parser.error("repetitions and timeout/threshold values must be positive")
    legacy = legacy_support()
    binary, manifest = build(args, legacy)
    if args.build_only:
        print(json.dumps({"binary": str(binary), "binary_sha256": manifest["binary_sha256"]}))
    else:
        result = capture(args, binary, manifest, legacy)
        print(json.dumps({"profile": result["profile"], "stage": result["stage"],
            "median_growth_seconds": result["median_growth_seconds"],
            "median_init_growth_seconds": result["median_init_growth_seconds"],
            "counts": {key: result["runs"][0][key] for key in COUNTS}}))


if __name__ == "__main__":
    main()
