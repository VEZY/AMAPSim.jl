#!/usr/bin/env python3
"""Create a deterministic derived MTG without the legacy timestamp line."""

from __future__ import annotations

import hashlib
import json
import re
import sys
from pathlib import Path
from typing import Any


NORMALIZATION_VERSION = 1
MTG_TIMESTAMP = re.compile(
    rb"^#[A-Z][a-z]{2} [A-Z][a-z]{2} [ 0-9][0-9] "
    rb"[0-9]{2}:[0-9]{2}:[0-9]{2} [0-9]{4}\r?\n?$"
)


class CanonicalizationError(RuntimeError):
    """Raised when a raw MTG cannot be canonicalized safely."""


def sha256_bytes(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def canonicalize_bytes(raw: bytes) -> tuple[bytes, str]:
    lines = raw.splitlines(keepends=True)
    if not lines:
        raise CanonicalizationError("raw MTG is empty")
    if MTG_TIMESTAMP.fullmatch(lines[0]) is None:
        raise CanonicalizationError(
            "raw MTG line 1 is not the documented generation timestamp"
        )
    canonical = b"".join(lines[1:])
    if not canonical:
        raise CanonicalizationError("raw MTG contains no content after its timestamp")
    timestamp = lines[0].decode("ascii").rstrip("\r\n")
    return canonical, timestamp


def normalization_manifest(
    source: Path,
    output: Path,
    manifest: Path,
    raw: bytes,
    canonical: bytes,
    timestamp: str,
) -> dict[str, Any]:
    return {
        "schema_version": 1,
        "normalization_tool": "reference/legacy/docker/canonicalize_mtg.py",
        "normalization_version": NORMALIZATION_VERSION,
        "command": [
            "canonicalize_mtg.py",
            source.name,
            output.name,
            manifest.name,
        ],
        "source": {
            "filename": source.name,
            "size_bytes": len(raw),
            "sha256": sha256_bytes(raw),
        },
        "canonical": {
            "filename": output.name,
            "size_bytes": len(canonical),
            "sha256": sha256_bytes(canonical),
        },
        "excluded_fields": [
            {
                "field": "MTG generation timestamp",
                "line_number": 1,
                "source_value": timestamp,
            }
        ],
        "scope": (
            "The canonical file is a new derived artifact. Only the documented "
            "line-1 generation timestamp is removed; the raw MTG is not modified."
        ),
    }


def _resolved_target(path: Path) -> Path:
    return path.expanduser().resolve(strict=False)


def canonicalize_file(source: Path, output: Path, manifest: Path) -> dict[str, Any]:
    source = source.expanduser().resolve(strict=True)
    output = _resolved_target(output)
    manifest = _resolved_target(manifest)
    if not source.is_file():
        raise CanonicalizationError(f"raw MTG is not a regular file: {source}")
    if output == source or manifest == source:
        raise CanonicalizationError("derived paths must not overwrite the raw MTG")
    if output == manifest:
        raise CanonicalizationError("canonical MTG and manifest paths must differ")

    raw = source.read_bytes()
    canonical, timestamp = canonicalize_bytes(raw)
    record = normalization_manifest(
        source,
        output,
        manifest,
        raw,
        canonical,
        timestamp,
    )
    manifest_bytes = (
        json.dumps(record, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    ).encode("utf-8")

    output.parent.mkdir(parents=True, exist_ok=True)
    manifest.parent.mkdir(parents=True, exist_ok=True)
    output_temporary = output.with_suffix(output.suffix + ".tmp")
    manifest_temporary = manifest.with_suffix(manifest.suffix + ".tmp")
    try:
        output_temporary.write_bytes(canonical)
        manifest_temporary.write_bytes(manifest_bytes)
        output_temporary.replace(output)
        manifest_temporary.replace(manifest)
    finally:
        output_temporary.unlink(missing_ok=True)
        manifest_temporary.unlink(missing_ok=True)
    return record


def main(argv: list[str] | None = None) -> int:
    arguments = sys.argv[1:] if argv is None else argv
    if len(arguments) != 3:
        print(
            "usage: canonicalize_mtg.py RAW.mtg CANONICAL.mtg MANIFEST.json",
            file=sys.stderr,
        )
        return 64
    try:
        record = canonicalize_file(*(Path(argument) for argument in arguments))
    except (CanonicalizationError, FileNotFoundError, OSError) as error:
        print(f"canonicalize_mtg.py: {error}", file=sys.stderr)
        return 2
    print(
        f"canonical_sha256={record['canonical']['sha256']} "
        f"canonical_size_bytes={record['canonical']['size_bytes']}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
