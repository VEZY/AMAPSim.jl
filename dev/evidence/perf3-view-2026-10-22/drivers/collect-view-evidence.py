"""Collect the bounded PERF-3 view lot after all children and audits finish.

This script never launches Julia or RPC calls, stages Git files, or publishes.
Run only after the parent agent authorizes collection:
    python3 collect-view-evidence.py --collect
The retained copy also accepts --archive/--repo/--destination explicitly.
"""
from pathlib import Path
import argparse
import hashlib
import json
import re
import shutil
import subprocess
import tomllib


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--collect", action="store_true", required=True)
    parser.add_argument("--archive", type=Path, default=Path(__file__).resolve().parent)
    parser.add_argument("--repo", type=Path)
    parser.add_argument("--destination", type=Path)
    args = parser.parse_args()
    arc = args.archive.resolve()
    repo = (args.repo or arc.parents[2] / "AMAPSim.jl").resolve()
    dest = (args.destination or repo / "dev/evidence/perf3-view-2026-10-22").resolve()
    if not (repo / "src/AMAPSim.jl").is_file():
        raise ValueError("AMAPSim checkout not found; provide --repo")

    sha = lambda p: hashlib.sha256(Path(p).read_bytes()).hexdigest()
    required_runs = ("profile", "attribute-probe", "attribute-probe-final",
        "construction-probe", "baseline-tests", "focused", "controller", "comparison")
    guards = {}
    projects = {}
    run_summary = {}
    # Validate required artifacts before creating any destination files.
    for name in required_runs:
        folder = arc / name
        guard = json.loads((folder / "source-before.json").read_text())
        close = json.loads((folder / "close-result.json").read_text())
        text = "\n".join(block.get("text", "")
            for block in close["result"]["content"])
        expected_code = 1 if name == "attribute-probe" else 0
        if not all(value in text for value in ("running = false",
                f"exitcode = {expected_code}", "termsignal = 0", "timed_out = false")):
            raise ValueError(f"unclosed or unexpected result for {name}: {text}")
        flags = guard["flags"]
        project_paths = [Path(flag.removeprefix("--project=")).resolve()
            for flag in flags if flag.startswith("--project=")]
        if len(project_paths) != 1:
            raise ValueError(f"ambiguous project in {name}")
        projects.setdefault(project_paths[0], []).append(name)
        guards[name] = guard
        run_summary[name] = {"close_receipt": text,
            "metric_status": "setup_failure_excluded_from_metrics"
                if name == "attribute-probe" else "completed",
            "source_guard_count": len(guard["guard_sha256"]),
            "driver_sha256_at_launch": guard["driver_sha256"]}

    failure_log = (arc / "attribute-probe/process.log").read_text()
    if "cannot document the following expression" not in failure_log:
        raise ValueError("initial failed run no longer matches the documented header error")
    if list((arc / "attribute-probe").glob("*.toml")):
        raise ValueError("initial setup failure unexpectedly has measurement output")
    old_driver = arc / "attribute-copy-probe-before-header-fix.jl"
    if sha(old_driver) != guards["attribute-probe"]["driver_sha256"]:
        raise ValueError("initial failed driver snapshot differs from launch hash")

    comparison = tomllib.loads((arc / "comparison/comparison.toml").read_text())
    if comparison["status"] != "passed_exact_comparison":
        raise ValueError("full exact comparison has not completed successfully")
    if not comparison["source_files_unchanged"]:
        raise ValueError("measured comparison sources changed")
    before = comparison["source_sha256_before"]
    after = comparison["source_sha256_after"]
    if before != after:
        raise ValueError("comparison before/after source inventories differ")
    for source, expected in after.items():
        if sha(source) != expected:
            raise ValueError(f"measured source changed before evidence collection: {source}")
    measured_project = Path(comparison["active_project"]).parent.resolve()
    if measured_project not in projects:
        raise ValueError("comparison project does not match launch inventory")

    frozen = Path(comparison["prepared_inputs"])
    if sha(frozen) != comparison["prepared_inputs_sha256"]:
        raise ValueError("frozen input binary hash changed")
    frozen_receipt = Path(str(frozen) + ".toml")
    if sha(frozen_receipt) != comparison["prepared_inputs_metadata_sha256"]:
        raise ValueError("frozen input receipt hash changed")

    plan = []
    def select(source, relative):
        source = Path(source).resolve()
        if not source.is_file():
            raise FileNotFoundError(source)
        if source.stat().st_size > 8 * 1024 * 1024:
            raise ValueError(f"unexpected large evidence file: {source}")
        plan.append((source, Path(relative)))

    run_names = set(required_runs)
    # Preserve later bounded retries too, without absorbing unrelated folders.
    for folder in arc.iterdir():
        if folder.is_dir() and re.fullmatch(r"(?:comparison|focused|controller)-[a-z0-9-]+", folder.name):
            if not (folder / "close-result.json").is_file():
                raise ValueError(f"retry still lacks close receipt: {folder.name}")
            run_names.add(folder.name)
    safe_run_files = {"source-before.json", "launch-args.json", "launch-result.json",
        "status-args.json", "status-result.json", "close-args.json", "close-result.json",
        "process.log"}
    for name in sorted(run_names):
        for source in sorted((arc / name).iterdir()):
            if source.is_file() and (source.name in safe_run_files or
                    source.suffix in (".toml", ".txt")):
                select(source, Path("runs") / name / source.name)

    for source in sorted(arc.iterdir()):
        if not source.is_file():
            continue
        # Explicit suffix/name boundaries omit transport helpers, tool/schema
        # inventories, credentials, environment files, binaries and config.
        if source.suffix == ".jl":
            select(source, Path("sources" if source.name == "baseline-reconstruction.jl"
                else "drivers") / source.name)
        elif source.suffix == ".py" and (source.name in
                ("manage-run.py", "collect-view-evidence.py") or
                source.name.startswith(("audit-", "audit_", "summarize-", "summarize_"))):
            select(source, Path("drivers") / source.name)
        elif source.suffix == ".json" and ("audit" in source.name or
                "independent" in source.name or source.name == "validation-receipt.json"):
            select(source, Path("audits") / source.name)
        elif source.suffix == ".md" and source.name in ("view-construction-review.md",):
            select(source, Path("experiments") / source.name)
    for name in ("provenance-result.json", "investigate-result.json"):
        if (arc / name).is_file():
            select(arc / name, Path("context") / name)

    environment_inventory = []
    for ordinal, (project, used_by) in enumerate(sorted(projects.items(), key=lambda item: str(item[0])), 1):
        label = ("measured" if project == measured_project else
            "test-project" if project == repo / "test" else f"project-{ordinal}")
        files = [path for path in sorted(project.iterdir()) if path.is_file()
            and (path.name in ("Project.toml", "Manifest.toml") or
                re.fullmatch(r"Manifest-v[^/]+\.toml", path.name))]
        if not any(path.name == "Project.toml" for path in files):
            raise ValueError(f"missing environment Project: {project}")
        if project == measured_project and not any(path.name.startswith("Manifest") and
                path.stat().st_size > 0 for path in files):
            raise ValueError("measured environment lacks a nonempty Manifest")
        for source in files:
            select(source, Path("environments") / label / source.name)
        environment_inventory.append({"original_project_directory": str(project),
            "label": label, "used_by_runs": used_by,
            "files": [{"name": path.name, "bytes": path.stat().st_size,
                "sha256": sha(path)} for path in files]})
    for name in ("Project.toml", "Manifest.toml"):
        select(repo / name, Path("environments/package-workspace") / name)
    select(frozen_receipt, Path("audits/frozen-inputs.bin.toml"))
    source_snapshots = {
        "src/geometry/reconstruction.jl": "sources/candidate-reconstruction.jl",
        "benchmark/perf3_geometry.jl": "sources/candidate-perf3_geometry.jl",
        "test/test-geometry-view-attributes.jl": "sources/test-geometry-view-attributes.jl",
        "test/test-benchmark-harness.jl": "sources/test-benchmark-harness.jl",
    }
    for source, relative in source_snapshots.items():
        select(repo / source, relative)

    # Snapshot an inventory of relevant Julia source, independently of the
    # per-run guards. Do not duplicate old evidence trees or generated outputs.
    inventory_sources = set()
    for subdir in ("src", "ext", "benchmark", "examples/interactive_growth"):
        inventory_sources.update((repo / subdir).rglob("*.jl"))
    inventory_sources.update(repo.glob("test/test-*.jl"))
    inventory = [{"path": str(path.relative_to(repo)), "bytes": path.stat().st_size,
        "sha256": sha(path)} for path in sorted(inventory_sources) if path.is_file()]
    head = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True).strip()
    manifest_targets = []
    selected = []
    for source, relative in plan:
        target = dest / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        if target.exists():
            if target.read_bytes() != source.read_bytes():
                raise ValueError(f"existing artifact differs; refusing overwrite: {target}")
        else:
            shutil.copy2(source, target)
        selected.append({"source_path": str(source), "path": str(relative),
            "bytes": target.stat().st_size, "sha256": sha(target)})
        if target.name.startswith("Manifest"):
            manifest_targets.append(str(target.relative_to(repo)))

    generated = {
        "source-inventory.json": {"schema_version": 1,
            "head_at_collection": head, "files": inventory,
            "note": "Candidate may be uncommitted; file hashes, not HEAD alone, identify measured code."},
        "environment-inventory.json": {"schema_version": 1,
            "projects": environment_inventory,
            "manifests_require_explicit_force_stage": manifest_targets,
            "note": "A zero-byte versioned test Manifest is retained as observed; the isolated measured environment is labeled measured."},
        "collection-receipt.json": {"schema_version": 1, "runs": run_summary,
            "comparison_status": comparison["status"],
            "setup_failure": "Initial attribute probe failed at its header before measurements; preserved separately and excluded from metrics.",
            "omitted": "Frozen 3.7 MiB binary, RPC transport, secrets/config, tool/schema inventories, unrelated historical outputs and generated artifacts."},
    }
    for name, payload in generated.items():
        target = dest / "audits" / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n")
        selected.append({"source_path": "generated by collect-view-evidence.py",
            "path": str(target.relative_to(dest)), "bytes": target.stat().st_size,
            "sha256": sha(target)})
    (dest / "selected-artifacts.json").write_text(json.dumps({
        "schema_version": 1, "artifacts": selected,
        "total_artifact_bytes": sum(row["bytes"] for row in selected),
        "manifests_require_explicit_force_stage": manifest_targets,
    }, indent=2, sort_keys=True) + "\n")
    print(json.dumps({"destination": str(dest), "artifacts": len(selected),
        "bytes": sum(row["bytes"] for row in selected),
        "manifests_require_explicit_force_stage": manifest_targets}, indent=2))


if __name__ == "__main__":
    main()
