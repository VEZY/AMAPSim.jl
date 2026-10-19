#!/usr/bin/env python3
"""Build and observe the external historical C++ engine without copying it here.

The four observer edits are pinned to exact source hashes. No developmental
equation, random draw, scheduler rule, or source default is changed. Explicit
CLI options disable the legacy default topology simplification. Docker is only
used for an opt-in local oracle; ordinary package tests consume frozen captures.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys

VERSION = 6
IMAGE = "sha256:7fdd5dc27e319623cb87a34be40eb4a6775933076fd1ae04e83966ddf02e7cf8"
SOURCE_HASHES = {
    "gaspp.cpp": "d936738ed0d5013ca327bfbff1d841a4d37c72be1db29869c9e52aac673f8477",
    "VitisModels/AmapSimMod/Bud.cpp": "ab57d16280e33e2c385084c1b8befad1364a8c42cafffbe5a38307b8ce8b00d8",
    "VitisModels/AmapSimMod/RamifEngineAMAP.cpp": "e133e033a114544555b8e23535172899375bac11cb444c024bd2d6c63428326f",
    "VitisModels/AmapSimMod/GrowthEngineAMAP.cpp": "7d196c6986fe3648eeb9358e8a59114a30800401d82dbbaea18aa455de094260",
}
COMPATIBILITY_HASHES = {
    "VitisModels/AmapSimMod/PlantAMAP.cpp": "2f5cc661f53c5d7b3cab5e79f06fcd86dbe6ca924fdb08816a86a6f6776f276d",
    "VitisModels/AmapSimMod/GeomBrancAMAP.cpp": "c21be806be48963645c4c317181a9de99fc6492c62b18e5d29bf41776587cb66",
}
VARIADIC_CALLEE_SHA256 = "17b12353fc36669bbbf4aa907c4cb05814b3d4d8cd35c73a65e07acafefbca8e"
CORE = "ArchivableObject Archive Branc DecompAxeLevel Exceptions File FileArchive GeomBranc GeomBrancCone GeomElem GeomElemCone GeomManager Matrix Observer ObserverManager Output ParamFile Plant PlantBuilder Serializer SimplifTopo Topology Tuple Vector VitisConfig VitisObject VitisThread mersenne randomFct scheduler Voxel PlotManager".split()
MODEL = "AmapConfig AmapSimMod AmapSimParamFile AxisReference BrancAMAP Bud CycleAMAP GeomBrancAMAP GrowthEngineAMAP GrowthUnitAMAP InterNodeAMAP PlantAMAP RamifEngineAMAP SimplifTopoAMAP".split()
SOURCES = [f"VitisCore/{name}.cpp" for name in CORE] + [f"VitisModels/AmapSimMod/{name}.cpp" for name in MODEL] + ["VitisModels/digR/Geometry/Point4f.cpp", "MIRScript/MIRScript.cpp", "gaspp.cpp"]
INCLUDES = ["VitisCore", "VitisCore/Include", "VitisCore/Utilities", "VitisModels/AmapSimMod", "VitisModels/AmapSimMod/Include", "VitisModels/digR", "MIRScript"]


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def write_json(path: Path, value: object) -> None:
    path.write_text(json.dumps(value, sort_keys=True, indent=2) + "\n")


def source_inventory(root: Path) -> dict[str, str]:
    return {str(p.relative_to(root)): digest(p.read_bytes()) for p in sorted(root.rglob("*")) if p.is_file() and p.suffix in (".cpp", ".h", ".inl", ".hpp", ".hh", ".hxx", ".ipp")}


def tree_hash(inventory: dict[str, str]) -> str:
    return digest("".join(f"{name}\0{value}\n" for name, value in sorted(inventory.items())).encode())


def replace_once(text: str, old: str, new: str) -> str:
    if text.count(old) != 1:
        raise ValueError(f"observer anchor is not unique: {old!r}")
    return text.replace(old, new, 1)


def observe_bud(text: str) -> str:
    marker = "void Bud::process_event (EventData * )"
    begin = r'''
    const long oracle_event_index=oracle_next_event();
    oracle_reset_growth_observation();
    const long oracle_axis=oracle_axis_id(brancAMAP);
    const long oracle_parent=brancAMAP->getBearer()==brancAMAP ? 0 : oracle_axis_id(brancAMAP->getBearer());
    const int oracle_realized_before=brancAMAP->getCurrentEntnNumberWithinBranch();
    oracle_write("bud_event_begin",",\"event_index\":%ld,\"time\":%.17g,\"priority\":%d,\"axis_id\":%ld,\"parent_axis_id\":%ld,\"death_before\":%d,\"end_unit_before\":%d,\"pruning_mode_before\":%d,\"realized_before\":%d",oracle_event_index,Scheduler::instance()->getTopClock(),Scheduler::instance()->getTopPriority(),oracle_axis,oracle_parent,int(death),int(endUnit),int(toBePruned),oracle_realized_before);
'''
    anchor = "this->brancAMAP->CurrentHierarcPtr(*(this->brancAMAP->HierarcPtrs().begin()));"
    text = replace_once(text, anchor, anchor + begin)
    end = r'''
    const bool oracle_has_gu=brancAMAP->getGuNumber()>0;
    oracle_write("bud_event_end",",\"event_index\":%ld,\"time\":%.17g,\"axis_id\":%ld,\"parent_axis_id\":%ld,\"death_after_growth\":%d,\"end_unit_after_growth\":%d,\"realized_before\":%d,\"realized_after\":%d,\"growth_unit_index_zero_based\":%d,\"cycle_index_zero_based\":%d,\"growth_unit_test_index_zero_based\":%d,\"axis_test_count\":%d,\"intrinsic_cycle_ended\":%d,\"main_test_created\":%d,\"main_growth_unit_test_index_zero_based\":%d,\"completed_growth_unit_test_count\":%d,\"next_time\":%.17g",oracle_event_index,Scheduler::instance()->getTopClock(),oracle_axis,oracle_parent,int(death),int(endUnit),oracle_realized_before,brancAMAP->getCurrentEntnNumberWithinBranch(),oracle_has_gu?brancAMAP->getCurrentGuIndex():-1,oracle_has_gu?int(brancAMAP->getCurrentCycleIndexWithinGu()):-1,oracle_has_gu?brancAMAP->getTestIndexWithinGu():-1,brancAMAP->getTestNumberWithinBranch(),oracle_has_gu?int(static_cast<CycleAMAP *>(brancAMAP->getCurrentElementOfSubLevel(GROWTHCYCLE))->end):-1,oracle_growth_observation().main_test_created,oracle_growth_observation().main_growth_unit_test_index_zero_based,oracle_has_gu?brancAMAP->getTestNumberWithinGu():-1,nextTime);
'''
    marker = "/* if bud is dead or at end of reference axis, sets the self pruning eventData */"
    text = replace_once(text, marker, end + marker)
    marker = "int Bud::pruning  ()"
    pos = text.index("{", text.index(marker)) + 1
    text = text[:pos] + r'''
    oracle_write("pruning_begin",",\"time\":%.17g,\"axis_id\":%ld,\"mode\":%d,\"growth_unit_count_before\":%d,\"realized_count_before\":%d",Scheduler::instance()->getTopClock(),oracle_axis_id(brancAMAP),int(toBePruned),brancAMAP->getGuNumber(),brancAMAP->getCurrentEntnNumberWithinBranch());
''' + text[pos:]
    old = "brancAMAP->progressivePruning();"
    text = replace_once(text, old, old + r'''
                oracle_write("pruning_progressive",",\"time\":%.17g,\"axis_id\":%ld,\"growth_unit_count_after\":%d",Scheduler::instance()->getTopClock(),oracle_axis_id(brancAMAP),brancAMAP->getGuNumber());
''')
    old = "brancAMAP->getPlant()->getTopology().removeBranc(this->brancAMAP,1);"
    return replace_once(text, old, r'''oracle_write("pruning_total",",\"time\":%.17g,\"axis_id\":%ld",Scheduler::instance()->getTopClock(),oracle_axis_id(brancAMAP));
        ''' + old)


def observe_branch(text: str) -> str:
    old = "Scheduler::instance()->create_process(bVert->getBud(), NULL,nextInstant, Scheduler::instance()->getTopPriority()+11);"
    return replace_once(text, old, old + r'''
            oracle_new_axis_id(bVert);
            oracle_write("branch_created",",\"time\":%.17g,\"birth_time\":%.17g,\"axis_id\":%ld,\"parent_axis_id\":%ld,\"mechanism_source_code\":%d,\"lateral_production_index_zero_based\":%d,\"whorl_slot_one_based\":%d,\"whorl_size\":%d,\"next_event_time\":%.17g,\"bearer_axis_test_count\":%d,\"bearer_axis_test_index_zero_based\":%d",Scheduler::instance()->getTopClock(),instant,oracle_axis_id(bVert),oracle_axis_id(theBranc),type,lpIndex,i+1,nbre,nextInstant,theBranc->getTestNumberWithinBranch(),theBranc->getTestIndexWithinBranch());
''')


def observe_growth(text: str) -> str:
    anchor = "CycleAMAP *c = setupNewCycle(); //ajout cycle ,entrenoeud , test"
    return replace_once(text, anchor, r'''const int oracle_tests_before_setup=theBranc->getTestNumberWithinBranch();
        ''' + anchor + r'''
        oracle_growth_observation().main_test_created=theBranc->getTestNumberWithinBranch()>oracle_tests_before_setup;
        oracle_growth_observation().main_growth_unit_test_index_zero_based=oracle_growth_observation().main_test_created?theBranc->getTestIndexWithinGu():-1;
''')


def observe_final(text: str) -> str:
    text = replace_once(text, '#include "PlotManager.h"', '#include "PlotManager.h"\n#include "Bud.h"\n#include "GeomElemCone.h"')
    old = "Scheduler::instance()->run_simulation();"
    return replace_once(text, old, old + r'''
    const std::vector<Plant *> oracle_plants=PlotManager::instance()->getPlants();
    for (std::size_t pi=0; pi<oracle_plants.size(); ++pi) {
        Plant *plant=oracle_plants[pi]; long axis_count=0;
        oracle_write("configuration",",\"topology_simplification\":%d,\"geometry_simplification\":%d,\"horizon\":%.17g",int(plant->getConfigData().cfg_topoSimp),int(plant->getConfigData().cfg_geoSimp),Scheduler::instance()->getHotStop());
        if (plant->getTopology().nbBranc>0 && plant->getTopology().getTrunc()!=NULL) {
            for (Branc *raw=plant->getTopology().seekTree(TopoManager::RESET);raw;raw=plant->getTopology().seekTree(TopoManager::NEXT)) {
                BrancAMAP *axis=static_cast<BrancAMAP *>(raw); Bud *bud=axis->getBud(); ++axis_count;
                const long parent=axis->getBearer()==axis ? 0 : oracle_axis_id(axis->getBearer());
                oracle_write("axis_snapshot",",\"axis_id\":%ld,\"parent_axis_id\":%ld,\"bearer_test_index_zero_based\":%d,\"nature\":%d,\"lateral_production_index_zero_based\":%d,\"physiological_age_initial\":%.17g,\"growth_unit_count\":%d,\"realized_count\":%d,\"test_count\":%d,\"death\":%d,\"end_unit\":%d,\"mechanism_source_code\":%d,\"birth_time\":%.17g",oracle_axis_id(axis),parent,axis->CurrentHierarcPtr()->indexOnBearerAtLowestLevel,int(axis->nature),int(axis->lpIndex),axis->phyAgeInit,axis->getGuNumber(),axis->getCurrentEntnNumberWithinBranch(),axis->getTestNumberWithinBranch(),int(bud->death),int(bud->endUnit),int(bud->branchRamificationType),bud->birthTime);
            }
        }
        const char *geometry=std::getenv("AMAPSIM_ORACLE_GEOMETRY");
        long geometry_count=0;
        if (geometry && std::strcmp(geometry,"1")==0 && plant->getTopology().nbBranc>0) {
            plant->computeGeometry(true);
            const std::vector<GeomBranc *> &axes=plant->getGeometry().getGeomBrancStack();
            for (std::size_t ai=0;ai<axes.size();++ai) {
                const std::vector<GeomElem *> &elements=axes[ai]->getElementsGeo();
                for (std::size_t ei=0;ei<elements.size();++ei) {
                    GeomElemCone *element=dynamic_cast<GeomElemCone *>(elements[ei]);
                    if (!element) continue;
                    const Vector3 base=element->getMatrix().getTranslation();
                    Vector3 tip=element->getMatrix().getMainVector();
                    tip*=static_cast<float>(element->getLength()); tip+=base;
                    ++geometry_count;
                    oracle_write("geometry",",\"axis_id\":%ld,\"axis_internode_index_zero_based\":%d,\"base_x\":%.17g,\"base_y\":%.17g,\"base_z\":%.17g,\"tip_x\":%.17g,\"tip_y\":%.17g,\"tip_z\":%.17g,\"length\":%.17g,\"diameter_bottom\":%.17g,\"diameter_top\":%.17g",oracle_axis_id(axes[ai]->getBranc()),element->getPosInBranc(),double(base.x()),double(base.y()),double(base.z()),double(tip.x()),double(tip.y()),double(tip.z()),element->getLength(),double(element->getBottomDiam()),double(element->getTopDiam()));
                }
            }
        }
        oracle_write("oracle_complete",",\"axis_count\":%ld,\"geometry_count\":%ld,\"horizon\":%.17g",axis_count,geometry_count,Scheduler::instance()->getHotStop());
    }
''')


def instrument(source: Path, target: Path) -> list[dict[str, str]]:
    edits = []
    for name, transform in (("gaspp.cpp", observe_final), ("VitisModels/AmapSimMod/Bud.cpp", observe_bud), ("VitisModels/AmapSimMod/RamifEngineAMAP.cpp", observe_branch), ("VitisModels/AmapSimMod/GrowthEngineAMAP.cpp", observe_growth)):
        raw = (source / name).read_bytes()
        if digest(raw) != SOURCE_HASHES[name]:
            raise ValueError(f"unreviewed historical source revision: {name}")
        changed = transform(raw.decode("latin-1")).encode("latin-1")
        (target / name).write_bytes(changed)
        edits.append({"path": name, "original_sha256": digest(raw), "observed_sha256": digest(changed)})
    return edits


def compatibility(source: Path, target: Path) -> list[dict[str, str]]:
    """Repair numeric argument types required by the existing va_arg contract.

    AmapSimModele::createInstanceBud reads pointer,int,double,double,double.
    Integer constants and an integer physiological age are not promoted to
    double through ellipsis. Their numerical values are preserved explicitly.
    """
    callee = source / "VitisModels/AmapSimMod/AmapSimMod.cpp"
    if digest(callee.read_bytes()) != VARIADIC_CALLEE_SHA256:
        raise ValueError("unreviewed variadic callee contract")
    name = "VitisModels/AmapSimMod/PlantAMAP.cpp"
    raw = (source / name).read_bytes()
    if digest(raw) != COMPATIBILITY_HASHES[name]:
        raise ValueError(f"unreviewed variadic call site: {name}")
    changed = replace_once(raw.decode("latin-1"), "createInstanceBud(5, bvit, (int)RETARDE1, 0 , (*axisref)[glPhyAgeune].ymin, 1)", "createInstanceBud(5, bvit, (int)RETARDE1, 0.0 , (*axisref)[glPhyAgeune].ymin, 1.0)").encode("latin-1")
    (target / name).write_bytes(changed)
    edits = [{"path": name, "kind": "variadic_numeric_argument_types", "original_sha256": digest(raw), "compatible_sha256": digest(changed), "reason": "va_arg expects double time and rhythm; preserve intended values zero and one"}]
    name = "VitisModels/AmapSimMod/GeomBrancAMAP.cpp"
    raw = (source / name).read_bytes()
    if digest(raw) != COMPATIBILITY_HASHES[name]:
        raise ValueError(f"unreviewed variadic call site: {name}")
    changed = replace_once(raw.decode("latin-1"), "createInstanceBud(5, borne,RETARDE1,Scheduler::instance()->getHotStop(), (*phy)[i], 1)", "createInstanceBud(5, borne,RETARDE1,Scheduler::instance()->getHotStop(), static_cast<double>((*phy)[i]), 1.0)").encode("latin-1")
    (target / name).write_bytes(changed)
    edits.append({"path": name, "kind": "variadic_numeric_argument_types", "original_sha256": digest(raw), "compatible_sha256": digest(changed), "reason": "va_arg expects double physiological age and rhythm; preserve integer age value and one"})
    return edits


def docker_prefix(image: str, mounts: list[tuple[Path, str, bool]]) -> list[str]:
    command = ["docker", "run", "--rm", "--pull=never", "--network=none", "--read-only", "--cap-drop=ALL", "--security-opt=no-new-privileges", "--pids-limit=256", "--user", f"{os.getuid()}:{os.getgid()}", "--tmpfs", "/tmp:rw,nosuid,nodev,exec,size=256m"]
    for local, destination, readonly in mounts:
        spec = f"type=bind,src={local},dst={destination}" + (",readonly" if readonly else "")
        command += ["--mount", spec]
    return command + ["--workdir", "/tmp", "--entrypoint"]


def validate_capture_rows(rows: list[dict], stage: float, geometry: bool) -> None:
    """Reject incomplete observer output before calling a process successful."""
    if not rows or rows[-1].get("record_kind") != "oracle_complete" or any(row.get("schema_version") != 1 for row in rows):
        raise ValueError("incomplete or unsupported event capture")
    for row in rows:
        if any(isinstance(value, float) and not math.isfinite(value) for value in row.values()):
            raise ValueError("non-finite value in C++ observation")
    configurations = [row for row in rows if row["record_kind"] == "configuration"]
    completions = [row for row in rows if row["record_kind"] == "oracle_complete"]
    if len(configurations) != 1 or len(completions) != 1:
        raise ValueError("capture must contain exactly one configuration and completion")
    config, complete = configurations[0], completions[0]
    # gaspp parses its requested horizon through the documented float variable.
    native_horizon = struct.unpack("f", struct.pack("f", stage))[0]
    if config.get("horizon") != native_horizon or complete.get("horizon") != native_horizon:
        raise ValueError("capture horizon differs from the requested legacy horizon")
    if config.get("topology_simplification") != 0 or config.get("geometry_simplification") != 0:
        raise ValueError("capture did not disable legacy simplification explicitly")
    axes = [row for row in rows if row["record_kind"] == "axis_snapshot"]
    geometries = [row for row in rows if row["record_kind"] == "geometry"]
    if complete.get("axis_count") != len(axes) or complete.get("geometry_count") != len(geometries):
        raise ValueError("final C++ row counts disagree with the completion record")
    if len({row.get("axis_id") for row in axes}) != len(axes) or (not geometry and geometries):
        raise ValueError("duplicate final axes or unexpected geometry rows")
    active = None
    next_event = 1
    for row in rows:
        kind = row["record_kind"]
        if kind == "bud_event_begin":
            if active is not None or row.get("event_index") != next_event:
                raise ValueError("unclosed or out-of-order C++ bud event")
            active = row
            next_event += 1
        elif kind == "bud_event_end":
            if active is None or any(row.get(key) != active.get(key) for key in ("event_index", "time", "axis_id", "parent_axis_id")):
                raise ValueError("C++ bud end does not match its begin record")
            active = None
        elif kind in ("pruning_progressive", "pruning_total"):
            if active is None or active.get("death_before") != 1 or any(row.get(key) != active.get(key) for key in ("time", "axis_id")):
                raise ValueError("C++ pruning effect has no matching dispatch")
            active = None
    if active is not None:
        raise ValueError("C++ bud dispatch has no completed growth or pruning observation")


def build(args: argparse.Namespace) -> None:
    protected_source = args.source_root.resolve()
    source = protected_source
    if (source / "src/VitisCore").is_dir():
        source /= "src"
    target = args.build_root.resolve()
    if target == protected_source or target.is_relative_to(protected_source):
        raise ValueError("build output must be outside the read-only historical source tree")
    if target.exists():
        raise ValueError(f"build directory already exists: {target}")
    original = source_inventory(source)
    for name in SOURCES:
        if name not in original:
            raise ValueError(f"missing historical source file: {name}")
    target.mkdir(parents=True)
    copied = target / "src"
    shutil.copytree(source, copied, ignore=shutil.ignore_patterns(".svn", ".deps", ".libs", "*.o", "*.lo", "*.la"))
    patches = instrument(source, copied)
    compatibility_patches = compatibility(source, copied)
    header = Path(__file__).with_name("oracle_trace.hpp")
    shutil.copyfile(header, target / header.name)
    includes = [f"-I/work/src/{name}" for name in INCLUDES]
    compiler = ["g++", "-std=gnu++11", "-O0", "-g", "-fpermissive", "-DSTATIC_LIB", "-include", "/work/oracle_trace.hpp", "-Wno-deprecated-declarations", *includes, *[f"/work/src/{name}" for name in SOURCES], "-o", "/work/gaspp-oracle"]
    inspected = subprocess.run(["docker", "image", "inspect", args.image], check=True, capture_output=True, text=True)
    image = json.loads(inspected.stdout)[0]
    if image["Id"] != IMAGE or image["Architecture"] != "arm64" or image["Os"] != "linux":
        raise ValueError("oracle compiler image differs from the reviewed Linux arm64 GCC 15.2 image")
    command = docker_prefix(args.image, [(target, "/work", False)]) + ["g++", args.image, *compiler[1:]]
    with (target / "compile.log").open("wb") as log:
        compiled = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT, timeout=180)
    if compiled.returncode:
        raise ValueError(f"C++ compilation failed; retained {target / 'compile.log'}")
    compiler_info = subprocess.run(docker_prefix(args.image, []) + ["g++", args.image, "--version"], check=True, capture_output=True, text=True).stdout
    observed = source_inventory(copied)
    manifest = {"schema_version": 1, "producer_version": VERSION, "producer_path": "reference/legacy/cpp/capture_mechanisms.py", "producer_sha256": digest(Path(__file__).read_bytes()), "instrumentation_path": "reference/legacy/cpp/oracle_trace.hpp", "instrumentation_sha256": digest(header.read_bytes()), "source_root": str(source), "source_revision": "external_working_tree_identified_by_content_hashes", "source_tree_sha256": tree_hash(original), "instrumented_source_tree_sha256": tree_hash(observed), "source_inventory": original, "observed_source_inventory": observed, "observer_patches": patches, "compatibility_source_patches": compatibility_patches, "compiler": compiler_info, "platform": "linux/arm64", "image_sha256": image["Id"], "compile_command": command, "binary_sha256": digest((target / "gaspp-oracle").read_bytes()), "compile_log_sha256": digest((target / "compile.log").read_bytes()), "sanitizer_status": "not_run", "scientific_boundary": "instrumented historical source; no source-to-archived-binary revision identity or biological validation claimed"}
    if source_inventory(source) != original:
        raise ValueError("source tree changed during oracle compilation")
    write_json(target / "build-manifest.json", manifest)
    print(json.dumps({"build_root": str(target), "build_manifest_sha256": digest((target / "build-manifest.json").read_bytes()), "binary_sha256": manifest["binary_sha256"]}))


def capture(args: argparse.Namespace) -> None:
    build_root = args.build_root.resolve()
    manifest_path = build_root / "build-manifest.json"
    manifest = json.loads(manifest_path.read_text())
    if manifest["schema_version"] != 1 or digest((build_root / "gaspp-oracle").read_bytes()) != manifest["binary_sha256"]:
        raise ValueError("unsupported or modified oracle build")
    producer_sha256 = digest(Path(__file__).read_bytes())
    if producer_sha256 != manifest["producer_sha256"] or digest(Path(__file__).with_name("oracle_trace.hpp").read_bytes()) != manifest["instrumentation_sha256"]:
        raise ValueError("producer or instrumentation changed since oracle compilation")
    if manifest["image_sha256"] != IMAGE or manifest["platform"] != "linux/arm64":
        raise ValueError("unreviewed oracle compiler image or platform")
    if source_inventory(build_root / "src") != manifest["observed_source_inventory"]:
        raise ValueError("retained observed C++ source changed since compilation")
    if not math.isfinite(args.stage) or args.stage <= 0 or args.seed < 0:
        raise ValueError("stage must be finite and positive, seed nonnegative")
    output = args.output_root.resolve()
    if output.exists():
        raise ValueError(f"capture directory already exists: {output}")
    parameter = args.input.resolve()
    parameter_sha256 = digest(parameter.read_bytes())
    output.mkdir(parents=True)
    runs = []
    for run_id in (1, 2):
        path = output / f"run-{run_id}.jsonl"
        command = docker_prefix(manifest["image_sha256"], [(build_root, "/build", True), (parameter.parent, "/input", True), (output, "/output", False)])
        # Environment is passed to env inside the container, never to a shell.
        command += ["env", manifest["image_sha256"], f"AMAPSIM_ORACLE_TRACE=/output/{path.name}", f"AMAPSIM_ORACLE_GEOMETRY={int(args.geometry)}", "/build/gaspp-oracle", f"/input/{parameter.name}", format(args.stage, ".17g"), str(args.seed), "-S0", "-s0", "-o/output/unused"]
        result = subprocess.run(command, capture_output=True, timeout=30)
        (output / f"run-{run_id}.stdout").write_bytes(result.stdout)
        (output / f"run-{run_id}.stderr").write_bytes(result.stderr)
        if result.returncode != 1:
            raise ValueError(f"source gaspp returned {result.returncode}; expected historical status 1; retained incomplete capture")
        rows = [json.loads(line) for line in path.read_text().splitlines()]
        validate_capture_rows(rows, args.stage, args.geometry)
        if result.stderr:
            raise ValueError("oracle wrote stderr diagnostics; capture requires review")
        runs.append({"run_id": run_id, "path": path.name, "sha256": digest(path.read_bytes()), "normalization": "none_raw_observation_only", "gaspp_exit_status": result.returncode, "harness_exit_status": 0, "sanitizer_status": "not_run", "record_count": len(rows), "command": command})
    if runs[0]["sha256"] != runs[1]["sha256"]:
        raise ValueError("independent C++ captures are not byte-identical")
    if digest(parameter.read_bytes()) != parameter_sha256:
        raise ValueError("parameter input changed during capture")
    if digest(Path(__file__).read_bytes()) != producer_sha256:
        raise ValueError("capture producer changed during execution")
    capture_manifest = {"schema_version": 1, "oracle": "native_cpp_instrumented_source", "parameter_origin": "caller_provided_not_classified_by_producer", "stage": args.stage, "seed": args.seed, "geometry": args.geometry, "parameter_path": str(parameter), "parameter_sha256": parameter_sha256, "build_manifest_sha256": digest(manifest_path.read_bytes()), "source_tree_sha256": manifest["source_tree_sha256"], "instrumented_source_tree_sha256": manifest["instrumented_source_tree_sha256"], "binary_sha256": manifest["binary_sha256"], "producer_sha256": manifest["producer_sha256"], "instrumentation_sha256": manifest["instrumentation_sha256"], "compatibility_source_patches": manifest["compatibility_source_patches"], "compiler": manifest["compiler"], "platform": manifest["platform"], "source_revision": manifest["source_revision"], "image_sha256": manifest["image_sha256"], "sanitizer_status": "not_run", "runs": runs, "units": "native legacy model length units; no physical conversion inferred", "indexing": {"axis_id": "one-based observer-local creation ordinal; primary 1; absent parent 0", "event_index": "one-based Bud dispatch order including pruning", "source_indices": "zero-based source getters; -1 means absent growth unit", "mechanism_source_codes": {"1": "immediate", "2": "delayed_type_1", "3": "delayed_type_2", "4": "traumatic", "6": "cycle_delayed"}, "end_unit_bits": {"1": "FINISHED", "2": "ENDGU", "4": "ENDCYCLE"}}, "limitations": ["no RNG draw trace", "source death is overloaded for scheduled pruning; physiological death is observed before that assignment", "full precision values do not remove historical float arithmetic", "not an exact runtime checkpoint", "independent source and archived binary are distinct oracles"]}
    write_json(output / "capture-manifest.json", capture_manifest)
    print(json.dumps({"output_root": str(output), "capture_manifest_sha256": digest((output / "capture-manifest.json").read_bytes()), "raw_sha256": runs[0]["sha256"], "record_count": runs[0]["record_count"]}))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="operation", required=True)
    make = sub.add_parser("build")
    make.add_argument("--source-root", required=True, type=Path)
    make.add_argument("--build-root", required=True, type=Path)
    make.add_argument("--image", default=IMAGE)
    run = sub.add_parser("capture")
    run.add_argument("--build-root", required=True, type=Path)
    run.add_argument("--input", required=True, type=Path)
    run.add_argument("--stage", required=True, type=float)
    run.add_argument("--seed", required=True, type=int)
    run.add_argument("--output-root", required=True, type=Path)
    run.add_argument("--geometry", action="store_true")
    args = parser.parse_args()
    try:
        (build if args.operation == "build" else capture)(args)
    except (ValueError, OSError, subprocess.SubprocessError, json.JSONDecodeError) as error:
        print(f"oracle error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
