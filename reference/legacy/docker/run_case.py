#!/usr/bin/env python3
"""Run one staged AMAPSim legacy reference case and write its manifest."""

from __future__ import annotations

import hashlib
import json
import os
import platform
import re
import shlex
import shutil
import stat
import subprocess
import sys
import time
import tomllib
from datetime import datetime, timezone
from pathlib import Path, PurePosixPath
from typing import Any


SCHEMA_VERSION = 1
SOURCE_ROOT = Path("/amapstudio-source")
RUNTIME_ROOT = Path("/amapstudio/ext/linux64")
WORK_ROOT = Path("/work/case")
REQUIRED_PLUGINS = {
    "linetree": "libOutputLineTreeAmapsim.so",
    "opf": "libOutputOpf.so",
    "mtg": "libOutputMtgAmapsim.so",
}
MODE_FLAGS = {"linetree": "-g", "opf": "-gl", "mtg": "-a"}
SIMPLIFICATION_FLAGS = {
    "topology_simplification": "-S",
    "geometry_simplification": "-s",
}
FATAL_LOG_PATTERNS = (
    "segmentation fault",
    "undefined symbol",
    "error while loading shared libraries",
    "cannot open shared object file",
    "core dumped",
    "terminate called after throwing",
)


class HarnessError(RuntimeError):
    pass


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def file_record(path: Path, relative_to: Path | None = None) -> dict[str, Any]:
    info = path.stat()
    name = path.relative_to(relative_to).as_posix() if relative_to else str(path)
    return {
        "path": name,
        "size_bytes": info.st_size,
        "sha256": sha256_file(path),
        "mode": stat.filemode(info.st_mode),
    }


def harness_record() -> dict[str, str]:
    producer = Path(__file__).resolve(strict=True)
    return {"producer_filename": producer.name, "producer_sha256": sha256_file(producer)}


def simplification_flags(case: dict[str, Any]) -> list[str]:
    flags = []
    for key, flag in SIMPLIFICATION_FLAGS.items():
        if key not in case:
            continue
        value = case[key]
        if type(value) is not int or not 0 <= value <= 3:
            raise HarnessError(f"case field {key!r} must be an integer from 0 to 3")
        flags.append(f"{flag}{value}")
    return flags


def build_command(case: dict[str, Any], fpa_path: Path, output_prefix: Path) -> list[str]:
    command = [str(RUNTIME_ROOT / "gaspp"), str(fpa_path), str(case["age"]), str(case["seed"])]
    command.extend(MODE_FLAGS[mode] for mode in case["output_modes"])
    command.extend(simplification_flags(case))
    command.append(f"-o{output_prefix}")
    return command


def run_text(command: list[str], env: dict[str, str] | None = None) -> dict[str, Any]:
    result = subprocess.run(command, text=True, capture_output=True, env=env, check=False)
    return {
        "argv": command,
        "exit_status": result.returncode,
        "stdout": result.stdout,
        "stderr": result.stderr,
    }


def safe_relative(value: str, field: str) -> PurePosixPath:
    candidate = PurePosixPath(value)
    if candidate.is_absolute() or not candidate.parts or any(part in ("", ".", "..") for part in candidate.parts):
        raise HarnessError(f"{field} must be a normalized relative path: {value!r}")
    return candidate


def load_case(path: Path) -> dict[str, Any]:
    with path.open("rb") as stream:
        case = tomllib.load(stream)

    required = {
        "case_name": str,
        "source_bundle": str,
        "fpa": str,
        "age": int,
        "seed": int,
        "output_modes": list,
        "output_prefix": str,
    }
    unknown_fields = sorted(set(case) - (set(required) | {"bundle_files"} | set(SIMPLIFICATION_FLAGS)))
    if unknown_fields:
        raise HarnessError(f"unknown case fields: {', '.join(unknown_fields)}")
    for key, expected_type in required.items():
        if key not in case or not isinstance(case[key], expected_type):
            raise HarnessError(f"case field {key!r} must be {expected_type.__name__}")

    if not re.fullmatch(r"[a-z0-9][a-z0-9_-]*", case["case_name"]):
        raise HarnessError("case_name must use lowercase letters, digits, underscores, or hyphens")
    if case["age"] <= 0:
        raise HarnessError("age must be positive")
    if case["seed"] < 0:
        raise HarnessError("seed must be non-negative")
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*", case["output_prefix"]):
        raise HarnessError("output_prefix must be a filename prefix without directories")

    safe_relative(case["source_bundle"], "source_bundle")
    safe_relative(case["fpa"], "fpa")

    modes = case["output_modes"]
    if not modes or any(not isinstance(mode, str) for mode in modes):
        raise HarnessError("output_modes must be a non-empty string array")
    if len(set(modes)) != len(modes):
        raise HarnessError("output_modes must not contain duplicates")
    unknown = sorted(set(modes) - set(MODE_FLAGS))
    if unknown:
        raise HarnessError(f"unknown output modes: {', '.join(unknown)}")

    if "bundle_files" in case:
        files = case["bundle_files"]
        if not isinstance(files, list) or not files or any(not isinstance(item, str) for item in files):
            raise HarnessError("bundle_files must be a non-empty string array when provided")
        for item in files:
            safe_relative(item, "bundle_files entry")

    simplification_flags(case)

    return case


def ensure_within(path: Path, root: Path) -> Path:
    resolved = path.resolve(strict=True)
    root_resolved = root.resolve(strict=True)
    if resolved != root_resolved and root_resolved not in resolved.parents:
        raise HarnessError(f"path escapes mounted source root: {path}")
    return resolved


def stage_case(case: dict[str, Any]) -> list[dict[str, Any]]:
    if WORK_ROOT.exists():
        raise HarnessError(f"ephemeral work directory unexpectedly exists: {WORK_ROOT}")
    WORK_ROOT.mkdir(parents=True, mode=0o700)

    bundle_relative = safe_relative(case["source_bundle"], "source_bundle")
    bundle_root = ensure_within(SOURCE_ROOT.joinpath(*bundle_relative.parts), SOURCE_ROOT)
    if not bundle_root.is_dir():
        raise HarnessError(f"source_bundle is not a directory: {bundle_relative}")

    if "bundle_files" in case:
        relative_files = [safe_relative(item, "bundle_files entry") for item in case["bundle_files"]]
    else:
        relative_files = []
        for source in sorted(bundle_root.rglob("*")):
            if source.is_symlink():
                raise HarnessError(f"symlinked bundle resource is not accepted: {source}")
            if source.is_file():
                relative_files.append(PurePosixPath(source.relative_to(bundle_root).as_posix()))

    staged: list[dict[str, Any]] = []
    for relative in relative_files:
        source_candidate = bundle_root.joinpath(*relative.parts)
        if source_candidate.is_symlink():
            raise HarnessError(f"symlinked bundle resource is not accepted: {relative}")
        source = ensure_within(source_candidate, bundle_root)
        if not source.is_file():
            raise HarnessError(f"bundle resource is not a regular file: {relative}")
        destination = WORK_ROOT.joinpath(*relative.parts)
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, destination, follow_symlinks=False)
        staged.append(file_record(destination, WORK_ROOT))

    staged.sort(key=lambda item: item["path"])
    fpa_path = WORK_ROOT.joinpath(*safe_relative(case["fpa"], "fpa").parts)
    if not fpa_path.is_file():
        raise HarnessError(f"staged fpa does not exist: {case['fpa']}")
    return staged


def parse_ldd_paths(output: str) -> tuple[list[str], list[str]]:
    resolved: list[str] = []
    missing: list[str] = []
    for raw_line in output.splitlines():
        line = raw_line.strip()
        if not line or line.startswith("linux-vdso"):
            continue
        if "=> not found" in line:
            missing.append(line.split("=>", 1)[0].strip())
            continue
        match = re.search(r"=>\s+(/\S+)", line)
        if not match:
            match = re.match(r"(/\S+)\s+\(", line)
        if match:
            resolved.append(match.group(1))
    return sorted(set(resolved)), sorted(set(missing))


def inspect_binaries(modes: list[str], env: dict[str, str]) -> dict[str, Any]:
    target_names = ["gaspp", "libVitisCore.so.0", "libAmapSimMod.so.0", "libMIRScript.so.0"]
    target_names.extend(REQUIRED_PLUGINS[mode] for mode in modes)
    target_names = list(dict.fromkeys(target_names))

    targets: list[dict[str, Any]] = []
    resolved_records: dict[str, dict[str, Any]] = {}
    all_missing: set[str] = set()

    for name in target_names:
        path = RUNTIME_ROOT / name
        if not path.is_file():
            raise HarnessError(f"required runtime target is missing: {path}")
        file_result = run_text(["file", str(path)], env)
        header_result = run_text(["readelf", "-h", str(path)], env)
        dynamic_result = run_text(["readelf", "-d", str(path)], env)
        ldd_result = run_text(["ldd", str(path)], env)
        resolved, missing = parse_ldd_paths(ldd_result["stdout"] + "\n" + ldd_result["stderr"])
        all_missing.update(missing)
        for library_name in resolved:
            library_path = Path(library_name)
            if library_path.is_file():
                canonical = library_path.resolve()
                resolved_records[str(canonical)] = file_record(canonical)
        targets.append(
            {
                "name": name,
                "artifact": file_record(path),
                "file": file_result,
                "readelf_header": header_result,
                "readelf_dynamic": dynamic_result,
                "ldd": ldd_result,
                "resolved_paths": resolved,
                "missing": missing,
            }
        )

    return {
        "targets": targets,
        "resolved_libraries": [resolved_records[key] for key in sorted(resolved_records)],
        "missing_libraries": sorted(all_missing),
    }


def package_inventory() -> list[dict[str, str]]:
    result = subprocess.run(
        ["dpkg-query", "-W", "-f=${Package}\t${Version}\t${Architecture}\n"],
        text=True,
        capture_output=True,
        check=False,
    )
    packages: list[dict[str, str]] = []
    for line in result.stdout.splitlines():
        parts = line.split("\t")
        if len(parts) == 3:
            packages.append({"name": parts[0], "version": parts[1], "architecture": parts[2]})
    return packages


def read_os_release() -> dict[str, str]:
    values: dict[str, str] = {}
    for line in Path("/etc/os-release").read_text(encoding="utf-8").splitlines():
        if "=" in line:
            key, value = line.split("=", 1)
            values[key] = value.strip('"')
    return values


def selected_mounts() -> list[dict[str, Any]]:
    selected = {
        "/", "/amapstudio", "/amapstudio-source", "/outputs", "/tmp", "/work",
        "/opt/amapsim-reference/run_case.py",
    }
    records: list[dict[str, Any]] = []
    for line in Path("/proc/self/mountinfo").read_text(encoding="utf-8").splitlines():
        left, separator, right = line.partition(" - ")
        if not separator:
            continue
        left_fields = left.split()
        right_fields = right.split()
        if len(left_fields) < 6 or len(right_fields) < 3:
            continue
        mount_point = left_fields[4].replace("\\040", " ")
        if mount_point in selected:
            records.append(
                {
                    "mount_point": mount_point,
                    "mount_options": left_fields[5].split(","),
                    "filesystem": right_fields[0],
                    "source": right_fields[1],
                    "super_options": right_fields[2].split(","),
                }
            )
    return sorted(records, key=lambda item: item["mount_point"])


def security_runtime() -> dict[str, Any]:
    status_values: dict[str, str] = {}
    wanted = {"CapEff", "NoNewPrivs", "Seccomp", "Seccomp_filters"}
    for line in Path("/proc/self/status").read_text(encoding="utf-8").splitlines():
        key, separator, value = line.partition(":")
        if separator and key in wanted:
            status_values[key] = value.strip()
    pids_max_path = Path("/sys/fs/cgroup/pids.max")
    return {
        "effective_uid": os.geteuid(),
        "effective_gid": os.getegid(),
        "process_status": status_values,
        "network_interfaces": sorted(path.name for path in Path("/sys/class/net").iterdir()),
        "pids_max": pids_max_path.read_text(encoding="utf-8").strip() if pids_max_path.is_file() else None,
        "selected_mounts": selected_mounts(),
    }


def stream_record(path: Path, output_root: Path) -> dict[str, Any]:
    record = file_record(path, output_root)
    record.pop("mode", None)
    return record


def output_candidates(raw_root: Path, suffix: str) -> list[Path]:
    return sorted(path for path in raw_root.rglob(f"*{suffix}") if path.is_file())


def validate_outputs(raw_root: Path, modes: list[str]) -> dict[str, Any]:
    checks: dict[str, Any] = {}

    if "linetree" in modes:
        lig = output_candidates(raw_root, ".lig")
        brc = output_candidates(raw_root, ".brc")
        inf = output_candidates(raw_root, ".inf")
        header_ok = False
        if inf:
            header = inf[0].read_bytes()[:4096].decode("latin-1", errors="replace")
            header_ok = "File :" in header and "Age :" in header and "Random_seed" in header
        checks["linetree"] = {
            "passed": bool(lig and brc and inf and all(path.stat().st_size > 0 for path in lig + brc + inf) and header_ok),
            "files": [path.relative_to(raw_root).as_posix() for path in lig + brc + inf],
            "validation": "non-empty .lig/.brc/.inf companions and plausible .inf metadata header",
            "header_ok": header_ok,
        }

    if "opf" in modes:
        files = output_candidates(raw_root, ".opf")
        header_ok = False
        if files and files[0].stat().st_size > 0:
            header = files[0].read_bytes()[:4096].decode("utf-8", errors="replace")
            header_ok = header.lstrip().startswith("<?xml") and "<opf" in header
        checks["opf"] = {
            "passed": bool(files and all(path.stat().st_size > 0 for path in files) and header_ok),
            "files": [path.relative_to(raw_root).as_posix() for path in files],
            "validation": "non-empty .opf with XML declaration and <opf element",
            "header_ok": header_ok,
        }

    if "mtg" in modes:
        files = output_candidates(raw_root, ".mtg")
        header_ok = False
        if files and files[0].stat().st_size > 0:
            header = files[0].read_bytes()[:16384].decode("latin-1", errors="replace")
            header_ok = "CODE:" in header and "FORM-A" in header and "CLASSES:" in header
        checks["mtg"] = {
            "passed": bool(files and all(path.stat().st_size > 0 for path in files) and header_ok),
            "files": [path.relative_to(raw_root).as_posix() for path in files],
            "validation": "non-empty .mtg with FORM-A CODE and CLASSES headers",
            "header_ok": header_ok,
        }

    return {"all_passed": bool(checks) and all(item["passed"] for item in checks.values()), "modes": checks}


def write_json(path: Path, value: dict[str, Any]) -> None:
    temporary = path.with_suffix(path.suffix + ".tmp")
    temporary.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    temporary.replace(path)


def main() -> int:
    if len(sys.argv) != 3:
        print(f"usage: {sys.argv[0]} CASE.toml OUTPUT_DIR", file=sys.stderr)
        return 64

    producer = harness_record()

    case_path = Path(sys.argv[1]).resolve(strict=True)
    output_root = Path(sys.argv[2]).resolve(strict=True)
    if any(output_root.iterdir()):
        raise HarnessError(f"output directory must be empty: {output_root}")

    case = load_case(case_path)
    staged_inputs = stage_case(case)
    raw_root = output_root / "raw"
    raw_root.mkdir(mode=0o700)

    runtime_env = os.environ.copy()
    runtime_env["LD_LIBRARY_PATH"] = str(RUNTIME_ROOT)
    runtime_env["LC_ALL"] = "C.UTF-8"
    runtime_env["LANG"] = "C.UTF-8"
    runtime_env["TZ"] = "UTC"
    runtime_env["HOME"] = "/work/home"
    Path(runtime_env["HOME"]).mkdir(mode=0o700)

    inspection = inspect_binaries(case["output_modes"], runtime_env)
    fpa_path = WORK_ROOT.joinpath(*safe_relative(case["fpa"], "fpa").parts)
    output_prefix = raw_root / case["output_prefix"]
    command = build_command(case, fpa_path, output_prefix)

    stdout_path = output_root / "stdout.log"
    stderr_path = output_root / "stderr.log"
    start_ns = time.monotonic_ns()
    with stdout_path.open("wb") as stdout_stream, stderr_path.open("wb") as stderr_stream:
        process = subprocess.run(
            command,
            cwd=WORK_ROOT,
            env=runtime_env,
            stdout=stdout_stream,
            stderr=stderr_stream,
            check=False,
        )
    elapsed_ns = time.monotonic_ns() - start_ns

    output_records = [
        file_record(path, output_root)
        for path in sorted(raw_root.rglob("*"))
        if path.is_file()
    ]
    validation = validate_outputs(raw_root, case["output_modes"])

    combined_logs = (stdout_path.read_bytes() + b"\n" + stderr_path.read_bytes()).decode("latin-1", errors="replace").lower()
    fatal_markers = [marker for marker in FATAL_LOG_PATTERNS if marker in combined_logs]
    logs_acceptable = not fatal_markers
    libraries_acceptable = not inspection["missing_libraries"]

    if process.returncode == 0 and validation["all_passed"] and logs_acceptable and libraries_acceptable:
        classification = "success"
        harness_status = 0
    elif process.returncode == 1 and validation["all_passed"] and logs_acceptable and libraries_acceptable:
        classification = "success_with_validated_status_1"
        harness_status = 0
    else:
        classification = "failure"
        harness_status = 1

    docker_version_raw = os.environ.get("AMAPSIM_DOCKER_VERSION_JSON", "")
    try:
        docker_version: Any = json.loads(docker_version_raw) if docker_version_raw else None
    except json.JSONDecodeError:
        docker_version = docker_version_raw
    repo_digests_raw = os.environ.get("AMAPSIM_IMAGE_REPO_DIGESTS", "[]")
    try:
        repo_digests: Any = json.loads(repo_digests_raw)
    except json.JSONDecodeError:
        repo_digests = repo_digests_raw

    ldd_version = run_text(["ldd", "--version"])
    uname = run_text(["uname", "-a"])
    libc_name, libc_version = platform.libc_ver()
    image_id = os.environ.get("AMAPSIM_IMAGE_ID", "unknown")
    if harness_record() != producer:
        raise HarnessError("reference producer changed during capture")
    manifest = {
        "schema_version": SCHEMA_VERSION,
        "harness": producer,
        "generated_at_utc": datetime.now(timezone.utc).isoformat(),
        "classification": classification,
        "case": {
            **case,
            "definition_sha256": sha256_file(case_path),
            "definition_container_path": str(case_path),
        },
        "execution": {
            "command_argv": command,
            "command_shell": shlex.join(command),
            "working_directory": str(WORK_ROOT),
            "environment": {
                "LD_LIBRARY_PATH": runtime_env["LD_LIBRARY_PATH"],
                "LC_ALL": runtime_env["LC_ALL"],
                "LANG": runtime_env["LANG"],
                "TZ": runtime_env["TZ"],
            },
            "raw_exit_status": process.returncode,
            "elapsed_nanoseconds": elapsed_ns,
            "elapsed_seconds": elapsed_ns / 1_000_000_000,
            "stdout": stream_record(stdout_path, output_root),
            "stderr": stream_record(stderr_path, output_root),
            "log_validation": {
                "acceptable": logs_acceptable,
                "fatal_markers_found": fatal_markers,
                "rule": "no known loader, crash, or uncaught-exception marker",
            },
        },
        "container": {
            "requested_platform": os.environ.get("AMAPSIM_REQUESTED_PLATFORM", "linux/amd64"),
            "machine": platform.machine(),
            "kernel": platform.release(),
            "uname": uname,
            "libc": {
                "platform_name": libc_name,
                "platform_version": libc_version,
                "ldd_version": ldd_version,
            },
            "os_release": read_os_release(),
            "packages": package_inventory(),
            "security_runtime": security_runtime(),
            "host_platform": os.environ.get("AMAPSIM_HOST_PLATFORM", "unknown"),
            "docker": {
                "version": docker_version,
                "image_name": os.environ.get("AMAPSIM_IMAGE_NAME", "unknown"),
                "image_id": image_id,
                "image_digest": image_id,
                "image_repo_digests": repo_digests,
            },
        },
        "binary": {
            "gaspp": file_record(RUNTIME_ROOT / "gaspp"),
            "source_revision": "unknown",
            "inspection": inspection,
        },
        "staged_inputs": staged_inputs,
        "raw_outputs": output_records,
        "validation": {
            **validation,
            "logs_acceptable": logs_acceptable,
            "libraries_acceptable": libraries_acceptable,
            "raw_status_rule": "0 is accepted only with complete validation; 1 is accepted only with complete output, log, and library validation; all other statuses fail",
        },
        "provenance_limits": {
            "binary_revision": "The bundled executable has not been tied to a specific legacy source revision.",
            "archived_outputs": "This newly generated case is not claimed to reproduce any shipped AMAPStudio output.",
            "redistribution": "AMAPStudio inputs, binaries, libraries, symbols, and generated outputs remain external and are not redistribution-cleared.",
        },
    }
    write_json(output_root / "manifest.json", manifest)
    print(
        f"case={case['case_name']} classification={classification} "
        f"raw_exit_status={process.returncode} outputs={len(output_records)} manifest={output_root / 'manifest.json'}"
    )
    return harness_status


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except HarnessError as error:
        print(f"reference harness error: {error}", file=sys.stderr)
        raise SystemExit(2)
