"""Offline first-initialization checkpoint guards; no model or compiler runs."""
from pathlib import Path
import json
import shutil
import tempfile
import tomllib
import unittest

import capture_short_profile_replay as replay


def validate_reference_tree(repo, fixture):
    def require(condition, message):
        if not condition:
            raise ValueError(message)

    digest = lambda path: replay.legacy.digest(path.read_bytes())
    index = tomllib.loads((fixture / "index.toml").read_text())
    require(index["kind"] == "short_profile_initialization_reference", "reference kind")
    require(index["expected_data_origin"] == "native_cpp_initialization_prefix_source", "reference oracle")
    require(index["profile_completed"] is False and index["event_count"] == 0 and index["stage_reached"] == 0, "false plant completion")
    profiles = [case["profile"] for case in index["cases"]]
    require(profiles in (["rauh"], ["rauh", "merisier"]), "profile order")
    require(index["case_count"] == len(profiles), "case count")
    for key in ("producer", "replay_header", "helper_producer", "historical_producer", "historical_header"):
        artifact = index["provenance"][key]
        require(digest(repo / artifact["path"]) == artifact["sha256"], "tool hash")
    for case in index["cases"]:
        for key in ("input", "tape", "raw", "capture_manifest", "expected", "record_raw", "record_capture_manifest", "record_values"):
            artifact = case[key]
            require(digest(fixture / artifact["path"]) == artifact["sha256"], "artifact hash")
        require(case["input"]["sha256"] == replay.INPUT_SHA256[case["profile"]], "authentic input identity")
        require((fixture / case["record_raw"]["path"]).read_bytes() == (fixture / case["raw"]["path"]).read_bytes(), "record/replay byte equality")
        expected = tomllib.loads((fixture / case["expected"]["path"]).read_text())
        raw = [json.loads(line) for line in (fixture / case["raw"]["path"]).read_text().splitlines()]
        context = replay.tape_row(fixture / case["tape"]["path"])
        require(replay.record_value(fixture / case["record_values"]["path"]) == context["value"], "prescribed shared value")
        replay.validate_prefix_rows(raw, context["value"], context)
        projection = {key: value for key, value in raw[-1].items() if key not in ("schema_version", "record_kind")}
        projection["uniform_value"] = raw[3]["value"]
        require(expected["checkpoint"] == projection, "actual checkpoint projection")
        require(expected["provenance"]["expected_data_origin"] == index["expected_data_origin"], "expected origin")
        for key, artifact in (("input_sha256", "input"), ("uniform_tape_sha256", "tape"), ("raw_sha256", "raw"), ("capture_manifest_sha256", "capture_manifest"), ("record_raw_sha256", "record_raw"), ("record_capture_manifest_sha256", "record_capture_manifest"), ("record_values_sha256", "record_values")):
            require(expected["provenance"][key] == case[artifact]["sha256"], "expected artifact binding")
        for operation, artifact, raw_artifact in (("record", "record_capture_manifest", "record_raw"), ("replay", "capture_manifest", "raw")):
            capture = json.loads((fixture / case[artifact]["path"]).read_text())
            require(capture["operation"] == operation and capture["profile"] == case["profile"], "capture identity")
            require((capture["process_exitcode"], capture["termsignal"], capture["harness_exitcode"]) == (87, 0, 0), "checkpoint process status")
            require(capture["prefix_validated"] and capture["checkpoint_reached"] and capture["profile_completed"] is False and capture["event_count"] == 0 and capture["stage_reached"] == 0, "prefix/plant status distinction")
            require(capture["parameter_sha256"] == case["input"]["sha256"] and capture["uniform_tape_sha256"] == case["tape"]["sha256"] and capture["raw_sha256"] == case[raw_artifact]["sha256"], "capture artifact binding")
            for key in ("source_tree_sha256", "instrumented_source_tree_sha256", "build_manifest_sha256", "binary_sha256", "image_sha256"):
                require(capture[key] == index["provenance"][key], "source/build identity")
            for field, tool in (("producer_sha256", "producer"), ("replay_header_sha256", "replay_header"), ("helper_producer_sha256", "helper_producer"), ("historical_producer_sha256", "historical_producer"), ("historical_header_sha256", "historical_header")):
                require(capture[field] == index["provenance"][tool]["sha256"], "capture tool identity")
            if operation == "record":
                require(capture["prescribed_values_sha256"] == case["record_values"]["sha256"], "prescribed value hash")


def context_row():
    return dict(event_index=0, axis_id=1, time=0., gu_index_zero_based=-1, cycle_index_zero_based=-1, test_cursor_zero_based=-1, role_code=4, law_code=3, n=-1., p=1., d=0, trial_index=1, value=.25)


def rows():
    context = dict(phase="initial_nondifferentiation", event_index=0, axis_id=1, time=0, gu_index_zero_based=-1, cycle_index_zero_based=-1, test_cursor_zero_based=-1, role_code=4, reference_age=0)
    law = dict(law_code=3, n=-1, p=1, d=0)
    records = [
        ("initialization_context", dict(topology_simplification=0, geometry_simplification=0, growth_unit_available=False)),
        ("negative_binomial_begin", dict(**law, success_parameter=1)),
        ("initialization_draw_request", dict(**law, trial_index=1)),
        ("initialization_draw", dict(**law, trial_index=1, draw_index=1, value=.25)),
        ("negative_binomial_threshold", dict(uniform_float=.25)),
        ("negative_binomial_end", dict(**law, success_parameter=1, result=0, uniform_float=.25)),
        ("initialization_checkpoint", dict(**law, trial_index=1, result=0, uniform_count=1, profile_completed=False, stage_reached=0, event_count=0)),
    ]
    return [{"schema_version": 1, "record_kind": kind, **context, **fields} for kind, fields in records]


class ShortProfileReplayTests(unittest.TestCase):
    def test_prescribed_value_and_one_initial_context_row(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "input.txt"
            path.write_text(".25\n")
            self.assertEqual(replay.record_value(path), .25)
            for value in ("", ".25 .75", "nan", "-1", "1", ".25\0"):
                path.write_text(value)
                with self.subTest(value=value), self.assertRaises(ValueError):
                    replay.record_value(path)
            line = " ".join(str(context_row()[key]) for key in replay.COLUMNS)
            path.write_text("# initialization\n" + line + "\n")
            self.assertEqual(replay.tape_row(path), context_row())
            for value in ("", line + "\n" + line, line + " extra", line.replace("0 1 0.0", "1 1 0.0", 1), line.replace("4 3 -1.0", "4 2 -1.0", 1)):
                path.write_text(value)
                with self.subTest(value=value), self.assertRaises(ValueError):
                    replay.tape_row(path)

    def test_deliberate_checkpoint_is_not_a_completed_plant(self):
        self.assertEqual(replay.validate_prefix_rows(rows(), .25), context_row())
        self.assertEqual(replay.validate_prefix_rows(rows(), .25, context_row()), context_row())
        self.assertFalse(rows()[-1]["profile_completed"])
        self.assertEqual(rows()[-1]["event_count"], 0)

    def test_wrong_scope_missing_draw_or_false_completion_is_rejected(self):
        for position, key, value in ((0, "time", 1), (0, "growth_unit_available", True), (1, "n", 1), (3, "value", .75), (4, "uniform_float", .75), (5, "success_parameter", 2), (5, "result", 1), (6, "uniform_count", 0), (6, "profile_completed", True), (6, "event_count", 1), (6, "stage_reached", 1)):
            changed = rows()
            changed[position][key] = value
            with self.subTest(position=position, key=key), self.assertRaises(ValueError):
                replay.validate_prefix_rows(changed, .25)
        with self.assertRaises(ValueError):
            replay.validate_prefix_rows(rows()[:-1], .25)
        with self.assertRaises(ValueError):
            replay.validate_prefix_rows(rows() + [{"schema_version": 1, "record_kind": "oracle_complete"}], .25)
        wrong = context_row()
        wrong["axis_id"] = 2
        with self.assertRaises(ValueError):
            replay.validate_prefix_rows(rows(), .25, wrong)

    def test_checkpoint_follows_original_assignment_before_coercion(self):
        source = "\tthis->noDifferentiationGu= binodec(plant,\n\t\tparameter(axis));\n\tif (this->noDifferentiationGu == 0) this->noDifferentiationGu=1;"
        observed = replay.observe_initialization(source)
        self.assertLess(observed.index("oracle_short_init_context"), observed.index("this->noDifferentiationGu= binodec"))
        self.assertLess(observed.index("oracle_short_initialization_checkpoint"), observed.index("if (this->noDifferentiationGu == 0)"))
        self.assertIn("this->noDifferentiationGu= binodec(plant,\n\t\tparameter(axis));", observed)
        with self.assertRaises(ValueError):
            replay.observe_initialization(source + source)

    def test_authentic_retained_prefix_and_strict_replay_chain(self):
        repo = Path(__file__).resolve().parents[3]
        validate_reference_tree(repo, repo / "test/fixtures/short_profile_replay")

    def test_missing_rebound_or_falsely_completed_reference_is_rejected(self):
        repo = Path(__file__).resolve().parents[3]
        original = repo / "test/fixtures/short_profile_replay"
        for mutation in ("missing", "input", "wrong_uniform", "false_completion", "wrong_binding"):
            with self.subTest(mutation=mutation), tempfile.TemporaryDirectory() as temporary:
                fixture = Path(temporary) / "fixture"
                shutil.copytree(original, fixture)
                if mutation == "missing":
                    (fixture / "rauh_initialization/record.jsonl").unlink()
                elif mutation == "input":
                    path = fixture / "rauh_initialization/input.fpa"
                    path.write_bytes(path.read_bytes() + b"\n")
                else:
                    path = fixture / "rauh_initialization/expected.toml"
                    before = replay.legacy.digest(path.read_bytes())
                    text = path.read_text()
                    if mutation == "wrong_uniform":
                        text = text.replace("uniform_value = 0.25", "uniform_value = 0.75")
                    elif mutation == "false_completion":
                        text = text.replace("profile_completed = false", "profile_completed = true")
                    else:
                        raw_hash = replay.legacy.digest((fixture / "rauh_initialization/raw.jsonl").read_bytes())
                        text = text.replace(raw_hash, "0" * 64)
                    path.write_text(text)
                    after = replay.legacy.digest(path.read_bytes())
                    index = fixture / "index.toml"
                    index.write_text(index.read_text().replace(before, after))
                with self.assertRaises((ValueError, OSError)):
                    validate_reference_tree(repo, fixture)


if __name__ == "__main__":
    unittest.main()
