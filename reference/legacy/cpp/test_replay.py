"""Fast offline checks; no C++ compiler, Docker or simulator is started."""
from copy import deepcopy
import json
from pathlib import Path
import tempfile
import tomllib
import unittest

import capture_replay as replay


class ReplayTests(unittest.TestCase):
    def test_tape_is_one_finite_uniform(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "tape.txt"
            for text, expected in [("0.25\n", 0.25), (" 0.75\n", 0.75)]:
                path.write_text(text)
                self.assertEqual(replay.tape_value(path), expected)
            for text in ("", "0.25 0.75", "nan", "inf", "-0.1", "1", "0.25\0", "0 " * 100):
                with self.subTest(text=text):
                    path.write_text(text)
                    with self.assertRaises(ValueError):
                        replay.tape_value(path)

    def test_patch_preserves_newline_style_and_requires_one_anchor(self):
        for newline in ("\n", "\r\n"):
            self.assertEqual(replay.replace_lines("a" + newline + "b", "a\nb", "c\nd"), "c" + newline + "d")
        for text in ("missing", "a\nba\nb"):
            with self.assertRaises(ValueError):
                replay.replace_lines(text, "a\nb", "c\nd")

    @staticmethod
    def rows(value=0.25):
        rows = [
            {"record_kind": "bud_event_begin", "event_index": 1, "time": 1, "axis_id": 1, "parent_axis_id": 0},
            {"record_kind": "uniform_draw", "draw_index": 1, "value": value},
            {"record_kind": "bernoulli_draw", "p": 0.5, "uniform_float": value, "result": int(value < 0.5)},
            {"record_kind": "bud_event_end", "event_index": 1, "time": 1, "axis_id": 1, "parent_axis_id": 0},
            {"record_kind": "configuration", "horizon": 1, "topology_simplification": 0, "geometry_simplification": 0},
            {"record_kind": "uniform_tape_complete", "provided": 1, "consumed": 1, "bernoulli_count": 1},
            {"record_kind": "oracle_complete", "horizon": 1, "axis_count": 0, "geometry_count": 0},
        ]
        return [{"schema_version": 1, **row} for row in rows]

    def test_matching_complete_draws_and_law(self):
        for value in (0.25, 0.75):
            replay.validate_rows(self.rows(value), 1, value)

    def test_incomplete_or_misattributed_consumption_is_rejected(self):
        mutations = [
            lambda rows: rows.pop(1), lambda rows: rows.pop(2), lambda rows: rows.pop(5),
            lambda rows: rows[1].update(value=0.75), lambda rows: rows[2].update(p=0.25),
            lambda rows: rows[2].update(result=0), lambda rows: rows[5].update(consumed=0),
            lambda rows: rows.insert(2, deepcopy(rows[1])), lambda rows: rows.reverse(),
            lambda rows: rows[3].update(event_index=2),
        ]
        for mutation in mutations:
            rows = self.rows()
            mutation(rows)
            with self.subTest(mutation=mutation):
                with self.assertRaises(ValueError):
                    replay.validate_rows(rows, 1, 0.25)

    def test_retained_cpp_capture_chain(self):
        repo = Path(__file__).resolve().parents[3]
        fixture = repo / "test/fixtures/deterministic_replay"
        index = tomllib.loads((fixture / "index.toml").read_text())
        self.assertEqual(index["expected_data_origin"], "native_cpp_uniform_replay_source")
        self.assertEqual([case["id"] for case in index["cases"]], ["u025", "u075"])
        self.assertEqual(replay.legacy.digest((fixture / index["input"]["path"]).read_bytes()), index["input"]["sha256"])
        for name in ("producer", "replay_header", "historical_producer", "historical_header"):
            artifact = index["provenance"][name]
            self.assertEqual(replay.legacy.digest((repo / artifact["path"]).read_bytes()), artifact["sha256"])
        for case in index["cases"]:
            with self.subTest(case=case["id"]):
                for name in ("tape", "raw", "capture_manifest", "expected"):
                    artifact = case[name]
                    self.assertEqual(replay.legacy.digest((fixture / artifact["path"]).read_bytes()), artifact["sha256"])
                expected = tomllib.loads((fixture / case["expected"]["path"]).read_text())
                capture = json.loads((fixture / case["capture_manifest"]["path"]).read_text())
                rows = [json.loads(line) for line in (fixture / case["raw"]["path"]).read_text().splitlines()]
                value = replay.tape_value(fixture / case["tape"]["path"])
                replay.validate_rows(rows, case["stage"], value)
                for key, index_key in (("raw_sha256", "raw"), ("capture_manifest_sha256", "capture_manifest"), ("uniform_tape_sha256", "tape")):
                    self.assertEqual(expected["provenance"][key], case[index_key]["sha256"])
                self.assertEqual(expected["provenance"]["input_sha256"], index["input"]["sha256"])
                self.assertEqual(capture["raw_sha256"], case["raw"]["sha256"])
                self.assertEqual(capture["parameter_sha256"], index["input"]["sha256"])
                self.assertEqual(capture["uniform_tape_sha256"], case["tape"]["sha256"])
                for key in ("source_tree_sha256", "instrumented_source_tree_sha256", "build_manifest_sha256", "binary_sha256", "image_sha256"):
                    self.assertEqual(capture[key], index["provenance"][key])
                self.assertEqual((capture["process_exitcode"], capture["termsignal"], capture["harness_exitcode"]), (1, 0, 0))
                law = next(row for row in rows if row["record_kind"] == "bernoulli_draw")
                event = next(row for row in rows if row["record_kind"] == "bud_event_end")
                for key in ("p", "uniform_float", "result"):
                    self.assertEqual(expected["uniform"][key], law[key])
                self.assertEqual(expected["uniform"]["value"], value)
                for key in ("event_index", "time", "death_after_growth", "realized_before", "realized_after", "end_unit_after_growth", "next_time"):
                    self.assertEqual(expected["event"][key], event[key])
                self.assertEqual(expected["event"]["survived"], event["death_after_growth"] == 0)
                self.assertEqual(expected["event"]["bud_died"], event["death_after_growth"] == 1)
                self.assertEqual(expected["event"]["realized"], event["realized_after"] > event["realized_before"])
                self.assertEqual(expected["final"]["axis_count"], rows[-1]["axis_count"])
                self.assertEqual(expected["final"]["geometry_count"], rows[-1]["geometry_count"])
                axes = [row for row in rows if row["record_kind"] == "axis_snapshot"]
                for key in ("realized_count", "test_count", "growth_unit_count"):
                    self.assertEqual(expected["final"][key], sum(axis[key] for axis in axes))


if __name__ == "__main__":
    unittest.main()
