#!/usr/bin/env python3
"""Create a deterministic materialized-mesh summary of one OPF 2.0 file."""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Any


SCHEMA_VERSION = 1
COORDINATE_FIELDS = ("XX", "YY", "ZZ")


class SummaryError(RuntimeError):
    pass


def local_name(tag: str) -> str:
    return tag.rsplit("}", 1)[-1].lower()


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def finite_number(value: str, context: str) -> float:
    try:
        number = float(value)
    except ValueError as error:
        raise SummaryError(f"{context} must be numeric, got {value!r}") from error
    if not math.isfinite(number):
        raise SummaryError(f"{context} must be finite")
    return number


def numeric_tokens(text: str | None, context: str) -> list[float]:
    return [finite_number(token, context) for token in (text or "").split()]


def integer_tokens(text: str | None, context: str) -> list[int]:
    values: list[int] = []
    for token in (text or "").split():
        try:
            value = int(token)
        except ValueError as error:
            raise SummaryError(f"{context} must contain integer indexes") from error
        if value < 0:
            raise SummaryError(f"{context} indexes must be non-negative")
        values.append(value)
    return values


def child(element: ET.Element, name: str) -> ET.Element | None:
    expected = name.lower()
    return next(
        (item for item in element if local_name(item.tag) == expected),
        None,
    )


def required_child_text(element: ET.Element, name: str, context: str) -> str:
    item = child(element, name)
    if item is None or item.text is None or not item.text.strip():
        raise SummaryError(f"{context} has no {name}")
    return item.text.strip()


def parse_bool(value: str, context: str) -> bool:
    normalized = value.lower()
    if normalized == "true":
        return True
    if normalized == "false":
        return False
    raise SummaryError(f"{context} must be true or false")


def parse_meshes(root: ET.Element, coordinate_scale: float) -> dict[int, dict[str, Any]]:
    section = next(
        (item for item in root if local_name(item.tag) == "meshbdd"),
        None,
    )
    if section is None:
        raise SummaryError("OPF has no meshBDD section")
    meshes: dict[int, dict[str, Any]] = {}
    for element in section:
        if local_name(element.tag) != "mesh":
            continue
        try:
            mesh_id = int(element.attrib["Id"])
        except (KeyError, ValueError) as error:
            raise SummaryError("OPF mesh requires an integer Id") from error
        if mesh_id in meshes:
            raise SummaryError(f"OPF mesh Id {mesh_id} occurs twice")
        point_values = numeric_tokens(
            required_child_text(element, "points", f"mesh {mesh_id}"),
            f"mesh {mesh_id} points",
        )
        if len(point_values) % 3 != 0 or not point_values:
            raise SummaryError(f"mesh {mesh_id} points must contain complete XYZ triples")
        points = [
            tuple(value / coordinate_scale for value in point_values[index : index + 3])
            for index in range(0, len(point_values), 3)
        ]
        faces_element = child(element, "faces")
        if faces_element is None:
            raise SummaryError(f"mesh {mesh_id} has no faces")
        face_elements = [
            item for item in faces_element if local_name(item.tag) == "face"
        ]
        if face_elements:
            faces = [
                integer_tokens(item.text, f"mesh {mesh_id} face")
                for item in face_elements
            ]
            if any(len(face) < 3 for face in faces):
                raise SummaryError(f"mesh {mesh_id} faces require at least three indexes")
            triangle_count = sum(len(face) - 2 for face in faces)
            used_indexes = [index for face in faces for index in face]
        else:
            indexes = integer_tokens(faces_element.text, f"mesh {mesh_id} faces")
            if len(indexes) % 3 != 0:
                raise SummaryError(
                    f"mesh {mesh_id} flat faces must contain complete triangles"
                )
            triangle_count = len(indexes) // 3
            used_indexes = indexes
        if used_indexes and max(used_indexes) >= len(points):
            raise SummaryError(f"mesh {mesh_id} face index exceeds its point count")
        enable_scale = parse_bool(
            element.attrib.get("enableScale", "true"),
            f"mesh {mesh_id} enableScale",
        )
        meshes[mesh_id] = {
            "points": points,
            "triangle_count": triangle_count,
            "enable_scale": enable_scale,
        }
    if not meshes:
        raise SummaryError("OPF meshBDD contains no meshes")
    return meshes


def parse_shapes(root: ET.Element, meshes: dict[int, dict[str, Any]]) -> dict[int, int]:
    section = next(
        (item for item in root if local_name(item.tag) == "shapebdd"),
        None,
    )
    if section is None:
        raise SummaryError("OPF has no shapeBDD section")
    shapes: dict[int, int] = {}
    for element in section:
        if local_name(element.tag) != "shape":
            continue
        try:
            shape_id = int(element.attrib["Id"])
            mesh_id = int(required_child_text(element, "meshIndex", f"shape {shape_id}"))
        except (KeyError, ValueError) as error:
            raise SummaryError("OPF shape requires integer Id and meshIndex") from error
        if shape_id in shapes:
            raise SummaryError(f"OPF shape Id {shape_id} occurs twice")
        if mesh_id not in meshes:
            raise SummaryError(f"shape {shape_id} references unknown mesh {mesh_id}")
        shapes[shape_id] = mesh_id
    if not shapes:
        raise SummaryError("OPF shapeBDD contains no shapes")
    return shapes


def material_count(root: ET.Element) -> int:
    section = next(
        (item for item in root if local_name(item.tag) == "materialbdd"),
        None,
    )
    if section is None:
        return 0
    return sum(local_name(item.tag) == "material" for item in section)


def tapered_point(
    point: tuple[float, float, float],
    points: list[tuple[float, float, float]],
    enabled: bool,
    d_up: float,
    d_down: float,
) -> tuple[float, float, float]:
    if not enabled or d_up == 1.0 or d_down == 1.0:
        return point
    x_min = min(item[0] for item in points)
    x_max = max(item[0] for item in points)
    delta_x = x_max - x_min
    if delta_x == 0:
        raise SummaryError("taper-enabled OPF mesh has zero extent along local X")
    factor = d_down - (d_down - d_up) * ((point[0] - x_min) / delta_x)
    return point[0], point[1] * factor, point[2] * factor


def transformed_point(
    point: tuple[float, float, float],
    matrix: list[float],
    coordinate_scale: float,
) -> tuple[float, float, float]:
    x, y, z = point
    return (
        matrix[0] * x + matrix[1] * y + matrix[2] * z + matrix[3] / coordinate_scale,
        matrix[4] * x + matrix[5] * y + matrix[6] * z + matrix[7] / coordinate_scale,
        matrix[8] * x + matrix[9] * y + matrix[10] * z + matrix[11] / coordinate_scale,
    )


def summarize_opf(
    path: Path,
    coordinate_scale: float = 1.0,
    coordinate_unit: str = "cm",
) -> dict[str, Any]:
    if not math.isfinite(coordinate_scale) or coordinate_scale <= 0:
        raise SummaryError("coordinate_scale must be finite and positive")
    if not coordinate_unit or coordinate_unit.strip() != coordinate_unit:
        raise SummaryError("coordinate_unit must be a non-empty trimmed string")
    resolved = path.resolve(strict=True)
    if not resolved.is_file():
        raise SummaryError(f"OPF input is not a regular file: {resolved}")
    try:
        root = ET.parse(resolved).getroot()
    except ET.ParseError as error:
        raise SummaryError(f"invalid OPF XML: {resolved}") from error
    if local_name(root.tag) != "opf" or root.attrib.get("version") != "2.0":
        raise SummaryError("input must be an OPF version-2.0 document")

    meshes = parse_meshes(root, coordinate_scale)
    shapes = parse_shapes(root, meshes)
    minima = [math.inf, math.inf, math.inf]
    maxima = [-math.inf, -math.inf, -math.inf]
    geometry_count = 0
    vertex_count = 0
    triangle_count = 0
    for element in root.iter():
        if local_name(element.tag) != "geometry":
            continue
        shape_text = required_child_text(element, "shapeIndex", "geometry")
        try:
            shape_id = int(shape_text)
        except ValueError as error:
            raise SummaryError("geometry shapeIndex must be an integer") from error
        if shape_id not in shapes:
            raise SummaryError(f"geometry references unknown shape {shape_id}")
        matrix = numeric_tokens(
            required_child_text(element, "mat", "geometry"),
            "geometry mat",
        )
        if len(matrix) != 12:
            raise SummaryError("geometry mat must contain exactly 12 finite values")
        d_up_element = child(element, "dUp")
        d_down_element = child(element, "dDwn")
        d_up = finite_number(
            "1" if d_up_element is None else (d_up_element.text or ""),
            "geometry dUp",
        )
        d_down = finite_number(
            "1" if d_down_element is None else (d_down_element.text or ""),
            "geometry dDwn",
        )
        mesh = meshes[shapes[shape_id]]
        for point in mesh["points"]:
            materialized = transformed_point(
                tapered_point(
                    point,
                    mesh["points"],
                    mesh["enable_scale"],
                    d_up,
                    d_down,
                ),
                matrix,
                coordinate_scale,
            )
            for coordinate in range(3):
                minima[coordinate] = min(minima[coordinate], materialized[coordinate])
                maxima[coordinate] = max(maxima[coordinate], materialized[coordinate])
        geometry_count += 1
        vertex_count += len(mesh["points"])
        triangle_count += mesh["triangle_count"]

    bounds = (
        {}
        if geometry_count == 0
        else {
            field: {"minimum": minima[index], "maximum": maxima[index]}
            for index, field in enumerate(COORDINATE_FIELDS)
        }
    )
    summary = {
        "schema_version": 1,
        "coordinate_scale": coordinate_scale,
        "coordinate_unit": coordinate_unit,
        "geometry_count": geometry_count,
        "materialized_vertex_count": vertex_count,
        "materialized_triangle_count": triangle_count,
        "reference_mesh_count": len(meshes),
        "shape_count": len(shapes),
        "material_count": material_count(root),
        "bounds": bounds,
    }
    return {
        "schema_version": SCHEMA_VERSION,
        "source": {
            "filename": resolved.name,
            "size_bytes": resolved.stat().st_size,
            "sha256": sha256_file(resolved),
        },
        "mesh_summary": summary,
        "scope": (
            "Reference meshes are tapered and transformed exactly as OPF geometry "
            "instances before counts and whole-scene bounds are derived. The raw OPF "
            "is not modified. Vertex and triangle totals count materialized instances, "
            "not only meshBDD prototypes."
        ),
    }


def write_summary(summary: dict[str, Any], output: Path, overwrite: bool, source: Path) -> None:
    destination = output.resolve()
    if destination == source.resolve():
        raise SummaryError("summary output must not replace the raw OPF input")
    if destination.exists() and not overwrite:
        raise SummaryError(f"summary output already exists: {destination}")
    destination.parent.mkdir(parents=True, exist_ok=True)
    temporary = destination.with_suffix(destination.suffix + ".tmp")
    temporary.write_text(
        json.dumps(summary, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    temporary.replace(destination)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path, help="OPF 2.0 file to summarize")
    parser.add_argument("output", type=Path, nargs="?", help="optional JSON output path")
    parser.add_argument(
        "--coordinate-scale",
        type=float,
        default=1.0,
        help="OPF coordinate units per reported coordinate unit (default: 1.0)",
    )
    parser.add_argument(
        "--coordinate-unit",
        default="cm",
        help="unit after applying coordinate-scale (default: cm)",
    )
    parser.add_argument("--overwrite", action="store_true")
    args = parser.parse_args()
    try:
        summary = summarize_opf(
            args.input,
            args.coordinate_scale,
            args.coordinate_unit,
        )
        if args.output is None:
            print(json.dumps(summary, ensure_ascii=False, indent=2, sort_keys=True))
        else:
            write_summary(summary, args.output, args.overwrite, args.input)
    except (OSError, SummaryError) as error:
        parser.error(str(error))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
