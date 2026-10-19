"""Hermetic provenance guard tests; these do not compile or execute C++."""
import importlib.util
import json
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest


MODULE_PATH = Path(__file__).resolve().parents[1] / "cpp/capture_mechanisms.py"
SPEC = importlib.util.spec_from_file_location("cpp_capture", MODULE_PATH)
capture = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(capture)


class CaptureProvenanceGuards(unittest.TestCase):
    def complete_empty_scene(self):
        return [
            {"schema_version": 1, "record_kind": "configuration", "topology_simplification": 0, "geometry_simplification": 0, "horizon": 1},
            {"schema_version": 1, "record_kind": "oracle_complete", "axis_count": 0, "geometry_count": 0, "horizon": 1},
        ]

    def test_build_refuses_to_write_inside_the_source_tree(self):
        with tempfile.TemporaryDirectory() as folder:
            source = Path(folder)
            target = source / "accidental-build"
            with self.assertRaisesRegex(ValueError, "outside the read-only"):
                capture.build(SimpleNamespace(source_root=source, build_root=target))
            self.assertFalse(target.exists())

    def test_observer_refuses_an_unreviewed_source_revision(self):
        with tempfile.TemporaryDirectory() as folder:
            source = Path(folder) / "source"
            target = Path(folder) / "build"
            source.mkdir()
            target.mkdir()
            original = b"unreviewed source must remain untouched\n"
            (source / "gaspp.cpp").write_bytes(original)
            with self.assertRaisesRegex(ValueError, "unreviewed historical"):
                capture.instrument(source, target)
            self.assertEqual((source / "gaspp.cpp").read_bytes(), original)
            self.assertEqual(list(target.iterdir()), [])

    def test_main_test_observation_stays_before_mortality_tail_tests(self):
        original = "CycleAMAP *c = setupNewCycle(); //ajout cycle ,entrenoeud , test\n\nbudDeath=testBudDeath(c);"
        observed = capture.observe_growth(original)
        before = observed.index("const int oracle_tests_before_setup=")
        setup = observed.index("CycleAMAP *c = setupNewCycle();")
        snapshot = observed.index("main_growth_unit_test_index_zero_based=")
        mortality = observed.index("budDeath=testBudDeath(c);")
        self.assertLess(before, setup)
        self.assertLess(setup, snapshot)
        self.assertLess(snapshot, mortality)
        self.assertIn("main_test_created?theBranc->getTestIndexWithinGu():-1", observed)

    def test_main_test_observation_rejects_an_ambiguous_anchor(self):
        anchor = "CycleAMAP *c = setupNewCycle(); //ajout cycle ,entrenoeud , test"
        with self.assertRaisesRegex(ValueError, "not unique"):
            capture.observe_growth(anchor + "\n" + anchor)

    def test_capture_refuses_a_modified_binary_before_starting_docker(self):
        with tempfile.TemporaryDirectory() as folder:
            build = Path(folder) / "build"
            output = Path(folder) / "captures"
            build.mkdir()
            (build / "gaspp-oracle").write_bytes(b"modified binary")
            (build / "build-manifest.json").write_text(json.dumps({
                "schema_version": 1,
                "binary_sha256": capture.digest(b"reviewed binary"),
            }))
            with self.assertRaisesRegex(ValueError, "modified oracle build"):
                capture.capture(SimpleNamespace(build_root=build, output_root=output))
            self.assertFalse(output.exists())

    def test_completion_requires_matching_counts_and_unsimplified_configuration(self):
        rows = self.complete_empty_scene()
        capture.validate_capture_rows(rows, 1, False)
        rows[-1]["axis_count"] = 1
        with self.assertRaisesRegex(ValueError, "row counts"):
            capture.validate_capture_rows(rows, 1, False)
        rows[-1]["axis_count"] = 0
        rows[0]["topology_simplification"] = 3
        with self.assertRaisesRegex(ValueError, "disable legacy simplification"):
            capture.validate_capture_rows(rows, 1, False)

    def test_completion_does_not_hide_an_unfinished_bud_dispatch(self):
        rows = self.complete_empty_scene()
        rows.insert(0, {"schema_version": 1, "record_kind": "bud_event_begin", "event_index": 1, "time": 0.5, "axis_id": 1, "parent_axis_id": 0})
        with self.assertRaisesRegex(ValueError, "no completed growth or pruning"):
            capture.validate_capture_rows(rows, 1, False)


if __name__ == "__main__":
    unittest.main()
