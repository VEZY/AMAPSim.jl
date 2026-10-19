#!/usr/bin/env python3
"""Predict the scoped C++ frame residual without any Julia observations.

Run alone for the independent scalar calculation; pass --verify-captures to
check both retained repeats of both forced-cycle seeds. Only repository-relative
fixture paths and content hashes enter the public report. All lengths are in
native legacy model units; no physical conversion is inferred.

Reviewed C++ contracts in source tree 30459faa...:
  GeomBrancAMAP.cpp325-329: replace near-vertical main X by Float32(.0001).
  GeomBrancAMAP.cpp715-729/789: normalize main, then alias axeInsertionOn.
  GeomBrancAMAP.cpp808-892: rotate the third internode by .5 legacy degrees.
  Matrix.cpp536-563: Float32 axisRotation and matrix multiplication.
  Vector.cpp143-152/184-189: Float32 scaling and normalization.

These fixtures have length .1, zero mechanical bending, a .5-degree planar
sympodial turn at internode three, and four primary internodes. The calculation
reduces that source path to its X/Z plane. The C++ trace is consulted only after
the prediction, to check its coordinates rather than construct them.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct

VERSION = 1
SOURCE_TREE_SHA256 = "30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273"
CASES = ("cycle-delayed-forced", "cycle-delayed-forced-second-seed")


def f32(value):
    return struct.unpack("f", struct.pack("f", value))[0]


def prediction():
    epsilon, length = f32(.0001), f32(.1)
    theta = f32(.5 * .0174533)
    cosine, sine = f32(math.cos(theta)), f32(math.sin(theta))
    position, direction = (f32(0), length), (f32(0), f32(1))
    tips = [position]
    for ordinal in (2, 3, 4):
        magnitude = f32(math.sqrt(f32(f32(direction[0] ** 2) + f32(direction[1] ** 2))))
        direction = tuple(f32(component / magnitude) for component in direction)
        if abs(direction[0]) < .0001:
            direction = (epsilon, direction[1])
        if ordinal == 3:
            direction = (
                f32(f32(cosine * direction[0]) + f32(sine * direction[1])),
                f32(f32(cosine * direction[1]) - f32(sine * direction[0])),
            )
        position = tuple(f32(p + f32(d * length)) for p, d in zip(position, direction))
        tips.append(position)
    proper_sine, proper_cosine = math.sin(.5 * .0174533), math.cos(.5 * .0174533)
    proper = [(0.0, .1), (0.0, .2)] + [
        (n * .1 * proper_sine, .2 + n * .1 * proper_cosine) for n in (1, 2)
    ]
    xx_bounds = []
    for ordinal in (2, 3, 4):
        nominal = (ordinal - 1) * .1 * .0001
        interval = {
            "internode_ordinal": ordinal,
            "nominal_absolute_difference": nominal,
            "min_absolute_difference": nominal - 1e-7,
            "max_absolute_difference": nominal + 1e-7,
        }
        difference = abs(proper[ordinal - 1][0] - tips[ordinal - 1][0])
        assert interval["min_absolute_difference"] <= difference <= interval["max_absolute_difference"]
        xx_bounds.append(interval)
    leading_z_coupling = 2 * .1 * .0001 * proper_sine
    z_rounding_budget = 2 ** -25  # One Float32 ULP for a coordinate in [.25,.5).
    z_difference = proper[-1][1] - tips[-1][1]
    assert abs(z_difference - leading_z_coupling) < z_rounding_budget
    assert leading_z_coupling - z_rounding_budget > 1e-7
    return {
        "schema_version": 1, "analysis_version": VERSION,
        "units": "native legacy model length units; no physical conversion inferred",
        "source_tree_sha256": SOURCE_TREE_SHA256,
        "scope": "four-primary-internode forced-cycle profiles with .1 length and .5-degree sympodial turn",
        "float32_tips_xz": tips, "proper_tips_xz": proper,
        "xx_bounds": xx_bounds,
        "xx_half_width": 1e-7,
        "xx_bound_basis": "(ordinal-1)*epsilon*length, with fixed float/protocol envelope; no observed-residual fit",
        "predicted_z4_absolute_difference": z_difference,
        "leading_z_cross_coupling": leading_z_coupling,
        "remaining_float32_difference": z_difference - leading_z_coupling,
        "z_rounding_budget": z_rounding_budget,
        "z4_min_absolute_difference": leading_z_coupling - z_rounding_budget,
        "z4_max_absolute_difference": leading_z_coupling + z_rounding_budget,
    }


def verify_captures(result, repository):
    verified = []
    for case in CASES:
        for run in (1, 2):
            relative = Path("test/fixtures/cpp_mechanisms") / case / f"run-{run}.jsonl"
            raw_bytes = (repository / relative).read_bytes()
            records = [json.loads(line) for line in raw_bytes.splitlines()]
            geometry = [row for row in records if row["record_kind"] == "geometry"]
            if any(row["axis_id"] != 1 for row in geometry):
                raise ValueError("scalar proof requires primary-axis geometry only")
            observed = [(row["tip_x"], row["tip_z"]) for row in geometry]
            if observed != result["float32_tips_xz"]:
                raise ValueError(f"independent prediction differs from retained raw coordinates: {relative.as_posix()}")
            verified.append({
                "path": relative.as_posix(), "sha256": hashlib.sha256(raw_bytes).hexdigest(),
                "geometry_rows": len(observed), "all_predicted_coordinates_equal_raw": True,
            })
    return verified


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify-captures", action="store_true")
    args = parser.parse_args()
    result = prediction()
    result["analysis_script_sha256"] = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
    if args.verify_captures:
        result["verified_captures"] = verify_captures(result, Path(__file__).resolve().parents[3])
    print(json.dumps(result, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
