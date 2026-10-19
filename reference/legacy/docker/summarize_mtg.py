#!/usr/bin/env python3
"""Create a compact, deterministic summary of one legacy AMAPSim MTG."""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import re
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Any


SCHEMA_VERSION = 5
ENTITY_CODE = re.compile(r"[\^/+<]*([A-Za-z$]+)([0-9]+)")
EXPECTED_SYMBOLS = ("P", "B", "U", "Z", "E")
REQUIRED_SYMBOLS = ("P", "B", "E")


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


def local_name(tag: str) -> str:
    return tag.rsplit("}", 1)[-1].lower()


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def own_descendants(element: ET.Element):
    """Yield descendants owned by an OPF branch, excluding nested branches."""
    for item in element:
        if local_name(item.tag) == "branch":
            continue
        yield item
        yield from own_descendants(item)


def summarize_opf_axis_physiological_ages(
    path: Path,
    mtg_axis_count: int,
    expected_parameter_file: str,
) -> tuple[list[dict[str, Any]], dict[str, Any], dict[str, Any]]:
    resolved = path.resolve(strict=True)
    if not resolved.is_file():
        raise SummaryError(f"legacy OPF input is not a regular file: {resolved}")
    try:
        root = ET.parse(resolved).getroot()
    except ET.ParseError as error:
        raise SummaryError(f"invalid legacy OPF XML: {resolved}") from error
    if local_name(root.tag) != "opf" or root.attrib.get("version") != "2.0":
        raise SummaryError("companion input must be an OPF version-2.0 document")
    topology = next(
        (item for item in root if local_name(item.tag) == "topology"),
        None,
    )
    if topology is None:
        raise SummaryError("companion legacy OPF has no topology element")
    parameter_file = topology.attrib.get("parameter_file", "").strip()
    if parameter_file and Path(parameter_file).name != expected_parameter_file:
        raise SummaryError(
            "companion legacy OPF parameter_file does not match the MTG header"
        )

    counts: dict[int | float, int] = {}
    observed_axis_count = 0
    for branch in (item for item in root.iter() if local_name(item.tag) == "branch"):
        if branch.attrib.get("scale", "").strip() != "2":
            continue
        age_elements = [
            item
            for item in own_descendants(branch)
            if local_name(item.tag) == "phyage"
        ]
        if any(not (item.text or "").strip() for item in age_elements):
            raise SummaryError("legacy OPF phyAge must not be empty")
        ages = [
            finite_number((item.text or "").strip(), "legacy OPF phyAge")
            for item in age_elements
        ]
        if not ages:
            continue
        first_age = ages[0]
        if first_age < 1:
            raise SummaryError("legacy OPF first growth-unit phyAge must be at least one")
        compact = compact_number(first_age)
        counts[compact] = counts.get(compact, 0) + 1
        observed_axis_count += 1

    if observed_axis_count > mtg_axis_count:
        raise SummaryError(
            "legacy OPF exposes more physiological-age-bearing scale-2 branches "
            "than the companion MTG contains B rows"
        )
    unobserved_axis_count = mtg_axis_count - observed_axis_count
    rows = [
        {"physiological_age": age, "axis_count": counts[age]}
        for age in sorted(counts, key=float)
    ]
    capture = {
        "status": "complete" if unobserved_axis_count == 0 else "partial",
        "observed_axis_count": observed_axis_count,
        "unobserved_axis_count": unobserved_axis_count,
        "value_definition": (
            "first own growth-unit phyAge in each scale-2 OPF branch; nested "
            "branches are excluded"
        ),
    }
    source = {
        "filename": resolved.name,
        "size_bytes": resolved.stat().st_size,
        "sha256": sha256_file(resolved),
    }
    return rows, capture, source


def finite_number(value: str, context: str) -> float:
    try:
        number = float(value)
    except ValueError as error:
        raise SummaryError(f"{context} must be numeric, got {value!r}") from error
    if not math.isfinite(number):
        raise SummaryError(f"{context} must be finite")
    return number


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


def compressed_export_levels(lines: list[str], counts: dict[str, int]) -> dict[str, Any] | None:
    """Accept absent U/Z rows only when the raw CLASSES table omits them too."""
    missing = [symbol for symbol in EXPECTED_SYMBOLS if counts.get(symbol, 0) == 0]
    if not missing:
        return None
    required = [symbol for symbol in REQUIRED_SYMBOLS if symbol in missing]
    if required:
        raise SummaryError(f"legacy MTG contains no nodes for expected symbols: {', '.join(required)}")
    starts = [i for i, line in enumerate(lines) if line.strip() == "CLASSES:"]
    if len(starts) != 1:
        raise SummaryError("legacy MTG contains no nodes for expected symbols without a unique CLASSES table")
    ends = [i for i in range(starts[0] + 1, len(lines)) if lines[i].strip().startswith("DESCRIPTION")]
    if not ends:
        raise SummaryError("compressed levels require a complete CLASSES table")
    classes = []
    for line in lines[starts[0] + 1:ends[0]]:
        fields = line.split()
        if not fields or fields[0] == "SYMBOL" or line.lstrip().startswith("#"):
            continue
        if len(fields) != 5 or not re.fullmatch(r"[A-Za-z$]+", fields[0]) or not fields[1].isdigit():
            raise SummaryError("compressed levels require a valid CLASSES table")
        classes.append({"symbol": fields[0], "scale": int(fields[1])})
    declared = [row["symbol"] for row in classes]
    scales = [row["scale"] for row in classes]
    if len(declared) != len(set(declared)) or len(scales) != len(set(scales)) or not set(REQUIRED_SYMBOLS).issubset(declared):
        raise SummaryError("compressed levels require unique declared P/B/E classes")
    if not set(counts).issubset(declared) or any(symbol in declared for symbol in missing):
        raise SummaryError("missing U/Z rows are not explained by the declared compressed classes")
    return {
        "omitted_intermediate_symbols": missing,
        "declared_classes": classes,
        "count_basis": "raw_exported_rows_no_logical_container_reconstruction",
    }


def summarize_mtg(path: Path, opf_path: Path | None = None) -> dict[str, Any]:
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
    axis_paths_by_order: dict[int, tuple[int, ...]] = {}
    axis_records: dict[tuple[int, ...], dict[str, Any]] = {}
    axes_in_source_order: list[dict[str, Any]] = []
    axis_internode_counts: dict[tuple[int, ...], int] = {}
    bearer_child_counts: dict[tuple[tuple[int, ...], int], int] = {}
    branch_order_symbol_counts: dict[int, dict[str, int]] = {}
    branch_order_death_counts: dict[int, dict[str, int]] = {}

    for line_number, line in enumerate(lines[header_index + 1 :], start=header_index + 2):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        fields = line.split("\t")
        code_candidates = [
            (index, value.strip())
            for index, value in enumerate(fields[:first_feature_column])
            if value.strip()
        ]
        if len(code_candidates) != 1:
            raise SummaryError(
                f"line {line_number}: expected one ENTITY-CODE before feature columns, "
                f"got {code_candidates!r}"
            )
        branching_order, code = code_candidates[0]
        match = ENTITY_CODE.fullmatch(code)
        if match is None:
            raise SummaryError(f"line {line_number}: invalid ENTITY-CODE {code!r}")
        symbol = match.group(1)
        entity_index = int(match.group(2))
        counts[symbol] = counts.get(symbol, 0) + 1
        if symbol in {"B", "U", "Z", "E"}:
            order_counts = branch_order_symbol_counts.setdefault(branching_order, {})
            order_counts[symbol] = order_counts.get(symbol, 0) + 1

        def field_value(name: str) -> str:
            index = feature_columns[name]
            return fields[index].strip() if index < len(fields) else ""

        if symbol == "B":
            if branching_order == 0:
                axis_path: tuple[int, ...] = ()
                if axis_path in axis_records:
                    raise SummaryError(
                        f"line {line_number}: legacy MTG contains more than one "
                        "order-0 primary axis"
                    )
                bearer_index = None
                bearer_child_index = None
            else:
                parent_path = axis_paths_by_order.get(branching_order - 1)
                if parent_path is None:
                    raise SummaryError(
                        f"line {line_number}: order-{branching_order} axis has no "
                        f"current order-{branching_order - 1} bearer axis"
                    )
                bearer_index = axis_internode_counts.get(parent_path, 0)
                if bearer_index < 1:
                    raise SummaryError(
                        f"line {line_number}: order-{branching_order} axis has no "
                        "preceding bearer E on its parent axis"
                    )
                bearer_key = (parent_path, bearer_index)
                bearer_child_index = bearer_child_counts.get(bearer_key, 0) + 1
                bearer_child_counts[bearer_key] = bearer_child_index
                axis_path = parent_path + (bearer_index, bearer_child_index)
                if axis_path in axis_records:
                    raise SummaryError(
                        f"line {line_number}: duplicate botanical axis path {axis_path}"
                    )

            axis_record: dict[str, Any] = {
                "axis_path": list(axis_path),
                "branching_order": branching_order,
                "legacy_axis_index": entity_index,
                "internodes": [],
            }
            if bearer_index is not None and bearer_child_index is not None:
                axis_record["bearer_axis_internode_index"] = bearer_index
                axis_record["bearer_child_index"] = bearer_child_index
            axis_records[axis_path] = axis_record
            axes_in_source_order.append(axis_record)
            axis_paths_by_order[branching_order] = axis_path
            for deeper_order in tuple(axis_paths_by_order):
                if deeper_order > branching_order:
                    del axis_paths_by_order[deeper_order]

            death = field_value("DEATH")
            key = death if death else "missing"
            death_counts[key] = death_counts.get(key, 0) + 1
            order_death_counts = branch_order_death_counts.setdefault(
                branching_order,
                {},
            )
            order_death_counts[key] = order_death_counts.get(key, 0) + 1
        elif symbol == "U":
            step = field_value("STEP")
            if step:
                number = parse_number(step, "STEP", line_number)
                if not number.is_integer():
                    raise SummaryError(f"line {line_number}: STEP must be integral")
                step_values.append(int(number))
        elif symbol == "E":
            axis_path = axis_paths_by_order.get(branching_order)
            if axis_path is None:
                raise SummaryError(
                    f"line {line_number}: order-{branching_order} E has no current axis"
                )
            axis_internode_index = axis_internode_counts.get(axis_path, 0) + 1
            axis_internode_counts[axis_path] = axis_internode_index
            values = {name: field_value(name) for name in ("XX", "YY", "ZZ", "Dia")}
            if all(values.values()):
                complete_geometry_rows += 1
                parsed_values = {
                    name: parse_number(value, name, line_number)
                    for name, value in values.items()
                }
                for name, value in parsed_values.items():
                    update_range(
                        geometry_ranges,
                        name,
                        value,
                    )
            else:
                parsed_values = None
                incomplete_geometry_rows += 1
            axis_row: dict[str, Any] = {
                "axis_internode_index": axis_internode_index,
            }
            axis_row.update(
                {
                    name: (
                        None
                        if parsed_values is None
                        else compact_number(parsed_values[name])
                    )
                    for name in ("XX", "YY", "ZZ", "Dia")
                }
            )
            axis_records[axis_path]["internodes"].append(axis_row)

    compression = compressed_export_levels(lines, counts)
    if compression is not None:
        for symbol in compression["omitted_intermediate_symbols"]:
            counts[symbol] = 0
            for order_counts in branch_order_symbol_counts.values():
                order_counts[symbol] = 0
    if counts.get("P") != 1:
        raise SummaryError(f"legacy MTG must contain exactly one P node, got {counts.get('P', 0)}")
    primary_axis_count = branch_order_symbol_counts.get(0, {}).get("B", 0)
    if primary_axis_count != 1:
        raise SummaryError(
            "legacy MTG must contain exactly one order-0 primary axis, "
            f"got {primary_axis_count}"
        )
    if len(axis_records) != counts.get("B", 0):
        raise SummaryError(
            "legacy MTG axis-path reconstruction did not account for every B row"
        )
    primary_axis_internodes = axis_records[()]["internodes"]
    bearer_rank_counts: dict[int, int] = {}
    for axis_record in axes_in_source_order:
        if not axis_record["axis_path"]:
            continue
        bearer_rank = axis_record.get("bearer_axis_internode_index")
        if (
            isinstance(bearer_rank, bool)
            or not isinstance(bearer_rank, int)
            or bearer_rank < 1
        ):
            raise SummaryError(
                "every lateral B row must have a positive integer local bearer rank"
            )
        bearer_rank_counts[bearer_rank] = bearer_rank_counts.get(bearer_rank, 0) + 1
    if sum(bearer_rank_counts.values()) != counts["B"] - 1:
        raise SummaryError(
            "bearer-rank summary did not account for every lateral B row"
        )

    structure: dict[str, Any] = {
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
            "axis_internodes": axes_in_source_order,
            "primary_axis_internodes": primary_axis_internodes,
            "ranges": {
                name: {
                    "minimum": compact_number(bounds[0]),
                    "maximum": compact_number(bounds[1]),
                }
                for name, bounds in sorted(geometry_ranges.items())
            },
        },
        "branching_orders": [
            {
                "branching_order": order,
                "symbol_counts": {
                    symbol: branch_order_symbol_counts[order][symbol]
                    for symbol in sorted(branch_order_symbol_counts[order])
                },
                "axis_death_counts": {
                    key: branch_order_death_counts.get(order, {})[key]
                    for key in sorted(
                        branch_order_death_counts.get(order, {}),
                        key=lambda value: (value == "missing", value),
                    )
                },
            }
            for order in sorted(branch_order_symbol_counts)
        ],
        "bearer_ranks": [
            {
                "bearer_axis_internode_index": rank,
                "axis_count": bearer_rank_counts[rank],
            }
            for rank in sorted(bearer_rank_counts)
        ],
        "physiological_age_capture": {
            "status": "not available",
            "observed_axis_count": 0,
            "unobserved_axis_count": counts["B"],
            "reason": "no companion legacy OPF was supplied",
        },
        "branch_type_capture": {
            "status": "not available",
            "reason": (
                "the legacy MTG and OPF do not expose the simulator's "
                "ramification mechanism, and no category is inferred"
            ),
        },
    }
    if compression is not None:
        structure["export_level_compression"] = compression
    companion_opf = None
    if opf_path is not None:
        if path.resolve().stem != opf_path.resolve(strict=True).stem:
            raise SummaryError("companion legacy MTG and OPF must share a filename stem")
        physiological_ages, capture, companion_opf = (
            summarize_opf_axis_physiological_ages(
                opf_path,
                counts["B"],
                metadata["parameter_file"],
            )
        )
        structure["physiological_ages"] = physiological_ages
        structure["physiological_age_capture"] = capture

    result = {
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
            "source-file path are excluded from structural_sha256. ENTITY-CODE column "
            "position supplies the global branching-order stratum. Order-0 E rows are "
            "assigned a contiguous one-based axis_internode_index in source order. "
            "Every axis receives a recursive botanical path whose pairs are the "
            "bearer-axis E index and the child's source-order rank among axes attached "
            "to that bearer E; raw global B indexes are retained only as provenance. "
            "The bearer-rank stratum counts every lateral B row by the one-based local "
            "E/test-position rank on its immediate bearer axis. It is not geometric "
            "height or a whole-plant primary-axis rank."
        ),
    }
    if companion_opf is not None:
        result["companion_opf"] = companion_opf
        result["scope"] += (
            " Axis physiological age is the raw first own growth-unit <phyAge> "
            "value in each scale-2 OPF branch. Branches with no such value remain "
            "explicitly unobserved. Branch type is not inferred from OPF class, "
            "birth time, or branching order."
        )
    return result


def write_summary(
    summary: dict[str, Any],
    output: Path,
    overwrite: bool,
    source: Path | tuple[Path, ...],
) -> None:
    destination = output.resolve()
    sources = (source,) if isinstance(source, Path) else source
    if destination in {item.resolve() for item in sources}:
        raise SummaryError("summary output must not replace a raw MTG or OPF input")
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
    parser.add_argument(
        "--opf",
        type=Path,
        help=(
            "optional companion raw OPF used only to summarize directly recorded "
            "axis physiological ages"
        ),
    )
    parser.add_argument("--overwrite", action="store_true", help="replace an existing JSON output")
    args = parser.parse_args()

    try:
        summary = summarize_mtg(args.input, args.opf)
        if args.output is None:
            print(json.dumps(summary, ensure_ascii=False, indent=2, sort_keys=True))
        else:
            sources = (args.input,) if args.opf is None else (args.input, args.opf)
            write_summary(summary, args.output, args.overwrite, sources)
    except (OSError, UnicodeError, SummaryError) as error:
        parser.error(str(error))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
