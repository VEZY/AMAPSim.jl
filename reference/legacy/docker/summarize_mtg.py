#!/usr/bin/env python3
"""Create a compact, deterministic summary of one legacy AMAPSim MTG."""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import re
from pathlib import Path
from typing import Any


SCHEMA_VERSION = 1
ENTITY_CODE = re.compile(r"[\^/+<]*([A-Za-z$]+)([0-9]+)")
EXPECTED_SYMBOLS = ("P", "B", "U", "Z", "E")


class SummaryError(RuntimeError):
    pass


def sha256_bytes(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def canonical_sha256(value: Any) -> str:
    encoded = json.dumps(
        value,
        ensure_ascii=False,
        separators=(",", ":"),
        sort_keys=True,
    ).encode("utf-8")
    return sha256_bytes(encoded)


def parse_number(value: str, field: str, line_number: int) -> float:
    try:
        number = float(value)
    except ValueError as error:
        raise SummaryError(
            f"line {line_number}: {field} must be numeric, got {value!r}"
        ) from error
    if not math.isfinite(number):
        raise SummaryError(f"line {line_number}: {field} must be finite")
    return number


def compact_number(number: float) -> int | float:
    return int(number) if number.is_integer() else number


def parse_header_metadata(lines: list[str]) -> dict[str, Any]:
    raw: dict[str, str] = {}
    for line in lines:
        if line.startswith("#file "):
            raw["parameter_file"] = line.removeprefix("#file ").strip()
        elif line.startswith("#age "):
            raw["age"] = line.removeprefix("#age ").strip()
        elif line.startswith("#seed "):
            raw["seed"] = line.removeprefix("#seed ").strip()

    missing = [field for field in ("parameter_file", "age", "seed") if field not in raw]
    if missing:
        raise SummaryError(f"missing legacy MTG header fields: {', '.join(missing)}")
    try:
        age = int(raw["age"])
        seed = int(raw["seed"])
    except ValueError as error:
        raise SummaryError("legacy MTG age and seed headers must be integers") from error
    return {
        "parameter_file": Path(raw["parameter_file"]).name,
        "age": age,
        "seed": seed,
    }


def update_range(ranges: dict[str, list[float]], field: str, value: float) -> None:
    current = ranges.setdefault(field, [value, value])
    current[0] = min(current[0], value)
    current[1] = max(current[1], value)


def summarize_mtg(path: Path) -> dict[str, Any]:
    resolved = path.resolve(strict=True)
    if not resolved.is_file():
        raise SummaryError(f"legacy MTG input is not a regular file: {resolved}")

    raw_bytes = resolved.read_bytes()
    lines = raw_bytes.decode("latin-1").splitlines()
    metadata = parse_header_metadata(lines)

    try:
        mtg_marker = next(index for index, line in enumerate(lines) if line.strip() == "MTG:")
        header_index = next(
            index
            for index in range(mtg_marker + 1, len(lines))
            if lines[index].startswith("ENTITY-CODE")
        )
    except StopIteration as error:
        raise SummaryError("legacy MTG body or ENTITY-CODE header is missing") from error

    header_fields = lines[header_index].split("\t")
    feature_columns = {
        name: index
        for index, name in enumerate(header_fields)
        if index > 0 and name
    }
    required_features = {"XX", "YY", "ZZ", "Dia", "STEP", "DEATH"}
    missing_features = sorted(required_features - set(feature_columns))
    if missing_features:
        raise SummaryError(
            f"legacy MTG feature columns are missing: {', '.join(missing_features)}"
        )
    first_feature_column = min(feature_columns.values())

    counts: dict[str, int] = {}
    death_counts: dict[str, int] = {}
    step_values: list[int] = []
    geometry_ranges: dict[str, list[float]] = {}
    complete_geometry_rows = 0
    incomplete_geometry_rows = 0

    for line_number, line in enumerate(lines[header_index + 1 :], start=header_index + 2):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        fields = line.split("\t")
        code_candidates = [
            value.strip()
            for value in fields[:first_feature_column]
            if value.strip()
        ]
        if len(code_candidates) != 1:
            raise SummaryError(
                f"line {line_number}: expected one ENTITY-CODE before feature columns, "
                f"got {code_candidates!r}"
            )
        code = code_candidates[0]
        match = ENTITY_CODE.fullmatch(code)
        if match is None:
            raise SummaryError(f"line {line_number}: invalid ENTITY-CODE {code!r}")
        symbol = match.group(1)
        counts[symbol] = counts.get(symbol, 0) + 1

        def field_value(name: str) -> str:
            index = feature_columns[name]
            return fields[index].strip() if index < len(fields) else ""

        if symbol == "B":
            death = field_value("DEATH")
            key = death if death else "missing"
            death_counts[key] = death_counts.get(key, 0) + 1
        elif symbol == "U":
            step = field_value("STEP")
            if step:
                number = parse_number(step, "STEP", line_number)
                if not number.is_integer():
                    raise SummaryError(f"line {line_number}: STEP must be integral")
                step_values.append(int(number))
        elif symbol == "E":
            values = {name: field_value(name) for name in ("XX", "YY", "ZZ", "Dia")}
            if all(values.values()):
                complete_geometry_rows += 1
                for name, value in values.items():
                    update_range(
                        geometry_ranges,
                        name,
                        parse_number(value, name, line_number),
                    )
            else:
                incomplete_geometry_rows += 1

    missing_symbols = [symbol for symbol in EXPECTED_SYMBOLS if counts.get(symbol, 0) == 0]
    if missing_symbols:
        raise SummaryError(
            f"legacy MTG contains no nodes for expected symbols: {', '.join(missing_symbols)}"
        )
    if counts.get("P") != 1:
        raise SummaryError(f"legacy MTG must contain exactly one P node, got {counts.get('P', 0)}")

    structure = {
        "symbol_counts": {symbol: counts[symbol] for symbol in sorted(counts)},
        "axis_death_counts": {
            key: death_counts[key]
            for key in sorted(death_counts, key=lambda value: (value == "missing", value))
        },
        "growth_unit_step": {
            "observed_count": len(step_values),
            "missing_count": counts["U"] - len(step_values),
            "minimum": min(step_values) if step_values else None,
            "maximum": max(step_values) if step_values else None,
        },
        "geometry": {
            "complete_internode_rows": complete_geometry_rows,
            "incomplete_internode_rows": incomplete_geometry_rows,
            "ranges": {
                name: {
                    "minimum": compact_number(bounds[0]),
                    "maximum": compact_number(bounds[1]),
                }
                for name, bounds in sorted(geometry_ranges.items())
            },
        },
    }
    return {
        "schema_version": SCHEMA_VERSION,
        "source": {
            "filename": resolved.name,
            "size_bytes": len(raw_bytes),
            "sha256": sha256_bytes(raw_bytes),
        },
        "legacy_run": metadata,
        "structure": structure,
        "structural_sha256": canonical_sha256(structure),
        "scope": (
            "This summary is derived without modifying the raw MTG. The timestamp line and "
            "source-file path are excluded from structural_sha256."
        ),
    }


def write_summary(
    summary: dict[str, Any],
    output: Path,
    overwrite: bool,
    source: Path,
) -> None:
    destination = output.resolve()
    if destination == source.resolve():
        raise SummaryError("summary output must not replace the raw MTG input")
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
    parser.add_argument("input", type=Path, help="raw legacy MTG to summarize")
    parser.add_argument("output", type=Path, nargs="?", help="optional JSON output path")
    parser.add_argument("--overwrite", action="store_true", help="replace an existing JSON output")
    args = parser.parse_args()

    try:
        summary = summarize_mtg(args.input)
        if args.output is None:
            print(json.dumps(summary, ensure_ascii=False, indent=2, sort_keys=True))
        else:
            write_summary(summary, args.output, args.overwrite, args.input)
    except (OSError, UnicodeError, SummaryError) as error:
        parser.error(str(error))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
