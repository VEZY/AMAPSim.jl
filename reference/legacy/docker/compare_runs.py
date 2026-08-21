#!/usr/bin/env python3
"""Compare raw AMAPSim outputs from two independently staged runs."""

from __future__ import annotations

import hashlib
import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


SCHEMA_VERSION = 1
MTG_TIMESTAMP = re.compile(
    rb"^#[A-Z][a-z]{2} [A-Z][a-z]{2} [ 0-9][0-9] [0-9]{2}:[0-9]{2}:[0-9]{2} [0-9]{4}\r?\n?$"
)


class ComparisonError(RuntimeError):
    pass


def load_manifest(run_dir: Path) -> dict[str, Any]:
    path = run_dir / "manifest.json"
    with path.open("r", encoding="utf-8") as stream:
        manifest = json.load(stream)
    if (
        not isinstance(manifest, dict)
        or manifest.get("schema_version") != SCHEMA_VERSION
    ):
        raise ComparisonError("unsupported capture manifest schema_version")
    return manifest


def first_difference(left: Path, right: Path) -> dict[str, int | None]:
    offset = 0
    line_number = 1
    with left.open("rb") as left_stream, right.open("rb") as right_stream:
        while True:
            left_chunk = left_stream.read(1024 * 1024)
            right_chunk = right_stream.read(1024 * 1024)
            if left_chunk == right_chunk:
                if not left_chunk:
                    return {"byte_offset": None, "line_number": None}
                offset += len(left_chunk)
                line_number += left_chunk.count(b"\n")
                continue
            limit = min(len(left_chunk), len(right_chunk))
            for index in range(limit):
                if left_chunk[index] != right_chunk[index]:
                    return {
                        "byte_offset": offset + index,
                        "line_number": line_number + left_chunk[:index].count(b"\n"),
                    }
            return {
                "byte_offset": offset + limit,
                "line_number": line_number + left_chunk[:limit].count(b"\n"),
            }


def sha256_bytes(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def difference_diagnostic(left: Path, right: Path) -> dict[str, Any]:
    left_bytes = left.read_bytes()
    right_bytes = right.read_bytes()
    left_lines = left_bytes.splitlines(keepends=True)
    right_lines = right_bytes.splitlines(keepends=True)
    shared_count = min(len(left_lines), len(right_lines))
    differing_lines = [index + 1 for index in range(shared_count) if left_lines[index] != right_lines[index]]
    if len(left_lines) != len(right_lines):
        differing_lines.extend(range(shared_count + 1, max(len(left_lines), len(right_lines)) + 1))

    diagnostic: dict[str, Any] = {
        "differing_line_count": len(differing_lines),
        "differing_line_numbers": differing_lines[:100],
        "differing_line_numbers_truncated": len(differing_lines) > 100,
    }
    if (
        left.suffix.lower() == ".mtg"
        and differing_lines == [1]
        and left_lines
        and right_lines
        and MTG_TIMESTAMP.fullmatch(left_lines[0])
        and MTG_TIMESTAMP.fullmatch(right_lines[0])
    ):
        left_remainder = b"".join(left_lines[1:])
        right_remainder = b"".join(right_lines[1:])
        diagnostic["identified_fields"] = [
            {
                "field": "MTG generation timestamp",
                "line_number": 1,
                "run_1": left_lines[0].decode("ascii", errors="replace").rstrip("\r\n"),
                "run_2": right_lines[0].decode("ascii", errors="replace").rstrip("\r\n"),
            }
        ]
        diagnostic["content_after_timestamp"] = {
            "identical": left_remainder == right_remainder,
            "run_1_sha256": sha256_bytes(left_remainder),
            "run_2_sha256": sha256_bytes(right_remainder),
        }
        diagnostic["derived_analysis"] = (
            "The timestamp line was excluded in memory only for this diagnostic; both raw files remain untouched."
        )
    return diagnostic


def output_map(manifest: dict[str, Any]) -> dict[str, dict[str, Any]]:
    return {record["path"]: record for record in manifest.get("raw_outputs", [])}


def main() -> int:
    if len(sys.argv) != 4:
        print(f"usage: {sys.argv[0]} RUN_1 RUN_2 COMPARISON.json", file=sys.stderr)
        return 64

    left_dir = Path(sys.argv[1]).resolve(strict=True)
    right_dir = Path(sys.argv[2]).resolve(strict=True)
    output_path = Path(sys.argv[3])
    left_manifest = load_manifest(left_dir)
    right_manifest = load_manifest(right_dir)
    left_outputs = output_map(left_manifest)
    right_outputs = output_map(right_manifest)

    names = sorted(set(left_outputs) | set(right_outputs))
    file_results: list[dict[str, Any]] = []
    identical = True
    for name in names:
        left = left_outputs.get(name)
        right = right_outputs.get(name)
        if left is None or right is None:
            identical = False
            file_results.append(
                {
                    "path": name,
                    "status": "missing_from_run_1" if left is None else "missing_from_run_2",
                }
            )
            continue

        same = left["sha256"] == right["sha256"] and left["size_bytes"] == right["size_bytes"]
        record: dict[str, Any] = {
            "path": name,
            "status": "identical" if same else "different",
            "run_1": {"sha256": left["sha256"], "size_bytes": left["size_bytes"]},
            "run_2": {"sha256": right["sha256"], "size_bytes": right["size_bytes"]},
        }
        if not same:
            identical = False
            record["first_difference"] = first_difference(left_dir / name, right_dir / name)
            record["diagnostic"] = difference_diagnostic(left_dir / name, right_dir / name)
        file_results.append(record)

    differing_results = [record for record in file_results if record["status"] != "identical"]
    volatile_only = bool(differing_results) and all(
        record.get("diagnostic", {}).get("content_after_timestamp", {}).get("identical") is True
        for record in differing_results
    )
    comparison = {
        "schema_version": SCHEMA_VERSION,
        "generated_at_utc": datetime.now(timezone.utc).isoformat(),
        "case_name_run_1": left_manifest.get("case", {}).get("case_name"),
        "case_name_run_2": right_manifest.get("case", {}).get("case_name"),
        "run_classification": [left_manifest.get("classification"), right_manifest.get("classification")],
        "raw_outputs_identical": identical,
        "content_after_identified_volatile_fields_identical": identical or volatile_only,
        "compared_file_count": len(file_results),
        "different_file_count": len(differing_results),
        "files": file_results,
        "scope": (
            "Only untouched files listed in each run's raw_outputs manifest field are compared. "
            "Any field-exclusion diagnostic exists only in this separate derived comparison artifact."
        ),
    }
    temporary = output_path.with_suffix(output_path.suffix + ".tmp")
    temporary.write_text(json.dumps(comparison, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    temporary.replace(output_path)
    print(
        f"raw_outputs_identical={str(identical).lower()} "
        f"different_files={len(differing_results)} "
        f"content_after_identified_volatile_fields_identical="
        f"{str(comparison['content_after_identified_volatile_fields_identical']).lower()} "
        f"report={output_path}"
    )
    return 0 if identical else 1


if __name__ == "__main__":
    raise SystemExit(main())
