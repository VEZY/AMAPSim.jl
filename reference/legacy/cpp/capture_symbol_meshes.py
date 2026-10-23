#!/usr/bin/env python3
"""Bounded native symbol inventory and original SMB polygon materialization."""
from __future__ import annotations
import argparse
from collections import Counter
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import tomllib
import capture_geometry_profiles as profiles
import capture_mechanisms as legacy
from extract_mechanisms import toml_bytes

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
real_run = subprocess.run
deadline = 0.0
process_seconds = 0.0

def run(*args, **kwargs):
    global process_seconds
    remaining = deadline - time.monotonic()
    if remaining <= 0:
        raise TimeoutError("300-second native process budget exhausted")
    kwargs["timeout"] = min(kwargs.get("timeout", remaining), remaining)
    start = time.monotonic()
    try:
        return real_run(*args, **kwargs)
    finally:
        process_seconds += time.monotonic() - start

def data_table(path):
    lines = path.read_text().splitlines()
    count = int(lines[0].split()[0])
    return {int(parts[1]): dict(dta_label=parts[0], resource_name=parts[2])
        for parts in (line.split() for line in lines[1:count+1])}

def inventory(profile, archive, work):
    case = profiles.CASES[profile]
    build = work / ("build-" + profile)
    base = profiles.build(profile, archive, build)
    observer = build / "geometry_profiles_observer.cpp"
    observer.rename(build / "prior_geometry_profiles_observer.cpp")
    shutil.copyfile(HERE / "symbol_inventory_observer.cpp", observer)
    result = run(base["compile_command"], capture_output=True, timeout=90)
    if result.returncode:
        raise RuntimeError(result.stderr.decode(errors="replace")[-2000:])
    fixture = REPO / "test/fixtures" / case["fixture"]
    output = work / (profile + "-capture")
    output.mkdir()
    command = legacy.docker_prefix(legacy.IMAGE, [(build, "/build", True),
        (fixture, "/input", True), (output, "/output", False)]) + ["env", legacy.IMAGE,
        "LC_ALL=C", "AMAPSIM_ORACLE_TRACE=/output/raw.jsonl", "AMAPSIM_ORACLE_GEOMETRY=0",
        "AMAPSIM_ENDPOINT_MODE=replay", "AMAPSIM_ENDPOINT_TAPE=/input/uniforms.txt",
        "/build/gaspp-geometry-profiles", "/input/input.fpa", "2", "1", "-S0", "-s0", "-o/output/unused"]
    raw = []
    for _ in range(2):
        result = run(command, capture_output=True, timeout=30)
        if result.returncode != 1 or result.stderr:
            raise RuntimeError("unexpected native profile exit/stderr")
        raw.append((output / "raw.jsonl").read_bytes())
    if raw[0] != raw[1]:
        raise ValueError("native inventory capture repeat differs")
    lines = raw[0].splitlines(keepends=True)
    pairs = [(line, json.loads(line)) for line in lines]
    new_kind = lambda row: row["record_kind"].startswith("geometry_symbol_")
    old_geometry = b"".join(line for line, row in pairs
        if row["record_kind"].startswith("geometry_") and not new_kind(row))
    published = REPO / "test/fixtures/geometry_profiles_replay" / profile
    if old_geometry != (published / "geometry.jsonl").read_bytes():
        raise ValueError("published native geometry observations changed")
    architecture = b"".join(line for line, row in pairs if not row["record_kind"].startswith("geometry_"))
    if architecture != (archive / case["replay"] / "raw.jsonl").read_bytes():
        raise ValueError("published native architecture changed")
    owners = [row for _, row in pairs if row["record_kind"] == "geometry_symbol_owner"]
    complete = [row for _, row in pairs if row["record_kind"] == "geometry_symbol_inventory_complete"]
    if len(complete) != 1 or complete[0]["all_carrier_count"] != len(owners):
        raise ValueError("incomplete native carrier inventory")
    observed = legacy.source_inventory(build / "src")
    if observed != base["observed_source_inventory"]:
        raise ValueError("instrumented native source changed")
    return owners, complete[0], dict(profile=profile, repeated_capture_identical=True,
        architecture_byteidentical=True, geometry_byteidentical=True,
        full_capture_sha256=profiles.hashlib.sha256(raw[0]).hexdigest(),
        source_tree_sha256=base["source_tree_sha256"],
        instrumented_source_tree_sha256=base["instrumented_source_tree_sha256"],
        parent_build_manifest_sha256=profiles.sha(build / "geometry-build-manifest.json"),
        binary_sha256=profiles.sha(build / "gaspp-geometry-profiles"),
        input_sha256=profiles.sha(fixture / "input.fpa"),
        uniforms_sha256=profiles.sha(fixture / "uniforms.txt"),
        all_carrier_count=len(owners), cone_carrier_count=complete[0]["cone_carrier_count"],
        other_carrier_count=complete[0]["other_carrier_count"])

def capture(native_root, archive, destination):
    global deadline
    destination = Path(destination).resolve()
    if destination == REPO or REPO in destination.parents:
        raise ValueError("Historical SMB assets and generated meshes must remain outside the repository")
    if destination.exists():
        raise ValueError("new output directory required")
    deadline = time.monotonic() + 300
    source = native_root / "thevitisnew/src"
    resources = native_root / "AmapSimEnv/symboles"
    native_files = ["VitisPlugins/OutputObj/Symbole.h", "VitisPlugins/OutputObj/common.cpp",
        "VitisPlugins/OutputObj/common.h", "VitisPlugins/OutputObj/ObjFormat.cpp",
        "VitisCore/PlantBuilder.cpp", "VitisModels/AmapSimMod/Include/AmapSimMod.h"]
    hashes = {name: profiles.sha(source / name) for name in native_files}
    profile_tables = {}
    instances, receipts, requests = [], [], []
    with tempfile.TemporaryDirectory(prefix="amapsim-symbol-meshes-", dir="/private/tmp") as tmp:
        work = Path(tmp)
        # Keep the existing producer's checks and instrumentation unchanged.
        subprocess.run = run
        try:
            for profile, relative in [("rauh", "ParameterFiles.archi/mod_Rauh"),
                    ("merisier", "ParameterFiles.Plant/merisier")]:
                owners, summary, receipt = inventory(profile, archive, work)
                base_path = native_root / "AmapSimEnv/bdd" / relative
                dta, fca = Path(str(base_path) + ".dta"), Path(str(base_path) + ".fca")
                table = data_table(dta)
                profile_tables[profile] = table
                receipt.update(dta_sha256=profiles.sha(dta), fca_sha256=profiles.sha(fca))
                receipts.append(receipt)
                reference = tomllib.loads((REPO / "test/fixtures/geometry_profiles_replay" /
                    profile / "reference.toml").read_text())
                geometry = {(row["axis_id"], row["axis_internode_index_zero_based"]): row
                    for row in reference["organs"]}
                seen = set()
                for row in owners:
                    key = row["axis_id"], row["axis_internode_index_zero_based"]
                    if key not in geometry:
                        raise ValueError("native symbol owner absent from geometry fixture")
                    spec = table.get(row["symbol_id"], {})
                    resource = resources / (spec.get("resource_name", "missing") + ".smb")
                    instance = {k:v for k,v in row.items() if k not in ("schema_version", "record_kind")}
                    instance.update(profile=profile, resource_available=resource.is_file(), **spec)
                    if resource.is_file():
                        instance["resource_sha256"] = profiles.sha(resource)
                    instances.append(instance)
                    if resource.is_file() and spec["resource_name"] not in seen:
                        seen.add(spec["resource_name"])
                        organ = geometry[key]
                        requests.append(dict(name=profile + "-" + spec["resource_name"],
                            scope="actual_profile_representative", profile=profile,
                            axis_id=key[0], axis_internode_index_zero_based=key[1],
                            symbol_id=row["symbol_id"], **spec,
                            source_length_cm=organ["length"], bottom_diameter_cm=organ["diameter_bottom"],
                            top_diameter_cm=organ["diameter_top"], source_main=organ["frame_main"],
                            source_secondary=organ["frame_secondary"], source_normal=organ["frame_normal"],
                            source_base_cm=[a+b for a,b in zip(organ["base"], summary["plant_geometry_position"])]))
            # A DTA-authenticated fruit asset is a separate shape, not a claim
            # that a fruit exists on either stage-two plant.
            fruit = profile_tables["merisier"][9]
            requests.append(dict(name="standalone-" + fruit["resource_name"],
                scope="standalone_native_asset", profile="merisier_resource_only", axis_id=0,
                axis_internode_index_zero_based=-1, symbol_id=9, **fruit,
                source_length_cm=7.0, bottom_diameter_cm=2.0, top_diameter_cm=1.0,
                source_main=[0,0,1], source_secondary=[1,0,0], source_normal=[0,1,0], source_base_cm=[1,2,3]))
            shutil.copyfile(HERE / "smb_symbol_observer.cpp", work / "smb_symbol_observer.cpp")
            flags = ["-std=gnu++11", "-O0", "-fpermissive", "-w",
                "-I/native/VitisPlugins/OutputObj", "/work/smb_symbol_observer.cpp",
                "/native/VitisPlugins/OutputObj/common.cpp", "-o", "/work/smb-symbol"]
            command = legacy.docker_prefix(legacy.IMAGE, [(source, "/native", True), (work, "/work", False)])
            result = run(command + ["g++", legacy.IMAGE, *flags], capture_output=True, timeout=60)
            if result.returncode:
                raise RuntimeError(result.stderr.decode(errors="replace")[-2000:])
            assets, cases, native_lines = {}, [], []
            for request in requests:
                resource = resources / (request["resource_name"] + ".smb")
                arguments = ["/assets/" + resource.name, request["name"],
                    str(request["bottom_diameter_cm"]), str(request["top_diameter_cm"]),
                    str(request["source_length_cm"])]
                arguments += [str(value) for field in ("source_main", "source_secondary", "source_normal", "source_base_cm")
                    for value in request[field]]
                command = legacy.docker_prefix(legacy.IMAGE, [(source, "/native", True),
                    (resources, "/assets", True), (work, "/work", True)]) + ["/work/smb-symbol", legacy.IMAGE, *arguments]
                first = run(command, check=True, capture_output=True, timeout=10)
                second = run(command, check=True, capture_output=True, timeout=10)
                if first.stderr or second.stderr or first.stdout != second.stdout:
                    raise ValueError("native SMB materialization repeat differs")
                native_lines.append(first.stdout)
                observed = json.loads(first.stdout)
                fields = ("reference_vertices", "reference_normals", "uv", "native_polygons", "face_types", "face_dimensions")
                asset = dict(name=request["resource_name"], resource_sha256=profiles.sha(resource),
                    dta_label=request["dta_label"], **{key:observed.pop(key) for key in fields})
                if asset["name"] in assets and assets[asset["name"]] != asset:
                    raise ValueError("shared native resource parse differs")
                assets[asset["name"]] = asset
                cases.append(dict(request, asset_name=asset["name"], **observed))
            smb_binary_hash = profiles.sha(work / "smb-symbol")
        finally:
            subprocess.run = real_run
    if hashes != {name: profiles.sha(source / name) for name in native_files}:
        raise ValueError("native symbol source changed")
    destination.mkdir(parents=True)
    (destination / "native_meshes.jsonl").write_bytes(b"".join(native_lines))
    inventory_doc = dict(schema_version=1, kind="native_carrier_symbol_inventory",
        classification="DTA label and SMB resource, never inferred from Nature", profiles=receipts,
        instances=instances)
    (destination / "inventory.toml").write_bytes(toml_bytes(inventory_doc))
    reference = dict(schema_version=1, expected_data_origin="original_cpp_Symbole_read_CalculerPoints",
        length_unit="m", area_unit="m^2", source_length_unit="cm", polygon_index_base=1,
        native_coordinate_contract="native world (-x,z,-y)/100; final Symbole assignments overwrite earlier block",
        native_matrix_layout="row-major 3x4; columns(main*length,normal,secondary,translation) with ObjFormat (y,-x,z) row mapping",
        taper_formula="dilat=reference_x*(top_diameter-bottom_diameter)+bottom_diameter; local=(x,y*dilat,z*dilat)",
        normal_contract="native forward transform and normalize, not inverse transpose or geometric face normals",
        triangulation_contract="native polygon boundaries retained; no native triangle tessellation exported",
        assets=list(assets.values()), cases=cases)
    (destination / "reference.toml").write_bytes(toml_bytes(reference))
    receipt = dict(schema_version=1, image_sha256=legacy.IMAGE, native_sources=hashes,
        process_budget_seconds=300, cumulative_process_seconds=process_seconds,
        smb_binary_sha256=smb_binary_hash, two_identical_materializations_per_case=True,
        all_profile_architecture_and_geometry_byteidentical=True, random_draws_by_observers=0,
        profile_count=2, owner_count=len(instances), asset_count=len(assets), case_count=len(cases),
        owner_counts_by_dta_label=dict(Counter(row.get("dta_label", "unmapped") for row in instances)),
        tools={name:profiles.sha(HERE/name) for name in (Path(__file__).name,
            "symbol_inventory_observer.cpp", "smb_symbol_observer.cpp", "capture_geometry_profiles.py",
            "geometry_profiles_observer.cpp", "geometry_profiles_observer.hpp")},
        artifacts={name:profiles.sha(destination/name) for name in ("reference.toml", "inventory.toml", "native_meshes.jsonl")})
    profiles.write_json(destination / "provenance.json", receipt)
    print(json.dumps({key:receipt[key] for key in ("owner_count", "asset_count", "case_count",
        "cumulative_process_seconds", "owner_counts_by_dta_label")}, sort_keys=True))

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--native-root", required=True, type=Path)
    parser.add_argument("--archive-root", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    capture(args.native_root.resolve(), args.archive_root.resolve(), args.output.resolve())
