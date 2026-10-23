#!/usr/bin/env python3
"""Authenticate compact native symbol captures without cyclic artifact hashes."""
from __future__ import annotations
import argparse
import json
from pathlib import Path
import capture_geometry_profiles as profiles
from extract_mechanisms import toml_bytes

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
TOOLS = ["capture_symbol_meshes.py", "publish_symbol_meshes.py",
    "symbol_inventory_observer.cpp", "smb_symbol_observer.cpp",
    "capture_geometry_profiles.py", "capture_mechanisms.py", "extract_mechanisms.py",
    "geometry_profiles_observer.cpp", "geometry_profiles_observer.hpp"]

def publish(root):
    import tomllib
    root = Path(root).resolve()
    if root == REPO or REPO in root.parents:
        raise ValueError("Historical SMB assets and generated meshes must remain outside the repository")
    receipt_path = root / "provenance.json"
    receipt = json.loads(receipt_path.read_text())
    if "publisher_sha256" in receipt:
        raise ValueError("fixture has already been authenticated")
    for name, expected in receipt["artifacts"].items():
        if profiles.sha(root / name) != expected:
            raise ValueError("raw native capture artifact differs: " + name)
    for name, expected in receipt["tools"].items():
        if profiles.sha(HERE / name) != expected:
            raise ValueError("capture producer changed: " + name)
    document = tomllib.loads((root / "reference.toml").read_text())
    document["reference_vertex_unit"] = "normalized native symbol coordinate; physical length only after taper/matrix/export"
    tools = [dict(path="reference/legacy/cpp/" + name, sha256=profiles.sha(HERE / name)) for name in TOOLS]
    # The receipt authenticates reference; reference authenticates raw/inventory.
    # A separate index anchors both directions without a reference/receipt cycle.
    document["artifacts"] = [dict(path=name, sha256=profiles.sha(root / name))
        for name in ("native_meshes.jsonl", "inventory.toml")]
    document["tools"] = tools
    document["native_provenance_path"] = "provenance.json"
    (root / "reference.toml").write_bytes(toml_bytes(document))
    receipt["original_capture_artifacts"] = receipt.pop("artifacts")
    receipt["artifacts"] = {name:profiles.sha(root / name)
        for name in ("reference.toml", "inventory.toml", "native_meshes.jsonl")}
    receipt["publisher_sha256"] = profiles.sha(__file__)
    profiles.write_json(receipt_path, receipt)
    index = dict(schema_version=1, kind="original_cpp_symbol_mesh_reference",
        status="independent_native_capture_no_julia_acceptance_implied",
        owner_count=receipt["owner_count"], asset_count=receipt["asset_count"],
        case_count=receipt["case_count"],
        artifacts=[dict(path=name, sha256=profiles.sha(root / name)) for name in
            ("reference.toml", "inventory.toml", "native_meshes.jsonl", "provenance.json")], tools=tools)
    (root / "index.toml").write_bytes(toml_bytes(index))
    print(json.dumps(dict(root=str(root), reference_sha256=profiles.sha(root / "reference.toml"),
        index_sha256=profiles.sha(root / "index.toml"), owner_count=receipt["owner_count"],
        asset_count=receipt["asset_count"], case_count=receipt["case_count"]), sort_keys=True))

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("fixture", type=Path)
    args = parser.parse_args()
    publish(args.fixture.resolve())
