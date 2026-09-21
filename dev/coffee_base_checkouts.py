"""Fetch only the exact revisions declared by the immutable base snapshot."""
import pathlib
import subprocess
import sys
import tomllib

root = pathlib.Path(sys.argv[1])
base = root / "AMAPSim" / "AMAPSim.jl"
snapshot = tomllib.loads((base / "dev/dependencies.toml").read_text())
for name, metadata in sorted(snapshot["packages"].items()):
    destination = root / metadata["relative_path"]
    subprocess.run(["git", "init", str(destination)], check=True)
    subprocess.run(["git", "-C", str(destination), "remote", "add", "origin", metadata["url"]], check=True)
    subprocess.run(["git", "-C", str(destination), "fetch", "--depth=1", "origin", metadata["commit"]], check=True)
    subprocess.run(["git", "-C", str(destination), "checkout", "--detach", "FETCH_HEAD"], check=True)
    revision = subprocess.check_output(["git", "-C", str(destination), "rev-parse", "HEAD"], text=True).strip()
    assert revision == metadata["commit"], (name, revision)
    project = tomllib.loads((destination / "Project.toml").read_text())
    assert project["uuid"] == metadata["uuid"], name
