"""Compare all original PlantGeom surfaces against the independent C++ SMB reader."""
import argparse
import json
from pathlib import Path
import struct
import subprocess


def single(x):
    return struct.unpack("f", struct.pack("f", x))[0]


def triangles(vertices, polygons):
    """Match the OPF fan convention and omit zero-area triangles in Float32."""
    for polygon in polygons:
        for i in range(2, len(polygon)):
            a, b, c = polygon[0] - 1, polygon[i-1] - 1, polygon[i] - 1
            u = [single(x-y) for x, y in zip(vertices[b], vertices[a])]
            v = [single(x-y) for x, y in zip(vertices[c], vertices[a])]
            if any(single(u[j]*v[(j+1) % 3]) != single(v[j]*u[(j+1) % 3]) for j in range(3)):
                yield from (a, b, c)


def surfaces(path):
    with path.open(encoding="utf-8") as stream:
        for line in stream:
            name, vertices, indices = line.rstrip("\n").split("\t")
            yield name, [single(float(x)) for x in vertices.split(",")], [int(i) for i in indices.split(",")]


def compare(observer, symbols, export):
    names = set()
    points = faces = 0
    for name, coordinates, faces_exported in surfaces(export):
        source = (symbols / (name + ".smb")).resolve()
        if source.parent != symbols.resolve() or name in names:
            raise ValueError(f"Unexpected drawing name {name!r}")
        names.add(name)
        raw = subprocess.check_output(
            [str(observer.resolve()), str(source), name, "1", "1", "1",
             "0", "0", "1", "1", "0", "0", "0", "1", "0", "0", "0", "0"],
            timeout=10, text=True,
        )
        # Decode only the two fields under test. Some unused source normals
        # are nonfinite and the C++ printf output for those is not JSON.
        def field(key):
            return json.JSONDecoder().raw_decode(raw.split(f'"{key}":', 1)[1])[0]

        vertices = field("reference_vertices")
        indices = list(triangles(vertices, field("native_polygons")))
        if [a for p in vertices for a in p] != coordinates:
            raise ValueError(f"Reference vertices differ for {name}")
        if indices != faces_exported:
            raise ValueError(f"Polygon triangulation differs for {name}")
        points += len(vertices)
        faces += len(indices) // 3
    if len(names) != 1024:
        raise ValueError(f"Expected 1024 historical drawings, found {len(names)}")
    print(f"{len(names)} drawings, {points} vertices, {faces} triangles")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("observer", type=Path)
    parser.add_argument("symbols", type=Path)
    parser.add_argument("export", type=Path, help="TSV file from MeshLibrary.write_surfaces")
    args = parser.parse_args()
    compare(args.observer, args.symbols, args.export)
