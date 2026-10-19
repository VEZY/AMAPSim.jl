#!/usr/bin/env python3
"""Offline protocol tests using hand-authored records, never scientific oracles.

The retained scientific fixtures are produced separately from real C++ captures.
These examples exercise extraction failures, indexing and publication safety.
"""

from __future__ import annotations

from copy import deepcopy
import importlib.util
import json
from pathlib import Path
import tempfile
import tomllib
import unittest


EXTRACTOR_PATH = Path(__file__).resolve().parents[1] / "cpp" / "extract_mechanisms.py"
SPEC = importlib.util.spec_from_file_location("extract_mechanisms", EXTRACTOR_PATH)
assert SPEC is not None and SPEC.loader is not None
EXTRACTOR = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(EXTRACTOR)


def row(kind, **values):
    return dict(schema_version=1, record_kind=kind, **values)


def axis(axis_id=1, parent_axis_id=0, **values):
    record = row("axis_snapshot", axis_id=axis_id, parent_axis_id=parent_axis_id,
                 bearer_test_index_zero_based=0, nature=0,
                 growth_unit_count=1, realized_count=1)
    record.update(values)
    return record


def organ(axis_id=1, index=0, **values):
    record = row("geometry", axis_id=axis_id,
                 axis_internode_index_zero_based=index,
                 tip_x=0, tip_y=0, tip_z=0.1, diameter_top=0.01)
    record.update(values)
    return record


def growth_records():
    return [
        row("bud_event_begin", event_index=1, time=0.5, axis_id=1, parent_axis_id=0),
        row("bud_event_end", event_index=1, time=0.5, axis_id=1, parent_axis_id=0,
            death_after_growth=0, end_unit_after_growth=6,
            realized_before=0, realized_after=1, growth_unit_index_zero_based=0,
            cycle_index_zero_based=0, growth_unit_test_index_zero_based=0,
            main_test_created=1, main_growth_unit_test_index_zero_based=0,
            completed_growth_unit_test_count=1, axis_test_count=1,
            intrinsic_cycle_ended=1, next_time=1.0),
        row("configuration", topology_simplification=0, geometry_simplification=0, horizon=1.0),
        axis(), organ(),
        row("oracle_complete", axis_count=1, geometry_count=1, horizon=1.0),
    ]


def encoded(records):
    return b"".join(json.dumps(record, sort_keys=True, separators=(",", ":")).encode() + b"\n"
                    for record in records)


def capture(raw, *, records=None, **values):
    run = dict(sha256=EXTRACTOR.digest(raw), harness_exit_status=0,
               gaspp_exit_status=1, sanitizer_status="not_run")
    if records is not None:
        run["record_count"] = len(records)
    document = dict(schema_version=1, oracle="native_cpp_instrumented_source",
                    parameter_origin="caller_provided_not_classified_by_producer",
                    parameter_sha256="a" * 64, stage=1.0, seed=7,
                    geometry=True, runs=[run])
    document.update(values)
    return json.dumps(document, sort_keys=True).encode()


def extract(records, **values):
    raw = encoded(records)
    return EXTRACTOR.extract(raw, capture(raw, records=records, **values),
                             input_kind="authored_synthetic")


class MechanismExtractionTests(unittest.TestCase):
    def test_deterministic_roundtrip_and_declared_projection(self):
        records = growth_records()
        expected = extract(records)
        payload = EXTRACTOR.toml_bytes(expected)
        self.assertEqual(payload, EXTRACTOR.toml_bytes(extract(deepcopy(records))))
        self.assertEqual(tomllib.loads(payload.decode()), expected)
        event = expected["events"][0]
        self.assertEqual((event["growth_unit_index"], event["cycle_index"],
                          event["growth_unit_test_index"]), (1, 1, 1))
        self.assertTrue(event["growth_unit_ended"] and event["cycle_ended"])
        self.assertNotIn("growth_unit_index_zero_based", event)
        self.assertIsInstance(expected["manifest"]["plants"][0]["geometry"]["primary_axis_internodes"][0]["XX"], float)
        declaration = EXTRACTOR.declarations(expected)
        self.assertIn("plants[1].summary.axis_count", declaration["manifest_fields"])
        self.assertIn("plants[1].geometry.primary_axis_internodes[1].XX", declaration["manifest_fields"])
        self.assertNotIn("unavailable_fields", declaration["event_fields"])
        self.assertEqual(declaration["branch_fields"], [])
        self.assertEqual(expected["provenance"]["input_kind"], "authored_synthetic")

    def test_intrinsic_cycle_end_and_main_site_are_distinct_from_dispatch_and_tail(self):
        records = growth_records()
        records[1].update(death_after_growth=1, end_unit_after_growth=3,
                          intrinsic_cycle_ended=1,
                          main_growth_unit_test_index_zero_based=2,
                          growth_unit_test_index_zero_based=3,
                          completed_growth_unit_test_count=4, axis_test_count=4)
        event = extract(records)["events"][0]
        self.assertTrue(event["cycle_ended"])
        self.assertTrue(event["bud_died"])
        self.assertEqual(event["growth_unit_test_index"], 3)
        self.assertEqual(event["completed_growth_unit_test_count"], 4)
        self.assertEqual(event["axis_test_count"], 4)
        records[1].update(main_test_created=0, main_growth_unit_test_index_zero_based=-1)
        event = extract(records)["events"][0]
        self.assertNotIn("growth_unit_test_index", event)
        self.assertIn("growth_unit_test_index", event["not_applicable_fields"])
        del records[1]["intrinsic_cycle_ended"]
        with self.assertRaises(ValueError):
            extract(records)

    def test_pending_growth_unit_remains_unavailable(self):
        records = growth_records()
        records[1].update(growth_unit_index_zero_based=-1, cycle_index_zero_based=-1,
                          growth_unit_test_index_zero_based=-1, realized_after=0,
                          next_time=2.5)
        records[3].update(growth_unit_count=0, realized_count=0)
        records.pop(4)
        records[-1]["geometry_count"] = 0
        event = extract(records)["events"][0]
        self.assertEqual(event["next_dormancy_time"], 2.5)
        self.assertFalse(event["bud_died"])
        self.assertNotIn("growth_unit_index", event)
        self.assertIn("growth_unit_index", event["unavailable_fields"])
        self.assertNotIn("dormancy_phase", event)

    def test_traumatic_branches_after_growth_end_remain_same_event(self):
        records = growth_records()
        branches = [row("branch_created", time=0.5, axis_id=child, parent_axis_id=1,
                        mechanism_source_code=4, birth_time=0.5,
                        lateral_production_index_zero_based=0,
                        whorl_slot_one_based=slot, whorl_size=2,
                        bearer_axis_test_index_zero_based=0)
                    for slot, child in enumerate((2, 3), 1)]
        records[2:2] = branches
        records[-1]["axis_count"] = 3
        records[-1]["geometry_count"] = 3
        records[-1:-1] = [axis(2, 1), axis(3, 1), organ(2), organ(3)]
        expected = extract(records)
        self.assertEqual(expected["events"][0]["traumatic_branch_count"], 2)
        self.assertEqual([branch["axis_id"] for branch in expected["branches"]], [2, 3])
        self.assertEqual([branch["event_index"] for branch in expected["branches"]], [1, 1])
        self.assertEqual([branch["bearer_test_index"] for branch in expected["branches"]], [1, 1])
        paths = expected["manifest"]["plants"][0]["geometry"]["axis_internodes"]
        self.assertEqual([record["axis_path"] for record in paths], [[], [1, 1], [1, 2]])

    def test_total_pruning_observes_empty_topology_and_geometry(self):
        records = [
            row("bud_event_begin", event_index=1, time=1.0, axis_id=1, parent_axis_id=0),
            row("pruning_begin", time=1.0, axis_id=1, mode=1),
            row("pruning_total", time=1.0, axis_id=1),
            row("configuration", topology_simplification=0, geometry_simplification=0, horizon=1.0),
            row("oracle_complete", axis_count=0, geometry_count=0, horizon=1.0),
        ]
        expected = extract(records)
        self.assertEqual(expected["events"][0]["pruning_event"], "total_pruning")
        self.assertEqual(expected["events"][0]["pruning_action"], "total_axis_pruning")
        plant = expected["manifest"]["plants"][0]
        self.assertEqual(plant["summary"]["axis_count"], 0)
        self.assertEqual(plant["geometry"]["axis_internodes"], [])
        self.assertEqual(plant["geometry"]["primary_axis_internodes"], [])

    def test_raw_identity_and_manifest_success_are_required(self):
        records = growth_records()
        raw = encoded(records)
        manifest = json.loads(capture(raw, records=records))
        invalid = []
        for field, value in (("sha256", "0" * 64), ("harness_exit_status", 1),
                             ("gaspp_exit_status", 0), ("sanitizer_status", "diagnostics_present"),
                             ("record_count", 500)):
            changed = deepcopy(manifest)
            changed["runs"][0][field] = value
            invalid.append(changed)
        for field, value in (("oracle", "Julia"), ("stage", 2.0),
                             ("parameter_sha256", "bad"), ("seed", True)):
            changed = deepcopy(manifest)
            changed[field] = value
            invalid.append(changed)
        for changed in invalid:
            with self.subTest(manifest=changed), self.assertRaises(ValueError):
                EXTRACTOR.extract(raw, json.dumps(changed).encode())

    def test_incomplete_ambiguous_and_unobserved_records_are_rejected(self):
        records = growth_records()
        invalid_sets = [records[:-1], records + [records[-1]],
                        [dict(records[0], record_kind="invented_event")] + records[1:],
                        [dict(records[0], event_index=2)] + records[1:],
                        [records[0], dict(records[1], time=0.6)] + records[2:],
                        [records[0], dict(records[1], axis_id=2)] + records[2:]]
        simplified = deepcopy(records)
        simplified[2]["topology_simplification"] = 3
        invalid_sets.append(simplified)
        reordered = records[2:3] + records[:2] + records[3:]
        invalid_sets.append(reordered)
        missing_growth_end = records[:1] + records[2:]
        invalid_sets.append(missing_growth_end)
        duplicate_organ = records[:-1] + [records[4], dict(records[-1], geometry_count=2)]
        invalid_sets.append(duplicate_organ)
        for invalid in invalid_sets:
            with self.subTest(records=invalid), self.assertRaises(ValueError):
                extract(invalid)

    def test_duplicate_keys_and_nonfinite_numbers_are_rejected(self):
        for payload in (b'{"a":1,"a":2}', b'{"a":NaN}', b'{"a":Infinity}'):
            with self.subTest(payload=payload), self.assertRaises(ValueError):
                EXTRACTOR.load_json(payload)

    def test_output_refuses_overwrite_and_source_aliases(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "capture.jsonl"
            source.write_bytes(b"preserved source")
            alias = root / "source-alias"
            alias.symlink_to(source)
            for output in (source, alias):
                with self.subTest(output=output), self.assertRaises(ValueError):
                    EXTRACTOR.publish(output, b"forbidden", [source], True)
            output = root / "expected.toml"
            EXTRACTOR.publish(output, b"first", [source], False)
            with self.assertRaises(ValueError):
                EXTRACTOR.publish(output, b"second", [source], False)
            self.assertEqual(output.read_bytes(), b"first")
            EXTRACTOR.publish(output, b"second", [source], True)
            self.assertEqual(output.read_bytes(), b"second")
            self.assertEqual(source.read_bytes(), b"preserved source")

    def test_retained_cpp_captures_reextract_to_exact_expected_bytes(self):
        # This gate never executes the producer, C++, Julia or Docker. The
        # producer manifest is provenance data; none of its paths/commands run.
        repository = EXTRACTOR_PATH.parents[3]
        fixture_root = repository / "test" / "fixtures" / "cpp_mechanisms"
        if not fixture_root.is_dir():
            self.skipTest("independent mechanism fixtures have not been published")
        index = tomllib.loads((fixture_root / "index.toml").read_text())
        self.assertEqual(index["schema_version"], 1)
        self.assertTrue(index["fixtures"])
        for entry in index["fixtures"]:
            with self.subTest(case=entry["case_name"]):
                manifest_path = fixture_root / entry["manifest"]
                self.assertEqual(EXTRACTOR.digest(manifest_path.read_bytes()), entry["manifest_sha256"])
                fixture = tomllib.loads(manifest_path.read_text())
                self.assertEqual(fixture["input_kind"], "authored_synthetic")
                case_root = manifest_path.parent
                capture_record = fixture["producer_capture"]
                capture_bytes = (case_root / capture_record["path"]).read_bytes()
                self.assertEqual(EXTRACTOR.digest(capture_bytes), capture_record["sha256"])
                expected_record = fixture["expected"]
                expected_bytes = (case_root / expected_record["path"]).read_bytes()
                self.assertEqual(EXTRACTOR.digest(expected_bytes), expected_record["sha256"])
                self.assertEqual(len(fixture["captures"]), 2)
                for raw_record in fixture["captures"]:
                    raw_bytes = (case_root / raw_record["path"]).read_bytes()
                    self.assertEqual(EXTRACTOR.digest(raw_bytes), raw_record["sha256"])
                    expected = EXTRACTOR.extract(raw_bytes, capture_bytes,
                                                 input_kind=fixture["input_kind"])
                    self.assertEqual(EXTRACTOR.toml_bytes(expected), expected_bytes)
                    self.assertEqual(EXTRACTOR.declarations(expected), fixture["observables"])
                    self.assertEqual(raw_record["normalized_sha256"], expected_record["sha256"])


if __name__ == "__main__":
    unittest.main()
