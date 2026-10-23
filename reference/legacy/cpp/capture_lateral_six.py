#!/usr/bin/env python3
"""Extend the compact native oracle with separate-reference lateral mode 6."""
from __future__ import annotations
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import capture_attachment_primary as base

HERE = Path(__file__).resolve().parent
HARNESS = HERE / "lateral_six_insertion.cpp"

def capture(source, output):
    if output.exists():
        raise ValueError("new output directory required")
    source_hashes = {name: base.sha(source / name) for name in base.SOURCE_PATHS}
    with tempfile.TemporaryDirectory(prefix="amapsim-lateral-six-native-", dir="/private/tmp") as tmp:
        work = Path(tmp)
        shutil.copyfile(HARNESS, work / "oracle.cpp")
        shutil.copyfile(base.HARNESS, work / base.HARNESS.name)
        flags = ["-std=gnu++11", "-O0", "-fpermissive", "-DSTATIC_LIB", "-w",
            "-I/native/VitisCore/Include", "-I/native/VitisCore/Utilities",
            "-I/native/VitisModels/digR", "/work/oracle.cpp"]
        flags += [f"/native/{name}" for name in base.SOURCE_PATHS[:4]]
        flags += ["-o", "/work/oracle"]
        build = subprocess.run(base.docker(source, work, "g++", False) + flags,
            capture_output=True, timeout=60)
        if build.returncode:
            diagnostics = build.stderr.decode(errors="replace").splitlines()
            errors = [line for line in diagnostics if "error:" in line or "undefined reference" in line]
            raise RuntimeError("\n".join(errors) if errors else "\n".join(diagnostics[-25:]))
        command = base.docker(source, work, "/work/oracle", True)
        first = subprocess.run(command, check=True, capture_output=True, timeout=10)
        second = subprocess.run(command, check=True, capture_output=True, timeout=10)
        if first.stderr or second.stderr or first.stdout != second.stdout:
            raise ValueError("native repeat differs or emits stderr")
        binary_hash = base.sha(work / "oracle")
    if source_hashes != {name: base.sha(source / name) for name in base.SOURCE_PATHS}:
        raise ValueError("native input changed during capture")
    rows = [json.loads(line) for line in first.stdout.splitlines()]
    if len(rows) != 8 or any(row["kind"] != "lateral_mode6" for row in rows):
        raise ValueError("unexpected native lateral coverage")
    if [row["guard_applied"] for row in rows] != [True, True, False, True, False, True, False, True]:
        raise ValueError("epsilon controls do not straddle native guard")
    output.mkdir(parents=True)
    raw_path = output / "lateral_six_raw.jsonl"
    boundary_path = output / "lateral_six_proper_boundaries.json"
    raw_path.write_bytes(first.stdout)
    boundaries = [base.proper_boundary(row) for row in rows]
    base.write_json(boundary_path, boundaries)
    cases_path = output / "lateral_six_cases.toml"
    lines = ['schema_version = 1', f'raw_sha256 = "{base.sha(raw_path)}"',
        f'proper_boundaries_sha256 = "{base.sha(boundary_path)}"']
    for row, boundary in zip(rows, boundaries):
        lines += ["", "[[cases]]"]
        values = dict(name=row["name"], guard_applied=row["guard_applied"],
            insertion=row["realized_insertion"], phyllotaxy=row["realized_phyllotaxy"])
        for axis in ("main", "secondary", "normal"):
            values[f"input_{axis}"] = row[f"input_{axis}"]
            values[f"expected_{axis}"] = boundary[axis]
        lines += [f"{key} = {json.dumps(value, allow_nan=False)}" for key, value in values.items()]
    cases_path.write_text("\n".join(lines) + "\n")
    nested_max = 0
    for row, boundary in zip(rows, boundaries):
        alternative = base.proper_boundary(dict(row["nested"], name=row["name"]))
        nested_max = max(nested_max, max(abs(a-b) for axis in ("main", "secondary", "normal")
            for a, b in zip(boundary[axis], alternative[axis])))
    receipt = dict(schema_version=1, expected_data_origin="native_cpp_tiny_lateral_mode6",
        image_sha256=base.IMAGE, compile_flags=flags, native_sources=source_hashes,
        harness_sha256=base.sha(HARNESS), reused_harness_sha256=base.sha(base.HARNESS),
        producer_sha256=base.sha(__file__), reused_producer_sha256=base.sha(base.__file__),
        binary_sha256=binary_hash, raw_sha256=base.sha(raw_path),
        proper_boundaries_sha256=base.sha(boundary_path), native_repetitions=2,
        portable_cases_sha256=base.sha(cases_path),
        repeated_raw_identical=True, random_draws=0, case_count=8,
        guard_outcomes=[row["guard_applied"] for row in rows],
        source_vs_nested_max=max(row["source_vs_nested_max"] for row in rows),
        proper_boundary_source_vs_nested_max=nested_max,
        boundary_contract="authored Float64 proper input; raw native Float32 output; separate Python Gram-Schmidt proper boundary",
        source_operations="GeomBrancAMAP.cpp:325-329,446-453,104-128; native Matrix4/Vector3/projection_plan",
        scope="realized angles supplied directly; no randomization, draw, architecture, or mutation of native sources")
    base.write_json(output / "lateral_six_provenance.json", receipt)
    print(json.dumps(dict(rows=8, raw_sha256=receipt["raw_sha256"],
        source_vs_nested_max=receipt["source_vs_nested_max"], output=str(output))))

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    capture(args.source.resolve(), args.output.resolve())
