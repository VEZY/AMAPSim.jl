#!/usr/bin/env python3
"""Prepare pinned original/typed sources and an isolated Julia dependency lock."""
import argparse
import json
from pathlib import Path
import subprocess
import sys
import tarfile
import tempfile

AMAP_REVISION = "86a3215e4a8ec24cb568e238007612e43e9600b5"
PSE_REVISION = "ff8b6e5c2d5ad1388f062627aa07a159e48df4c7"
HERE = Path(__file__).resolve().parent


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--amap-root", type=Path, required=True)
    parser.add_argument("--pse-root", type=Path, required=True)
    parser.add_argument("--destination", type=Path, required=True)
    args = parser.parse_args()
    root = args.destination.resolve()
    pse = args.pse_root.resolve()
    head = subprocess.check_output(["git", "-C", str(pse), "rev-parse", "HEAD"], text=True).strip()
    if head != PSE_REVISION:
        parser.error(f"PSE must be checked out at {PSE_REVISION}")
    subprocess.run(["git", "-C", str(pse), "diff", "--exit-code", "HEAD", "--",
                    "src", "Project.toml", "benchmark/juliac_program/app/src/object_program.jl",
                    "benchmark/juliac_program/launcher.sh"], check=True)
    root.mkdir(parents=True)
    original = root / "original"
    typed = root / "typed"
    original.mkdir()
    with tempfile.TemporaryDirectory() as scratch:
        archive = Path(scratch) / "amap.tar"
        subprocess.run(["git", "-C", str(args.amap_root.resolve()), "archive",
                        f"--output={archive}", AMAP_REVISION], check=True)
        with tarfile.open(archive) as stream:
            stream.extractall(original, filter="data")
    subprocess.run([
        sys.executable, str(HERE / "downstream_amapsim_typing.py"),
        "--baseline-root", str(original), "--typed-root", str(typed),
        "--patch", str(root / "downstream_amapsim_adapter_typing.patch"),
        "--manifest", str(root / "downstream_amapsim_typing.json"),
    ], check=True)
    if (root / "downstream_amapsim_adapter_typing.patch").read_bytes() != (
            HERE / "downstream_amapsim_adapter_typing.patch").read_bytes():
        raise ValueError("Regenerated typing patch differs from the qualified patch")
    project = """[deps]
AMAPSim = "976a412c-0a3f-5fcc-b76f-370f5516f661"
PlantSimEngine = "9a576370-710b-4269-adf9-4f603a9c6423"

[sources]
AMAPSim = {path = @AMAP_SOURCE@}
PlantSimEngine = {path = @PSE_SOURCE@}
"""
    lock = (HERE / "Manifest.template.toml").read_text()
    for marker, path in (("@AMAP_SOURCE@", original), ("@PSE_SOURCE@", pse)):
        project = project.replace(marker, json.dumps(str(path), ensure_ascii=False))
        lock = lock.replace(f'"{marker}"', json.dumps(str(path), ensure_ascii=False))
    (root / "Project.toml").write_text(project)
    (root / "Manifest.toml").write_text(lock)
    settings = {
        "PSE_JULIAC_ROOT": str(pse),
        "PSE_AMAPSIM_PATH": str(original),
        "PSE_AMAPSIM_TYPED_PATH": str(typed),
        "PSE_AMAPSIM_PROVENANCE": str(root),
    }
    (root / "settings.json").write_text(json.dumps(settings, indent=2) + "\n")


if __name__ == "__main__":
    main()
