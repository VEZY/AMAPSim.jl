#!/usr/bin/env python3
"""Native historical AMAPSim growth plus analytic geometry, without export/meshes.

Builds an instrumented copy outside the historical source tree. All semantic
snapshots, validation, JSON encoding and process startup are outside phase clocks.
Use --build-only first; --input accepts any FPA file without changing its values.
"""
from __future__ import annotations

import argparse
import hashlib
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

import time_legacy_architecture as architecture

AXIS_REFERENCE_SHA256 = "29f2ab1ac24e0fe7b2a4592271dc1596e82b2beb1336154e80abf5c4a660d417"
PHASES = ("parse_seconds", "initialize_seconds", "growth_seconds", "geometry_seconds",
          "growth_geometry_seconds", "parse_initialize_growth_geometry_seconds",
          "growth_cpu_seconds", "geometry_cpu_seconds", "growth_geometry_cpu_seconds")
HEADER = r'''#pragma once
#include <chrono>
#include <ctime>
inline double &equivalent_parse_seconds() { static double value=0.; return value; }
struct EquivalentParseTimer {
    std::chrono::steady_clock::time_point start;
    EquivalentParseTimer():start(std::chrono::steady_clock::now()) {}
    ~EquivalentParseTimer() {
        equivalent_parse_seconds()+=std::chrono::duration<double>(std::chrono::steady_clock::now()-start).count();
    }
};
'''
PROBE = r'''
    Scheduler::instance()->run_simulation();
    const std::clock_t bench_growth_cpu_end=std::clock();
    const auto bench_growth_end=std::chrono::steady_clock::now();
    const auto bench_geometry_start=std::chrono::steady_clock::now();
    const std::clock_t bench_geometry_cpu_start=std::clock();
    plant->computeGeometry(true);
    const std::clock_t bench_geometry_cpu_end=std::clock();
    const auto bench_geometry_end=std::chrono::steady_clock::now();
    const double growth_seconds=std::chrono::duration<double>(bench_growth_end-bench_growth_start).count();
    const double init_total_seconds=std::chrono::duration<double>(bench_growth_start-bench_init_start).count();
    struct AxisSnapshot {
        BrancAMAP *axis; BrancAMAP *parent;
        int bearer_test_index,nature,lp_index,growth_units,realized,tests,whorl_slot,whorl_size;
        double phy_age,birth_time;
    };
    std::vector<AxisSnapshot> snapshots;
    std::map<BrancAMAP *,long> ids;
    if (plant->getTopology().nbBranc>0 && plant->getTopology().getTrunc()!=NULL) {
        for (Branc *raw=plant->getTopology().seekTree(TopoManager::RESET);raw;raw=plant->getTopology().seekTree(TopoManager::NEXT)) {
            BrancAMAP *axis=static_cast<BrancAMAP *>(raw);
            BrancAMAP *parent=axis->getBearer()==axis ? NULL : axis->getBearer();
            ids[axis]=snapshots.size()+1;
            AxisSnapshot row={axis,parent,parent?axis->CurrentHierarcPtr()->indexOnBearerAtLowestLevel:-1,
                int(axis->nature),int(axis->lpIndex),axis->getGuNumber(),axis->getCurrentEntnNumberWithinBranch(),
                axis->getTestNumberWithinBranch(),parent?int(axis->CurrentHierarcPtr()->indexIntoVerticille)-1:0,
                parent?int(axis->CurrentHierarcPtr()->verticilleBranchNumber):1,axis->phyAgeInit,axis->getBud()->birthTime};
            snapshots.push_back(row);
        }
    }
    const double geometry_seconds=std::chrono::duration<double>(bench_geometry_end-bench_geometry_start).count();
    const double parse_seconds=equivalent_parse_seconds();
    const double growth_cpu_seconds=double(bench_growth_cpu_end-bench_growth_cpu_start)/CLOCKS_PER_SEC;
    const double geometry_cpu_seconds=double(bench_geometry_cpu_end-bench_geometry_cpu_start)/CLOCKS_PER_SEC;
    printf("BENCH_JSON {\"parse_seconds\":%.17g,\"initialize_seconds\":%.17g,\"growth_seconds\":%.17g,\"geometry_seconds\":%.17g,\"growth_geometry_seconds\":%.17g,\"parse_initialize_growth_geometry_seconds\":%.17g,\"growth_cpu_seconds\":%.17g,\"geometry_cpu_seconds\":%.17g,\"growth_geometry_cpu_seconds\":%.17g,\"horizon\":%.17g,\"axes\":[",
        parse_seconds,init_total_seconds-parse_seconds,growth_seconds,geometry_seconds,growth_seconds+geometry_seconds,
        init_total_seconds+growth_seconds+geometry_seconds,growth_cpu_seconds,geometry_cpu_seconds,
        growth_cpu_seconds+geometry_cpu_seconds,Scheduler::instance()->getHotStop());
    for (std::size_t i=0;i<snapshots.size();++i) {
        const AxisSnapshot &r=snapshots[i];
        printf("%s{\"axis_id\":%ld,\"parent_axis_id\":%ld,\"bearer_test_index_zero_based\":%d,\"nature\":%d,\"lp_index_zero_based\":%d,\"phy_age_initial\":%.17g,\"growth_unit_count\":%d,\"realized_count\":%d,\"test_count\":%d,\"whorl_slot_zero_based\":%d,\"whorl_size\":%d,\"birth_time\":%.17g}",
            i?",":"",ids[r.axis],r.parent?ids.at(r.parent):0,r.bearer_test_index,r.nature,r.lp_index,r.phy_age,
            r.growth_units,r.realized,r.tests,r.whorl_slot,r.whorl_size,r.birth_time);
    }
    printf("],\"organs\":[");
    long geometry_count=0;
    const std::vector<GeomBranc *> &geometry_axes=plant->getGeometry().getGeomBrancStack();
    for (std::size_t ai=0;ai<geometry_axes.size();++ai) {
        const std::vector<GeomElem *> &elements=geometry_axes[ai]->getElementsGeo();
        for (std::size_t ei=0;ei<elements.size();++ei) {
            GeomElemCone *element=dynamic_cast<GeomElemCone *>(elements[ei]);
            if (!element) { fprintf(stderr,"unexpected non-cone geometry\n"); exit(2); }
            const Vector3 base=element->getMatrix().getTranslation();
            Vector3 tip=element->getMatrix().getMainVector();
            tip*=static_cast<float>(element->getLength()); tip+=base;
            printf("%s{\"axis_id\":%ld,\"axis_internode_index_zero_based\":%d,\"base\":[%.17g,%.17g,%.17g],\"tip\":[%.17g,%.17g,%.17g],\"length\":%.17g,\"diameter_bottom\":%.17g,\"diameter_top\":%.17g}",
                geometry_count?",":"",ids.at(static_cast<BrancAMAP *>(geometry_axes[ai]->getBranc())),element->getPosInBranc(),
                double(base.x()),double(base.y()),double(base.z()),double(tip.x()),double(tip.y()),double(tip.z()),
                element->getLength(),double(element->getBottomDiam()),double(element->getTopDiam()));
            ++geometry_count;
        }
    }
    printf("],\"geometry_count\":%ld}\n",geometry_count);
'''


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def write_json(path: Path, value: object) -> None:
    path.write_text(json.dumps(value, sort_keys=True, indent=2, allow_nan=False) + "\n")


def compiler_command(cxx: str, copied: Path, header: Path, binary: Path, legacy) -> list[str]:
    return [cxx, "-include", str(header), *architecture.FLAGS,
            *["-I" + str(copied / name) for name in legacy.INCLUDES],
            *[str(copied / name) for name in legacy.SOURCES], "-o", str(binary)]


def build(args, legacy) -> tuple[Path, dict]:
    source = args.source_root.resolve()
    if (source / "src/VitisCore").is_dir():
        source /= "src"
    if not (source / "VitisCore").is_dir():
        raise ValueError("source-root must contain src/VitisCore or VitisCore")
    destination = args.build_dir.resolve()
    if destination.is_relative_to(source) or source.is_relative_to(destination):
        raise ValueError("build-dir must be outside the historical source tree")
    found = shutil.which(args.cxx)
    if found is None:
        raise ValueError(f"compiler not found: {args.cxx}")
    cxx = str(Path(found).resolve())
    compiler = subprocess.check_output([cxx, "--version"], text=True)
    manifest_path = destination / "build.json"
    binary, header = destination / "gaspp-equivalent-timing", destination / "equivalent_timer.hpp"
    original = legacy.source_inventory(source)
    support_hashes = {"architecture": sha(Path(architecture.__file__)),
                      "legacy": sha(Path(legacy.__file__))}
    identity = {"schema_version": 1, "producer_sha256": sha(Path(__file__)),
                "support_sha256": support_hashes, "source_root": str(source),
                "source_inventory": original, "cxx": cxx, "compiler": compiler,
                "platform": f"{platform.system()}/{platform.machine()}"}
    command = compiler_command(cxx, destination / "src", header, binary, legacy)
    if destination.exists():
        manifest = json.loads(manifest_path.read_text())
        if (any(manifest.get(key) != value for key, value in identity.items())
                or sha(binary) != manifest["binary_sha256"]
                or sha(header) != manifest["header_sha256"]
                or command != manifest["compile_command"]
                or legacy.source_inventory(destination / "src") != manifest["observed_source_inventory"]):
            raise ValueError("existing build, source, compiler or producer changed; choose a new build-dir")
        return binary, manifest
    if sha(source / "gaspp.cpp") != legacy.SOURCE_HASHES["gaspp.cpp"]:
        raise ValueError("unreviewed gaspp.cpp timer anchors")
    axis_name = "VitisModels/AmapSimMod/AxisReference.cpp"
    if sha(source / axis_name) != AXIS_REFERENCE_SHA256:
        raise ValueError("unreviewed AxisReference.cpp parse-timer anchor")
    destination.mkdir(parents=True)
    copied = destination / "src"
    for path in source.rglob("*"):
        if path.is_file() and path.suffix in architecture.SOURCE_SUFFIXES:
            target = copied / path.relative_to(source)
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, target)
    compatibility = legacy.compatibility(source, copied)
    gaspp = copied / "gaspp.cpp"
    text = gaspp.read_bytes().decode("latin1")
    text = legacy.replace_once(text, '#include "PlotManager.h"',
        '#include "PlotManager.h"\n#include "BrancAMAP.h"\n#include "Bud.h"\n#include "GeomElemCone.h"\n#include <map>')
    text = legacy.replace_once(text, '\tread_arguments(argc, argv, &omgr);',
        '\tconst auto bench_init_start=std::chrono::steady_clock::now();\n'
        '\tread_arguments(argc, argv, &omgr);\n'
        '\tconst std::vector<Plant *> plants=PlotManager::instance()->getPlants();\n'
        '\tif (plants.size()!=1) { fprintf(stderr,"equivalent runner expects one plant\\n"); exit(2); }\n'
        '\tPlant *plant=plants[0];\n'
        '\tconst auto bench_growth_start=std::chrono::steady_clock::now();\n'
        '\tconst std::clock_t bench_growth_cpu_start=std::clock();')
    text = legacy.replace_once(text, "Scheduler::instance()->run_simulation();", PROBE)
    gaspp.write_bytes(text.encode("latin1"))
    axis = copied / axis_name
    text = axis.read_bytes().decode("latin1")
    text = legacy.replace_once(text, "\treadAxis();", "\tEquivalentParseTimer bench_parse_timer;\n\treadAxis();")
    axis.write_bytes(text.encode("latin1"))
    header.write_text(HEADER + (architecture.DARWIN_FINITE if platform.system() == "Darwin" else ""))
    started = time.perf_counter()
    with (destination / "compile.log").open("wb") as log:
        process = subprocess.Popen(command, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        try:
            process.communicate(timeout=args.build_timeout)
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGKILL)
            process.wait()
            raise RuntimeError(f"C++ build exceeded {args.build_timeout} s; compile.log retained")
    if process.returncode:
        raise RuntimeError(f"C++ build failed; see {destination / 'compile.log'}")
    if legacy.source_inventory(source) != original:
        raise RuntimeError("historical source changed during build")
    manifest = {**identity, "source_tree_sha256": legacy.tree_hash(original),
                "observed_source_inventory": legacy.source_inventory(copied),
                "compatibility_source_patches": compatibility, "compile_command": command,
                "compile_seconds": time.perf_counter() - started,
                "binary_sha256": sha(binary), "header_sha256": sha(header),
                "original_source_unchanged": True,
                "instrumentation": "one parse scope; initialization/growth/geometry phase clocks; all topology/geometry snapshots after geometry clock; persisted native whorl slot; no per-event observer"}
    write_json(manifest_path, manifest)
    return binary, manifest


def validate(row: dict, stage: float) -> dict:
    if not math.isclose(row["horizon"], stage, rel_tol=1e-7, abs_tol=1e-6):
        raise ValueError("C++ completion horizon differs from requested stage")
    if any(not math.isfinite(row[key]) or row[key] < 0 for key in PHASES):
        raise ValueError("non-finite or negative phase timing")
    axes = row["axes"]
    if [axis["axis_id"] for axis in axes] != list(range(1, len(axes) + 1)):
        raise ValueError("axis IDs are not unique contiguous snapshot ordinals")
    by_id = {axis["axis_id"]: axis for axis in axes}
    for axis in axes:
        parent = axis["parent_axis_id"]
        if parent and (parent not in by_id or parent == axis["axis_id"]):
            raise ValueError("invalid parent axis")
        if any(not isinstance(axis[key], int) or axis[key] < 0 for key in
               ("growth_unit_count", "realized_count", "test_count")):
            raise ValueError("invalid developmental count")
    seen = set()
    for organ in row["organs"]:
        key = organ["axis_id"], organ["axis_internode_index_zero_based"]
        if key in seen or key[0] not in by_id or key[1] < 0:
            raise ValueError("duplicate or invalid geometry identity")
        seen.add(key)
        values = [*organ["base"], *organ["tip"], organ["length"],
                  organ["diameter_bottom"], organ["diameter_top"]]
        if len(organ["base"]) != 3 or len(organ["tip"]) != 3 or not all(map(math.isfinite, values)):
            raise ValueError("invalid geometry values")
    if row["geometry_count"] != len(row["organs"]):
        raise ValueError("geometry completion count differs from rows")
    summary = {"axis_count": len(axes),
               "woody_axis_count": sum(axis["nature"] != 2 for axis in axes),
               "simple_axis_count": sum(axis["nature"] == 2 for axis in axes),
               "realized_count": sum(axis["realized_count"] for axis in axes),
               "test_count": sum(axis["test_count"] for axis in axes),
               "geometry_count": len(row["organs"])}
    return summary


def capture(args, binary: Path, manifest: dict, legacy) -> dict:
    parameter = args.input.resolve()
    parameter_sha = sha(parameter)
    output = args.output_dir.resolve()
    if output.exists():
        raise ValueError("output-dir already exists; choose a fresh destination")
    output.mkdir(parents=True)
    command = [str(binary), str(parameter), format(args.stage, ".17g"), str(args.seed),
               "-S0", "-s0", "-o" + str(output / "unused")]
    runs = []
    reference = None
    for repetition in range(1, args.repetitions + 1):
        started = time.perf_counter()
        process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                   start_new_session=True, cwd=output)
        try:
            stdout, stderr = process.communicate(timeout=args.timeout)
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGKILL)
            stdout, stderr = process.communicate()
            (output / f"run{repetition}.stdout.log").write_bytes(stdout)
            (output / f"run{repetition}.stderr.log").write_bytes(stderr)
            write_json(output / "timeout.json", {"command": command, "timeout_seconds": args.timeout,
                                                "returncode": process.returncode, "completed_runs": runs})
            raise RuntimeError("C++ case timed out; diagnostics retained")
        process_wall = time.perf_counter() - started
        (output / f"run{repetition}.stdout.log").write_bytes(stdout)
        (output / f"run{repetition}.stderr.log").write_bytes(stderr)
        records = [line[len("BENCH_JSON "):] for line in stdout.decode(errors="replace").splitlines()
                   if line.startswith("BENCH_JSON ")]
        if process.returncode != 1 or len(records) != 1 or stderr:
            raise RuntimeError("unexpected C++ completion or stderr diagnostics; logs retained")
        row = json.loads(records[0])
        summary = validate(row, args.stage)
        semantic = {"axes": row["axes"], "organs": row["organs"]}
        if reference is None:
            reference = semantic
            write_json(output / "semantic_snapshot.json", semantic)
        elif semantic != reference:
            raise RuntimeError("repeated native runs differ in topology or geometry")
        row = {key: value for key, value in row.items() if key not in ("axes", "organs")}
        row.update(repetition=repetition, process_wall_seconds=process_wall,
                   process_returncode=process.returncode, summary=summary)
        runs.append(row)
        write_json(output / "runs.partial.json", runs)
    if sha(parameter) != parameter_sha or legacy.source_inventory(Path(manifest["source_root"])) != manifest["source_inventory"]:
        raise RuntimeError("parameter or historical source changed during capture")
    result = {"schema_version": 1, "input": str(parameter), "input_sha256": parameter_sha,
              "stage": args.stage, "seed": args.seed, "command": command,
              "platform": manifest["platform"], "compiler": manifest["compiler"],
              "binary_sha256": sha(binary), "producer_sha256": sha(Path(__file__)),
              "build_manifest_sha256": sha(args.build_dir.resolve() / "build.json"),
              "semantic_snapshot_sha256": sha(output / "semantic_snapshot.json"),
              "runs": runs, "medians": {key: statistics.median(row[key] for row in runs) for key in PHASES},
              "summary": runs[0]["summary"], "repeated_semantics_equal": True,
              "phase_contract": {
                  "parse": "AxisReference::readAxis including file reading and native parameter tables; constructor preamble excluded",
                  "initialize": "read_arguments wall time minus nested parse; includes initial native topology and seed event",
                  "growth": "Scheduler::run_simulation, no event observer, geometry or export",
                  "geometry": "Plant::computeGeometry(true), analytic element dimensions/placements, no export or mesh tessellation",
                  "totals": "sums of phase clocks; snapshots occur after geometry, process startup excluded"},
              "snapshot_contract": "axis IDs are post-geometry native traversal ordinals, not creation IDs; bearer and organ ranks zero-based; hierarchy indexIntoVerticille-1 is native whorl slot and verticilleBranchNumber is native whorl size; root slot0/size1; base/tip/diameter in native model units",
              "limitations": ["native RNG seed is not cross-language trajectory equality",
                              "source-built reference, not identity to the archived executable",
                              "C++ geometry uses legacy float arithmetic and near-vertical frame deformation",
                              "native geometry consumes its original extra random draw",
                              "no biological calibration or language-wide speed claim"]}
    write_json(output / "result.json", result)
    (output / "runs.partial.json").unlink()
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", type=Path, required=True)
    parser.add_argument("--build-dir", type=Path, required=True)
    parser.add_argument("--cxx", default="g++")
    parser.add_argument("--build-only", action="store_true")
    parser.add_argument("--input", type=Path)
    parser.add_argument("--stage", type=float)
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--repetitions", type=int, default=7)
    parser.add_argument("--timeout", type=float, default=60.)
    parser.add_argument("--build-timeout", type=float, default=180.)
    parser.add_argument("--output-dir", type=Path)
    args = parser.parse_args()
    if os.name != "posix":
        parser.error("native historical-source runner requires a POSIX host")
    if not args.build_only and (args.input is None or args.stage is None or args.output_dir is None):
        parser.error("--input, --stage and --output-dir required unless --build-only")
    if args.stage is not None and (not math.isfinite(args.stage) or args.stage <= 0):
        parser.error("stage must be finite and positive")
    if args.seed < 0 or args.seed > 65535 or args.repetitions < 1:
        parser.error("seed must fit native unsigned short (0..65535), repetitions positive")
    if any(not math.isfinite(value) or value <= 0 for value in (args.timeout, args.build_timeout)):
        parser.error("timeouts must be finite and positive")
    legacy = architecture.legacy_support()
    binary, manifest = build(args, legacy)
    if args.build_only:
        print(json.dumps({"binary": str(binary), "binary_sha256": manifest["binary_sha256"]}))
    else:
        result = capture(args, binary, manifest, legacy)
        print(json.dumps({key: result[key] for key in ("summary", "medians", "repeated_semantics_equal")}))


if __name__ == "__main__":
    main()
