#!/usr/bin/env python3
"""Capture tiny native attachment/primary references; keep all builds temporary."""
from __future__ import annotations
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
HARNESS = HERE / "attachment_and_primary.cpp"
IMAGE = "sha256:7fdd5dc27e319623cb87a34be40eb4a6775933076fd1ae04e83966ddf02e7cf8"
SOURCE_PATHS = ["VitisCore/Vector.cpp", "VitisCore/Matrix.cpp", "VitisCore/Archive.cpp",
    "VitisCore/VitisObject.cpp", "VitisCore/Include/UtilMath.h",
    "VitisModels/AmapSimMod/GeomBrancAMAP.cpp", "VitisCore/GeomBrancCone.cpp"]

def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()

def write_json(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True, allow_nan=False) + "\n")

def docker(source, work, entrypoint, readonly):
    return ["docker", "run", "--rm", "--pull=never", "--network=none", "--read-only",
        "--cap-drop=ALL", "--security-opt=no-new-privileges", "--pids-limit=128",
        "--user", f"{os.getuid()}:{os.getgid()}", "--tmpfs", "/tmp:rw,nosuid,nodev,exec,size=128m",
        "--mount", f"type=bind,src={source},dst=/native,readonly",
        "--mount", f"type=bind,src={work},dst=/work" + (",readonly" if readonly else ""),
        "--workdir", "/tmp", "--entrypoint", entrypoint, IMAGE]

def dot(a, b):
    return sum(x * y for x, y in zip(a, b))

def unit(vector):
    magnitude = math.sqrt(dot(vector, vector))
    return [x / magnitude for x in vector]

def proper_boundary(row):
    main = unit(row["main"])
    projection = dot(main, row["secondary"])
    secondary = unit([x - projection * y for x, y in zip(row["secondary"], main)])
    normal = unit([main[1]*secondary[2]-main[2]*secondary[1],
        main[2]*secondary[0]-main[0]*secondary[2],
        main[0]*secondary[1]-main[1]*secondary[0]])
    return dict(name=row["name"], main=main, secondary=secondary, normal=normal)

def capture(source, output):
    if output.exists():
        raise ValueError("new output directory required")
    source_hashes = {name: sha(source / name) for name in SOURCE_PATHS}
    with tempfile.TemporaryDirectory(prefix="amapsim-attachment-native-", dir="/private/tmp") as tmp:
        work = Path(tmp)
        shutil.copyfile(HARNESS, work / "oracle.cpp")
        flags = ["-std=gnu++11", "-O0", "-fpermissive", "-DSTATIC_LIB", "-w",
            "-I/native/VitisCore/Include", "-I/native/VitisCore/Utilities",
            "-I/native/VitisModels/digR", "/work/oracle.cpp"]
        flags += [f"/native/{name}" for name in SOURCE_PATHS[:4]]
        flags += ["-o", "/work/oracle"]
        build = subprocess.run(docker(source, work, "g++", False) + flags,
            capture_output=True, timeout=60)
        if build.returncode:
            diagnostics = build.stderr.decode(errors="replace").splitlines()
            errors = [line for line in diagnostics if "error:" in line or "undefined reference" in line]
            raise RuntimeError("\n".join(errors) if errors else "\n".join(diagnostics[-25:]))
        run = docker(source, work, "/work/oracle", True)
        first = subprocess.run(run, check=True, capture_output=True, timeout=10)
        second = subprocess.run(run, check=True, capture_output=True, timeout=10)
        if first.stderr or second.stderr or first.stdout != second.stdout:
            raise ValueError("native repeat differs or emits stderr")
        binary_hash = sha(work / "oracle")
        compiler = subprocess.run(docker(source, work, "g++", True) + ["--version"],
            check=True, capture_output=True, timeout=10).stdout.decode().splitlines()[0]
    if source_hashes != {name: sha(source / name) for name in SOURCE_PATHS}:
        raise ValueError("native input changed during capture")
    rows = [json.loads(line) for line in first.stdout.splitlines()]
    if len(rows) != 4 or sum(row["kind"] == "primary" for row in rows) != 2:
        raise ValueError("unexpected native case coverage")
    output.mkdir(parents=True)
    (output / "raw.jsonl").write_bytes(first.stdout)
    write_json(output / "proper_boundaries.json",
        [proper_boundary(row) for row in rows if row["kind"] == "primary"])
    receipt = dict(schema_version=1, expected_data_origin="native_cpp_tiny_attachment_primary",
        image_sha256=IMAGE, compiler=compiler, compile_flags=flags,
        native_sources=source_hashes, harness_sha256=sha(HARNESS), producer_sha256=sha(__file__),
        binary_sha256=binary_hash, raw_sha256=sha(output / "raw.jsonl"),
        proper_boundaries_sha256=sha(output / "proper_boundaries.json"),
        native_repetitions=2, repeated_raw_identical=True, random_draws=0,
        effective_input_contract="fixed observed Alea value or authored scalar; no RNG reseeding or draw",
        radial_child_stage="after native mode-8 bending; authored raw directions in edge cases",
        boundary_contract="raw native vectors retained; separate Python Gram-Schmidt proper-boundary derivation",
        source_operations="GeomBrancAMAP.cpp:308-338,362-373,446-453,468-478; GeomBrancCone.cpp:140-155; UtilMath.h:222-226")
    write_json(output / "provenance.json", receipt)
    print(json.dumps(dict(rows=len(rows), native_repetitions=2,
        raw_sha256=receipt["raw_sha256"], output=str(output))))

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", required=True, type=Path, help="historical native src directory")
    parser.add_argument("--output", required=True, type=Path, help="new compact fixture directory")
    args = parser.parse_args()
    capture(args.source.resolve(), args.output.resolve())
