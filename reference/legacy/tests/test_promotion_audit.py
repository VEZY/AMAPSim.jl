from __future__ import annotations

import copy
import hashlib
import importlib.util
import json
import tempfile
import unittest
from pathlib import Path


DOCKER_DIR = Path(__file__).resolve().parents[1] / "docker"


def load_module(name: str, filename: str):
    spec = importlib.util.spec_from_file_location(name, DOCKER_DIR / filename)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Cannot load {filename}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


audit_promotion = load_module(
    "amapsim_reference_audit_promotion",
    "audit_promotion.py",
)
canonicalize_mtg = load_module(
    "amapsim_reference_promotion_canonicalize_mtg",
    "canonicalize_mtg.py",
)


def sha256_bytes(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def file_record(root: Path, path: str) -> dict[str, object]:
    content = (root / path).read_bytes()
    return {
        "path": path,
        "size_bytes": len(content),
        "sha256": sha256_bytes(content),
    }


def write_json(path: Path, value: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(value, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )


class PromotionAuditTests(unittest.TestCase):
    case_name = "synthetic_age12_seed7"
    capture_name = "synthetic-capture"
    candidate_name = "synthetic_age12_seed7"
    gaspp_sha256 = "1" * 64
    image_sha256 = "2" * 64

    def build_evidence(self, root: Path):
        input_root = root / "inputs"
        bundle = input_root / "samples" / "case"
        bundle.mkdir(parents=True)
        (bundle / "input.fpa").write_text("parameter\n", encoding="utf-8")
        (bundle / "shape.smb").write_text("symbol\n", encoding="utf-8")
        input_records = [
            file_record(bundle, "input.fpa"),
            file_record(bundle, "shape.smb"),
        ]

        capture_root = root / self.capture_name
        manifests = []
        raw_output_maps = []
        timestamps = ("Tue Aug  4 08:03:27 2026", "Tue Aug  4 08:03:50 2026")
        for run_number, timestamp in enumerate(timestamps, start=1):
            run_root = capture_root / f"run-{run_number}"
            raw_root = run_root / "raw"
            raw_root.mkdir(parents=True)
            (raw_root / "plant.mtg").write_bytes(
                f"#{timestamp}\nCODE:\tFORM-A\nCLASSES:\n".encode("ascii")
            )
            (raw_root / "plant.opf").write_text(
                "<?xml version='1.0'?><opf></opf>\n",
                encoding="utf-8",
            )
            output_records = [
                file_record(run_root, "raw/plant.mtg"),
                file_record(run_root, "raw/plant.opf"),
            ]
            manifest = {
                "schema_version": 1,
                "case": {
                    "case_name": self.case_name,
                    "fpa": "input.fpa",
                    "age": 12,
                    "seed": 7,
                    "source_bundle": "samples/case",
                    "bundle_files": ["input.fpa", "shape.smb"],
                },
                "classification": audit_promotion.EXPECTED_CLASSIFICATION,
                "execution": {"raw_exit_status": 1},
                "validation": {"all_passed": True},
                "binary": {"gaspp": {"sha256": self.gaspp_sha256}},
                "container": {
                    "docker": {"image_id": "sha256:" + self.image_sha256}
                },
                "staged_inputs": input_records,
                "raw_outputs": output_records,
            }
            write_json(run_root / "manifest.json", manifest)
            manifests.append(manifest)
            raw_output_maps.append({record["path"]: record for record in output_records})

        canonical = b"CODE:\tFORM-A\nCLASSES:\n"
        canonical_sha256 = sha256_bytes(canonical)
        comparison = {
            "schema_version": 1,
            "case_name_run_1": self.case_name,
            "case_name_run_2": self.case_name,
            "run_classification": [audit_promotion.EXPECTED_CLASSIFICATION] * 2,
            "raw_outputs_identical": False,
            "content_after_identified_volatile_fields_identical": True,
            "compared_file_count": 2,
            "different_file_count": 1,
            "files": [
                {
                    "path": "raw/plant.mtg",
                    "status": "different",
                    "diagnostic": {
                        "content_after_timestamp": {
                            "identical": True,
                            "run_1_sha256": canonical_sha256,
                            "run_2_sha256": canonical_sha256,
                        }
                    },
                },
                {"path": "raw/plant.opf", "status": "identical"},
            ],
        }
        write_json(capture_root / "comparison.json", comparison)

        candidate_root = root / "candidates" / self.candidate_name
        for run_number in (1, 2):
            canonicalize_mtg.canonicalize_file(
                capture_root / f"run-{run_number}" / "raw" / "plant.mtg",
                candidate_root / f"run-{run_number}" / "canonical.mtg",
                candidate_root / f"run-{run_number}" / "canonicalization.json",
            )

        structural_sha256 = "3" * 64
        legacy_summary = {
            "schema_version": 5,
            "source": raw_output_maps[0]["raw/plant.mtg"],
            "legacy_run": {
                "parameter_file": "input.fpa",
                "age": 12,
                "seed": 7,
            },
            "structure": {},
            "structural_sha256": structural_sha256,
        }
        legacy_summary["source"] = {
            "filename": "plant.mtg",
            "sha256": legacy_summary["source"]["sha256"],
            "size_bytes": legacy_summary["source"]["size_bytes"],
        }
        legacy_path = candidate_root / "legacy-summary-schema5.json"
        write_json(legacy_path, legacy_summary)

        mesh_summary = {
            "schema_version": 1,
            "source": {
                "filename": "plant.opf",
                "sha256": raw_output_maps[0]["raw/plant.opf"]["sha256"],
                "size_bytes": raw_output_maps[0]["raw/plant.opf"]["size_bytes"],
            },
            "mesh_summary": {"coordinate_scale": 1.0, "coordinate_unit": "cm"},
        }
        mesh_path = candidate_root / "mesh-summary.json"
        write_json(mesh_path, mesh_summary)

        manifest_paths = [
            capture_root / "run-1" / "manifest.json",
            capture_root / "run-2" / "manifest.json",
        ]
        normalization_paths = [
            candidate_root / "run-1" / "canonicalization.json",
            candidate_root / "run-2" / "canonicalization.json",
        ]
        proposal = {
            "schema_version": 1,
            "case_name": self.case_name,
            "capture_directory": self.capture_name,
            "candidate_directory": self.candidate_name,
            "parameter_file": "input.fpa",
            "age": 12,
            "seed": 7,
            "purpose": "Synthetic audit-only evidence.",
            "private_reference": True,
            "capture": {
                "run_1_manifest_sha256": audit_promotion.sha256_file(manifest_paths[0]),
                "run_2_manifest_sha256": audit_promotion.sha256_file(manifest_paths[1]),
                "comparison_sha256": audit_promotion.sha256_file(
                    capture_root / "comparison.json"
                ),
                "gaspp_sha256": self.gaspp_sha256,
                "image_sha256": self.image_sha256,
                "raw_output_count": 2,
                "different_raw_output_count": 1,
            },
            "derived": {
                "normalization_tool": "reference/legacy/docker/canonicalize_mtg.py",
                "normalization_version": 1,
                "canonical_mtg_sha256": canonical_sha256,
                "canonical_mtg_size_bytes": len(canonical),
                "run_1_normalization_manifest_sha256": audit_promotion.sha256_file(
                    normalization_paths[0]
                ),
                "run_2_normalization_manifest_sha256": audit_promotion.sha256_file(
                    normalization_paths[1]
                ),
                "legacy_summary_schema_version": 5,
                "legacy_summary_sha256": audit_promotion.sha256_file(legacy_path),
                "legacy_summary_size_bytes": legacy_path.stat().st_size,
                "legacy_structural_sha256": structural_sha256,
                "mesh_summary_schema_version": 1,
                "mesh_summary_sha256": audit_promotion.sha256_file(mesh_path),
                "mesh_summary_size_bytes": mesh_path.stat().st_size,
                "mesh_coordinate_scale": 1.0,
                "mesh_coordinate_unit": "cm",
            },
            "selection": copy.deepcopy(audit_promotion.SELECTION_VALUES),
        }
        verification = {
            "schema_version": 1,
            "image_id": "sha256:" + self.image_sha256,
            "gaspp_sha256": self.gaspp_sha256,
            "cases": {
                self.case_name: {
                    "run_1_manifest_sha256": proposal["capture"][
                        "run_1_manifest_sha256"
                    ],
                    "run_2_manifest_sha256": proposal["capture"][
                        "run_2_manifest_sha256"
                    ],
                    "comparison_sha256": proposal["capture"]["comparison_sha256"],
                    "compared_file_count": 2,
                    "different_file_count": 1,
                    "content_after_identified_volatile_fields_identical": True,
                    "canonical_mtg_content_sha256": canonical_sha256,
                }
            },
            "scope": {"source_revision": "unknown", "redistribution_cleared": False},
        }
        return proposal, capture_root, candidate_root, verification, input_root

    def test_complete_technical_audit_passes_without_promoting_files(self):
        with tempfile.TemporaryDirectory() as directory:
            evidence = self.build_evidence(Path(directory))
            report = audit_promotion.audit_promotion(*evidence)

        self.assertTrue(report["technical_checks_passed"])
        self.assertFalse(report["review_boundary"]["promotion_complete"])
        self.assertTrue(report["review_boundary"]["scope_review_required"])
        self.assertFalse(report["review_boundary"]["files_copied_into_fixture_tree"])
        self.assertEqual(report["capture"]["staged_input_count"], 2)

    def test_tampered_raw_output_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            evidence = self.build_evidence(Path(directory))
            (evidence[1] / "run-1" / "raw" / "plant.opf").write_text(
                "tampered\n",
                encoding="utf-8",
            )
            with self.assertRaisesRegex(
                audit_promotion.PromotionAuditError,
                "size does not match|hash does not match",
            ):
                audit_promotion.audit_promotion(*evidence)

    def test_tampered_canonical_output_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            evidence = self.build_evidence(Path(directory))
            (evidence[2] / "run-2" / "canonical.mtg").write_bytes(b"tampered")
            with self.assertRaisesRegex(
                audit_promotion.PromotionAuditError,
                "canonical MTG hash mismatch",
            ):
                audit_promotion.audit_promotion(*evidence)

    def test_unknown_proposal_field_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            evidence = list(self.build_evidence(Path(directory)))
            evidence[0] = copy.deepcopy(evidence[0])
            evidence[0]["unreviewed_option"] = True
            with self.assertRaisesRegex(
                audit_promotion.PromotionAuditError,
                "unknown fields",
            ):
                audit_promotion.audit_promotion(*evidence)

    def test_future_promotion_proposal_schema_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            evidence = list(self.build_evidence(Path(directory)))
            evidence[0] = copy.deepcopy(evidence[0])
            evidence[0]["schema_version"] = 2
            with self.assertRaisesRegex(
                audit_promotion.PromotionAuditError,
                "schema_version must be 1",
            ):
                audit_promotion.audit_promotion(*evidence)


if __name__ == "__main__":
    unittest.main()
