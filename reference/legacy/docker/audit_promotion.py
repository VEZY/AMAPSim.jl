#!/usr/bin/env python3
"""Audit an authentic fixture proposal without copying or rewriting evidence."""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import sys
import tomllib
from pathlib import Path
from typing import Any


SCHEMA_VERSION = 1
EXPECTED_CLASSIFICATION = "success_with_validated_status_1"
SHA256_PATTERN_LENGTH = 64
TOP_LEVEL_KEYS = {
    "schema_version",
    "case_name",
    "capture_directory",
    "candidate_directory",
    "parameter_file",
    "age",
    "seed",
    "purpose",
    "private_reference",
    "capture",
    "derived",
    "selection",
}
CAPTURE_KEYS = {
    "run_1_manifest_sha256",
    "run_2_manifest_sha256",
    "comparison_sha256",
    "gaspp_sha256",
    "image_sha256",
    "raw_output_count",
    "different_raw_output_count",
}
DERIVED_KEYS = {
    "normalization_tool",
    "normalization_version",
    "canonical_mtg_sha256",
    "canonical_mtg_size_bytes",
    "run_1_normalization_manifest_sha256",
    "run_2_normalization_manifest_sha256",
    "legacy_summary_schema_version",
    "legacy_summary_sha256",
    "legacy_summary_size_bytes",
    "legacy_structural_sha256",
    "mesh_summary_schema_version",
    "mesh_summary_sha256",
    "mesh_summary_size_bytes",
    "mesh_coordinate_scale",
    "mesh_coordinate_unit",
}
SELECTION_KEYS = {
    "input_bundle",
    "canonical_mtg",
    "geometry_summary",
    "full_structure_summary",
    "raw_outputs",
}
SELECTION_VALUES = {
    "input_bundle": "complete_staged_bundle",
    "canonical_mtg": "one_derived_copy",
    "geometry_summary": "mesh_summary_only",
    "full_structure_summary": "external_hash_only",
    "raw_outputs": "external_hashes_only",
}


class PromotionAuditError(RuntimeError):
    """Raised when promotion evidence violates the declared contract."""


def sha256_bytes(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def sha256_file(path: Path) -> str:
    return sha256_bytes(path.read_bytes())


def load_json(path: Path) -> dict[str, Any]:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise PromotionAuditError(f"cannot read JSON {path}: {error}") from error
    if not isinstance(value, dict):
        raise PromotionAuditError(f"JSON root must be an object: {path}")
    return value


def load_toml(path: Path) -> dict[str, Any]:
    try:
        with path.open("rb") as stream:
            value = tomllib.load(stream)
    except (OSError, tomllib.TOMLDecodeError) as error:
        raise PromotionAuditError(f"cannot read TOML {path}: {error}") from error
    if not isinstance(value, dict):
        raise PromotionAuditError(f"TOML root must be a table: {path}")
    return value


def require_exact_keys(value: Any, expected: set[str], context: str) -> dict[str, Any]:
    if not isinstance(value, dict):
        raise PromotionAuditError(f"{context} must be a table")
    actual = set(value)
    missing = sorted(expected - actual)
    unknown = sorted(actual - expected)
    if missing:
        raise PromotionAuditError(f"{context} is missing fields: {', '.join(missing)}")
    if unknown:
        raise PromotionAuditError(f"{context} has unknown fields: {', '.join(unknown)}")
    return value


def require_sha256(value: Any, context: str) -> str:
    if (
        not isinstance(value, str)
        or len(value) != SHA256_PATTERN_LENGTH
        or any(character not in "0123456789abcdef" for character in value)
    ):
        raise PromotionAuditError(f"{context} must be a lowercase SHA-256 digest")
    return value


def require_nonnegative_integer(value: Any, context: str) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or value < 0:
        raise PromotionAuditError(f"{context} must be a nonnegative integer")
    return value


def validate_proposal(proposal: dict[str, Any]) -> dict[str, Any]:
    require_exact_keys(proposal, TOP_LEVEL_KEYS, "proposal")
    if (
        isinstance(proposal["schema_version"], bool)
        or proposal["schema_version"] != SCHEMA_VERSION
    ):
        raise PromotionAuditError(
            f"proposal.schema_version must be {SCHEMA_VERSION}"
        )
    for field in (
        "case_name",
        "capture_directory",
        "candidate_directory",
        "parameter_file",
        "purpose",
    ):
        if not isinstance(proposal[field], str) or not proposal[field].strip():
            raise PromotionAuditError(f"proposal.{field} must be a nonempty string")
    if proposal["private_reference"] is not True:
        raise PromotionAuditError("proposal.private_reference must be true")
    require_nonnegative_integer(proposal["age"], "proposal.age")
    require_nonnegative_integer(proposal["seed"], "proposal.seed")

    capture = require_exact_keys(proposal["capture"], CAPTURE_KEYS, "proposal.capture")
    for field in (
        "run_1_manifest_sha256",
        "run_2_manifest_sha256",
        "comparison_sha256",
        "gaspp_sha256",
        "image_sha256",
    ):
        require_sha256(capture[field], f"proposal.capture.{field}")
    require_nonnegative_integer(capture["raw_output_count"], "proposal.capture.raw_output_count")
    require_nonnegative_integer(
        capture["different_raw_output_count"],
        "proposal.capture.different_raw_output_count",
    )

    derived = require_exact_keys(proposal["derived"], DERIVED_KEYS, "proposal.derived")
    for field in (
        "canonical_mtg_sha256",
        "run_1_normalization_manifest_sha256",
        "run_2_normalization_manifest_sha256",
        "legacy_summary_sha256",
        "legacy_structural_sha256",
        "mesh_summary_sha256",
    ):
        require_sha256(derived[field], f"proposal.derived.{field}")
    for field in (
        "normalization_version",
        "canonical_mtg_size_bytes",
        "legacy_summary_schema_version",
        "legacy_summary_size_bytes",
        "mesh_summary_schema_version",
        "mesh_summary_size_bytes",
    ):
        require_nonnegative_integer(derived[field], f"proposal.derived.{field}")
    if not isinstance(derived["normalization_tool"], str) or not derived[
        "normalization_tool"
    ]:
        raise PromotionAuditError("proposal.derived.normalization_tool must be nonempty")
    scale = derived["mesh_coordinate_scale"]
    if isinstance(scale, bool) or not isinstance(scale, (int, float)) or not math.isfinite(scale):
        raise PromotionAuditError("proposal.derived.mesh_coordinate_scale must be finite")
    if not isinstance(derived["mesh_coordinate_unit"], str) or not derived[
        "mesh_coordinate_unit"
    ]:
        raise PromotionAuditError("proposal.derived.mesh_coordinate_unit must be nonempty")

    selection = require_exact_keys(
        proposal["selection"],
        SELECTION_KEYS,
        "proposal.selection",
    )
    for field, expected in SELECTION_VALUES.items():
        if selection[field] != expected:
            raise PromotionAuditError(
                f"proposal.selection.{field} must be {expected!r}"
            )
    return proposal


def resolve_within(root: Path, relative: str, context: str) -> Path:
    if not isinstance(relative, str) or not relative:
        raise PromotionAuditError(f"{context} must be a nonempty relative path")
    candidate = Path(relative)
    if candidate.is_absolute() or any(part in ("", ".", "..") for part in candidate.parts):
        raise PromotionAuditError(f"{context} must be a normalized relative path")
    root = root.resolve(strict=True)
    resolved = (root / candidate).resolve(strict=True)
    try:
        resolved.relative_to(root)
    except ValueError as error:
        raise PromotionAuditError(f"{context} escapes its root: {relative}") from error
    return resolved


def verify_file_record(root: Path, record: dict[str, Any], context: str) -> Path:
    path = resolve_within(root, record.get("path"), f"{context}.path")
    if not path.is_file():
        raise PromotionAuditError(f"{context} is not a regular file: {path}")
    if path.stat().st_size != record.get("size_bytes"):
        raise PromotionAuditError(f"{context} size does not match its manifest")
    if sha256_file(path) != record.get("sha256"):
        raise PromotionAuditError(f"{context} hash does not match its manifest")
    return path


def records_by_path(records: Any, context: str) -> dict[str, dict[str, Any]]:
    if not isinstance(records, list) or not records:
        raise PromotionAuditError(f"{context} must be a nonempty array")
    result: dict[str, dict[str, Any]] = {}
    for index, record in enumerate(records):
        if not isinstance(record, dict) or not isinstance(record.get("path"), str):
            raise PromotionAuditError(f"{context}[{index}] must contain a path")
        if record["path"] in result:
            raise PromotionAuditError(f"{context} contains duplicate path {record['path']}")
        require_sha256(record.get("sha256"), f"{context}[{index}].sha256")
        require_nonnegative_integer(record.get("size_bytes"), f"{context}[{index}].size_bytes")
        result[record["path"]] = record
    return result


def verify_manifest(
    manifest: dict[str, Any],
    proposal: dict[str, Any],
    input_root: Path,
    run_root: Path,
    context: str,
) -> tuple[dict[str, dict[str, Any]], dict[str, dict[str, Any]]]:
    if manifest.get("schema_version") != 1:
        raise PromotionAuditError(f"{context}.schema_version must be 1")
    case = manifest.get("case", {})
    expected_case = {
        "case_name": proposal["case_name"],
        "fpa": proposal["parameter_file"],
        "age": proposal["age"],
        "seed": proposal["seed"],
    }
    for field, expected in expected_case.items():
        if case.get(field) != expected:
            raise PromotionAuditError(f"{context}.case.{field} does not match proposal")
    if manifest.get("classification") != EXPECTED_CLASSIFICATION:
        raise PromotionAuditError(f"{context}.classification is not a validated success")
    if manifest.get("execution", {}).get("raw_exit_status") != 1:
        raise PromotionAuditError(f"{context} does not preserve the validated raw status 1")
    if manifest.get("validation", {}).get("all_passed") is not True:
        raise PromotionAuditError(f"{context}.validation.all_passed must be true")
    if manifest.get("binary", {}).get("gaspp", {}).get("sha256") != proposal[
        "capture"
    ]["gaspp_sha256"]:
        raise PromotionAuditError(f"{context} gaspp hash does not match proposal")
    if manifest.get("container", {}).get("docker", {}).get("image_id") != "sha256:" + proposal[
        "capture"
    ]["image_sha256"]:
        raise PromotionAuditError(f"{context} image hash does not match proposal")

    inputs = records_by_path(manifest.get("staged_inputs"), f"{context}.staged_inputs")
    source_bundle = case.get("source_bundle")
    if not isinstance(source_bundle, str):
        raise PromotionAuditError(f"{context}.case.source_bundle must be a string")
    bundle_root = resolve_within(input_root, source_bundle, f"{context}.case.source_bundle")
    for path, record in inputs.items():
        verify_file_record(bundle_root, record, f"{context}.staged_inputs[{path}]")
    declared_bundle = case.get("bundle_files")
    if declared_bundle is not None:
        if sorted(declared_bundle) != sorted(inputs):
            raise PromotionAuditError(f"{context}.case.bundle_files does not match staged inputs")
    else:
        actual_files = sorted(
            str(path.relative_to(bundle_root))
            for path in bundle_root.rglob("*")
            if path.is_file()
        )
        if actual_files != sorted(inputs):
            raise PromotionAuditError(
                f"{context} self-contained source bundle does not match staged inputs"
            )

    outputs = records_by_path(manifest.get("raw_outputs"), f"{context}.raw_outputs")
    for path, record in outputs.items():
        verify_file_record(run_root, record, f"{context}.raw_outputs[{path}]")
    return inputs, outputs


def verify_derived(
    proposal: dict[str, Any],
    candidate_root: Path,
    raw_output_runs: list[dict[str, dict[str, Any]]],
) -> dict[str, Any]:
    derived = proposal["derived"]
    run_records = []
    for run_number in (1, 2):
        run_root = candidate_root / f"run-{run_number}"
        canonical = run_root / "canonical.mtg"
        normalization = run_root / "canonicalization.json"
        if sha256_file(canonical) != derived["canonical_mtg_sha256"]:
            raise PromotionAuditError(f"run-{run_number} canonical MTG hash mismatch")
        if canonical.stat().st_size != derived["canonical_mtg_size_bytes"]:
            raise PromotionAuditError(f"run-{run_number} canonical MTG size mismatch")
        expected_manifest_hash = derived[
            f"run_{run_number}_normalization_manifest_sha256"
        ]
        if sha256_file(normalization) != expected_manifest_hash:
            raise PromotionAuditError(
                f"run-{run_number} normalization manifest hash mismatch"
            )
        record = load_json(normalization)
        if record.get("normalization_tool") != derived["normalization_tool"]:
            raise PromotionAuditError(f"run-{run_number} normalization tool mismatch")
        if record.get("normalization_version") != derived["normalization_version"]:
            raise PromotionAuditError(f"run-{run_number} normalization version mismatch")
        if record.get("canonical", {}).get("sha256") != derived["canonical_mtg_sha256"]:
            raise PromotionAuditError(f"run-{run_number} normalized hash mismatch")
        excluded = record.get("excluded_fields")
        if (
            not isinstance(excluded, list)
            or len(excluded) != 1
            or excluded[0].get("field") != "MTG generation timestamp"
            or excluded[0].get("line_number") != 1
        ):
            raise PromotionAuditError(
                f"run-{run_number} normalization excludes an unexpected field"
            )
        run_records.append(record)
    if (candidate_root / "run-1" / "canonical.mtg").read_bytes() != (
        candidate_root / "run-2" / "canonical.mtg"
    ).read_bytes():
        raise PromotionAuditError("canonical MTGs differ between fresh runs")

    mtg_paths = []
    for run_number, (record, raw_outputs) in enumerate(
        zip(run_records, raw_output_runs),
        start=1,
    ):
        run_mtg_paths = sorted(
            path for path in raw_outputs if path.lower().endswith(".mtg")
        )
        if len(run_mtg_paths) != 1:
            raise PromotionAuditError(
                f"run-{run_number} capture must contain exactly one raw MTG"
            )
        if record.get("source", {}).get("sha256") != raw_outputs[run_mtg_paths[0]][
            "sha256"
        ]:
            raise PromotionAuditError(
                f"run-{run_number} normalization source is not the captured raw MTG"
            )
        mtg_paths.append(run_mtg_paths[0])

    legacy_summary_path = candidate_root / "legacy-summary-schema5.json"
    if sha256_file(legacy_summary_path) != derived["legacy_summary_sha256"]:
        raise PromotionAuditError("legacy summary hash mismatch")
    if legacy_summary_path.stat().st_size != derived["legacy_summary_size_bytes"]:
        raise PromotionAuditError("legacy summary size mismatch")
    legacy_summary = load_json(legacy_summary_path)
    if legacy_summary.get("schema_version") != derived["legacy_summary_schema_version"]:
        raise PromotionAuditError("legacy summary schema mismatch")
    if legacy_summary.get("structural_sha256") != derived["legacy_structural_sha256"]:
        raise PromotionAuditError("legacy structural hash mismatch")
    if legacy_summary.get("source", {}).get("sha256") != raw_output_runs[0][mtg_paths[0]][
        "sha256"
    ]:
        raise PromotionAuditError("legacy summary source is not the captured raw MTG")
    legacy_run = legacy_summary.get("legacy_run", {})
    for field in ("age", "seed"):
        if legacy_run.get(field) != proposal[field]:
            raise PromotionAuditError(f"legacy summary {field} mismatch")
    if legacy_run.get("parameter_file") != proposal["parameter_file"]:
        raise PromotionAuditError("legacy summary parameter file mismatch")

    mesh_summary_path = candidate_root / "mesh-summary.json"
    if sha256_file(mesh_summary_path) != derived["mesh_summary_sha256"]:
        raise PromotionAuditError("mesh summary hash mismatch")
    if mesh_summary_path.stat().st_size != derived["mesh_summary_size_bytes"]:
        raise PromotionAuditError("mesh summary size mismatch")
    mesh_summary = load_json(mesh_summary_path)
    if mesh_summary.get("schema_version") != derived["mesh_summary_schema_version"]:
        raise PromotionAuditError("mesh summary schema mismatch")
    mesh = mesh_summary.get("mesh_summary", {})
    if mesh.get("coordinate_scale") != derived["mesh_coordinate_scale"]:
        raise PromotionAuditError("mesh coordinate scale mismatch")
    if mesh.get("coordinate_unit") != derived["mesh_coordinate_unit"]:
        raise PromotionAuditError("mesh coordinate unit mismatch")
    opf_paths = sorted(
        path for path in raw_output_runs[0] if path.lower().endswith(".opf")
    )
    if len(opf_paths) != 1:
        raise PromotionAuditError("capture must contain exactly one raw OPF")
    if mesh_summary.get("source", {}).get("sha256") != raw_output_runs[0][opf_paths[0]][
        "sha256"
    ]:
        raise PromotionAuditError("mesh summary source is not the captured raw OPF")
    return {
        "canonical_mtg_sha256": derived["canonical_mtg_sha256"],
        "canonical_mtg_size_bytes": derived["canonical_mtg_size_bytes"],
        "legacy_summary_sha256": derived["legacy_summary_sha256"],
        "legacy_summary_size_bytes": derived["legacy_summary_size_bytes"],
        "legacy_structural_sha256": derived["legacy_structural_sha256"],
        "mesh_summary_sha256": derived["mesh_summary_sha256"],
        "mesh_summary_size_bytes": derived["mesh_summary_size_bytes"],
    }


def audit_promotion(
    proposal: dict[str, Any],
    capture_root: Path,
    candidate_root: Path,
    verification: dict[str, Any],
    input_root: Path,
) -> dict[str, Any]:
    validate_proposal(proposal)
    capture_root = capture_root.resolve(strict=True)
    candidate_root = candidate_root.resolve(strict=True)
    input_root = input_root.resolve(strict=True)
    if capture_root.name != proposal["capture_directory"]:
        raise PromotionAuditError("capture directory name does not match proposal")
    if candidate_root.name != proposal["candidate_directory"]:
        raise PromotionAuditError("candidate directory name does not match proposal")

    capture = proposal["capture"]
    verification_case = verification.get("cases", {}).get(proposal["case_name"])
    if not isinstance(verification_case, dict):
        raise PromotionAuditError("verification snapshot does not contain the proposed case")
    verification_mapping = {
        "run_1_manifest_sha256": "run_1_manifest_sha256",
        "run_2_manifest_sha256": "run_2_manifest_sha256",
        "comparison_sha256": "comparison_sha256",
        "raw_output_count": "compared_file_count",
        "different_raw_output_count": "different_file_count",
    }
    for proposal_field, verification_field in verification_mapping.items():
        if capture[proposal_field] != verification_case.get(verification_field):
            raise PromotionAuditError(
                f"proposal.capture.{proposal_field} disagrees with verification snapshot"
            )
    image_id = verification.get("image_id")
    if image_id != "sha256:" + capture["image_sha256"]:
        raise PromotionAuditError("proposal image hash disagrees with verification snapshot")
    if verification.get("gaspp_sha256") != capture["gaspp_sha256"]:
        raise PromotionAuditError("proposal gaspp hash disagrees with verification snapshot")
    if verification_case.get("canonical_mtg_content_sha256") != proposal["derived"][
        "canonical_mtg_sha256"
    ]:
        raise PromotionAuditError("canonical MTG hash disagrees with verification snapshot")
    if verification_case.get("content_after_identified_volatile_fields_identical") is not True:
        raise PromotionAuditError("verification snapshot does not establish canonical identity")

    run_manifests = []
    run_inputs = []
    run_outputs = []
    for run_number in (1, 2):
        run_root = capture_root / f"run-{run_number}"
        manifest_path = run_root / "manifest.json"
        expected_hash = capture[f"run_{run_number}_manifest_sha256"]
        if sha256_file(manifest_path) != expected_hash:
            raise PromotionAuditError(f"run-{run_number} manifest hash mismatch")
        manifest = load_json(manifest_path)
        inputs, outputs = verify_manifest(
            manifest,
            proposal,
            input_root,
            run_root,
            f"run-{run_number}",
        )
        run_manifests.append(manifest)
        run_inputs.append(inputs)
        run_outputs.append(outputs)
    if run_inputs[0] != run_inputs[1]:
        raise PromotionAuditError("staged input manifests differ between fresh runs")
    if set(run_outputs[0]) != set(run_outputs[1]):
        raise PromotionAuditError("raw output names differ between fresh runs")
    if len(run_outputs[0]) != capture["raw_output_count"]:
        raise PromotionAuditError("raw output count does not match proposal")

    comparison_path = capture_root / "comparison.json"
    if sha256_file(comparison_path) != capture["comparison_sha256"]:
        raise PromotionAuditError("comparison artifact hash mismatch")
    comparison = load_json(comparison_path)
    if comparison.get("case_name_run_1") != proposal["case_name"] or comparison.get(
        "case_name_run_2"
    ) != proposal["case_name"]:
        raise PromotionAuditError("comparison case name mismatch")
    if comparison.get("compared_file_count") != capture["raw_output_count"]:
        raise PromotionAuditError("comparison raw output count mismatch")
    if comparison.get("different_file_count") != capture["different_raw_output_count"]:
        raise PromotionAuditError("comparison different-file count mismatch")
    if comparison.get("content_after_identified_volatile_fields_identical") is not True:
        raise PromotionAuditError("comparison does not establish canonical identity")
    if comparison.get("run_classification") != [EXPECTED_CLASSIFICATION] * 2:
        raise PromotionAuditError("comparison classifications are not validated successes")
    differing = [
        record
        for record in comparison.get("files", [])
        if record.get("status") != "identical"
    ]
    if len(differing) != capture["different_raw_output_count"]:
        raise PromotionAuditError("comparison differing-file records are incomplete")
    for record in differing:
        content = record.get("diagnostic", {}).get("content_after_timestamp", {})
        if content.get("identical") is not True:
            raise PromotionAuditError("comparison contains an unexplained raw difference")
        if content.get("run_1_sha256") != proposal["derived"]["canonical_mtg_sha256"]:
            raise PromotionAuditError("comparison run-1 canonical MTG hash mismatch")
        if content.get("run_2_sha256") != proposal["derived"]["canonical_mtg_sha256"]:
            raise PromotionAuditError("comparison run-2 canonical MTG hash mismatch")

    derived = verify_derived(proposal, candidate_root, run_outputs)
    input_bytes = sum(record["size_bytes"] for record in run_inputs[0].values())
    raw_bytes_per_run = sum(record["size_bytes"] for record in run_outputs[0].values())
    normalization_bytes = (
        candidate_root / "run-1" / "canonicalization.json"
    ).stat().st_size
    selected_payload_bytes = (
        input_bytes
        + derived["canonical_mtg_size_bytes"]
        + normalization_bytes
        + derived["mesh_summary_size_bytes"]
    )
    return {
        "schema_version": SCHEMA_VERSION,
        "case_name": proposal["case_name"],
        "technical_checks_passed": True,
        "private_reference": True,
        "purpose": proposal["purpose"],
        "capture": {
            "run_manifest_sha256": [
                capture["run_1_manifest_sha256"],
                capture["run_2_manifest_sha256"],
            ],
            "comparison_sha256": capture["comparison_sha256"],
            "gaspp_sha256": capture["gaspp_sha256"],
            "image_sha256": capture["image_sha256"],
            "staged_input_count": len(run_inputs[0]),
            "staged_input_bytes": input_bytes,
            "raw_output_count": len(run_outputs[0]),
            "raw_output_bytes_per_run": raw_bytes_per_run,
        },
        "derived": derived,
        "selection": proposal["selection"],
        "selected_payload_bytes": selected_payload_bytes,
        "review_boundary": {
            "promotion_complete": False,
            "scope_review_required": True,
            "scientific_acceptance_evaluated": False,
            "files_copied_into_fixture_tree": False,
            "source_revision": verification.get("scope", {}).get(
                "source_revision", "unknown"
            ),
            "redistribution_cleared": verification.get("scope", {}).get(
                "redistribution_cleared", False
            ),
        },
    }


def write_report(report: dict[str, Any], output: Path) -> None:
    output = output.expanduser().resolve(strict=False)
    output.parent.mkdir(parents=True, exist_ok=True)
    temporary = output.with_suffix(output.suffix + ".tmp")
    try:
        temporary.write_text(
            json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
            encoding="utf-8",
        )
        temporary.replace(output)
    finally:
        temporary.unlink(missing_ok=True)


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("proposal", type=Path)
    parser.add_argument("capture_root", type=Path)
    parser.add_argument("candidate_root", type=Path)
    parser.add_argument("verification", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument(
        "--input-root",
        required=True,
        type=Path,
        help="Root corresponding to source_bundle paths in the capture manifests",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    arguments = parse_args(argv)
    try:
        report = audit_promotion(
            load_toml(arguments.proposal),
            arguments.capture_root,
            arguments.candidate_root,
            load_toml(arguments.verification),
            arguments.input_root,
        )
        write_report(report, arguments.output)
    except (PromotionAuditError, FileNotFoundError, OSError) as error:
        print(f"audit_promotion.py: {error}", file=sys.stderr)
        return 2
    print(
        f"technical_checks_passed=true case={report['case_name']} "
        f"selected_payload_bytes={report['selected_payload_bytes']} "
        f"report={arguments.output}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
