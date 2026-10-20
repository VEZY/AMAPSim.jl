"""Fast offline mixed-replay guards; no Docker, compiler or model execution."""
from copy import deepcopy
import json
from pathlib import Path
import shutil
import tempfile
import tomllib
import unittest

import capture_mixed_replay as replay


def validate_reference_tree(repo, fixture):
    """Validate the retained byte chain and source-only context derivation."""
    def require(condition, message):
        if not condition:
            raise ValueError(message)

    digest = lambda path: replay.legacy.digest(path.read_bytes())
    index = tomllib.loads((fixture / "index.toml").read_text())
    require(index["expected_data_origin"] == "native_cpp_mixed_replay_source", "oracle identity")
    require(index["provenance"]["source_tree_sha256"] == replay.SOURCE_TREE_SHA256, "source identity")
    require([case["id"] for case in index["cases"]] == ["all_survive", "parent_child_die", "cycle_tail_child_dies"], "case identities")
    require(digest(fixture / index["input"]["path"]) == index["input"]["sha256"], "input hash")
    for name in ("producer", "replay_header", "helper_producer", "historical_producer", "historical_header"):
        artifact = index["provenance"][name]
        require(digest(repo / artifact["path"]) == artifact["sha256"], "tool hash")
    for case in index["cases"]:
        for name in ("tape", "raw", "capture_manifest", "expected"):
            artifact = case[name]
            require(digest(fixture / artifact["path"]) == artifact["sha256"], "artifact hash")
        expected = tomllib.loads((fixture / case["expected"]["path"]).read_text())
        capture = json.loads((fixture / case["capture_manifest"]["path"]).read_text())
        raw = [json.loads(line) for line in (fixture / case["raw"]["path"]).read_text().splitlines()]
        planned = replay.tape_rows(fixture / case["tape"]["path"])
        replay.validate_rows(raw, case["stage"], planned)
        require(expected["provenance"]["expected_data_origin"] == index["expected_data_origin"], "expected origin")
        for key, artifact in (("raw_sha256", "raw"), ("capture_manifest_sha256", "capture_manifest"), ("uniform_tape_sha256", "tape")):
            require(expected["provenance"][key] == case[artifact]["sha256"], "expected hash binding")
        require(expected["provenance"]["input_sha256"] == index["input"]["sha256"], "expected input binding")
        for key, wanted in (("raw_sha256", case["raw"]["sha256"]), ("uniform_tape_sha256", case["tape"]["sha256"]), ("parameter_sha256", index["input"]["sha256"])):
            require(capture[key] == wanted, "capture hash binding")
        for key in ("source_tree_sha256", "instrumented_source_tree_sha256", "build_manifest_sha256", "binary_sha256", "image_sha256"):
            require(capture[key] == index["provenance"][key], "capture engine identity")
        for key, table in (("producer_sha256", "producer"), ("replay_header_sha256", "replay_header"), ("helper_producer_sha256", "helper_producer"), ("historical_producer_sha256", "historical_producer"), ("historical_header_sha256", "historical_header")):
            require(capture[key] == index["provenance"][table]["sha256"], "capture tool identity")
        require((capture["process_exitcode"], capture["termsignal"], capture["harness_exitcode"]) == (1, 0, 0), "source status")
        require(capture["schedule"] == planned and capture["stage"] == case["stage"] and capture["seed"] == case["seed"], "capture run context")
        plain = lambda row: {key: value for key, value in row.items() if key not in ("schema_version", "record_kind")}
        selected = lambda kind: [row for row in raw if row["record_kind"] == kind]
        draws = selected("mixed_draw")
        outcomes = [row for row in raw if row["record_kind"] in ("mixed_trial", "mixed_bernoulli")]
        require(expected["draws"] == [{**plain(draw), "uniform_float": outcome["uniform_float"], "result": outcome["result"]} for draw, outcome in zip(draws, outcomes)], "source context/result derivation")
        require(expected["binomials"] == [plain(row) for row in selected("mixed_binomial")], "source binomial derivation")
        require(expected["uniform"] == plain(selected("mixed_tape_complete")[0]), "source completion derivation")
        events = selected("bud_event_end")
        require(expected["events"] == [{**plain(row), "survived": row["death_after_growth"] == 0, "bud_died": row["death_after_growth"] == 1, "realized": row["realized_after"] > row["realized_before"]} for row in events], "source event derivation")
        axes = selected("axis_snapshot")
        require(expected["axes"] == [plain(row) for row in axes], "source axis derivation")
        by_axis = {row["axis_id"]: row for row in axes}
        branches = selected("branch_created")
        require(expected["branches"] == [{**plain(row), "nature": by_axis[row["axis_id"]]["nature"], "physiological_age_initial": by_axis[row["axis_id"]]["physiological_age_initial"]} for row in branches], "source attachment derivation")
        require(expected["event_count"] == len(events) and expected["branch_count"] == len(branches), "source row counts")
        require(expected["final"] == {"axis_count": raw[-1]["axis_count"], "geometry_count": raw[-1]["geometry_count"], **{key: sum(row[key] for row in axes) for key in ("realized_count", "test_count", "growth_unit_count")}}, "source final counts")
        require(len([event for event in events if event["axis_id"] == 2]) >= 2, "growing child not observed twice")
        if case["id"] == "cycle_tail_child_dies":
            require(any(draw["role_code"] == 3 for draw in draws), "tail mortality not observed")
            require(branches[0]["bearer_axis_test_index_zero_based"] == 0 and branches[0]["bearer_axis_test_count"] == 2, "tail bearer regression missing")


def schedule():
    prefix = dict(event_index=1, axis_id=1, time=.5, gu_index_zero_based=0, cycle_index_zero_based=0, p=.5, d=0)
    return [
        {**prefix, "test_cursor_zero_based": -1, "role_code": 1, "law_code": 1, "n": 2., "trial_index": 1, "value": .25},
        {**prefix, "test_cursor_zero_based": -1, "role_code": 1, "law_code": 1, "n": 2., "trial_index": 2, "value": .25},
        {**prefix, "test_cursor_zero_based": 0, "role_code": 2, "law_code": 2, "n": 1., "trial_index": 1, "value": .25},
    ]


def rows():
    planned = schedule()
    context = {key: planned[0][key] for key in ("event_index", "axis_id", "time", "gu_index_zero_based", "cycle_index_zero_based", "test_cursor_zero_based", "role_code")}
    result = [
        {"record_kind": "bud_event_begin", "event_index": 1, "axis_id": 1, "time": .5, "parent_axis_id": 0},
        {"record_kind": "mixed_binomial_begin", **context, "n": 2, "p": .5, "d": 0},
    ]
    for index, draw in enumerate(planned, 1):
        request = {key: value for key, value in draw.items() if key != "value"}
        outcome = {key: value for key, value in draw.items() if key not in ("n", "d", "value")}
        result += [
            {"record_kind": "mixed_draw_request", **request},
            {"record_kind": "mixed_draw", **draw, "draw_index": index},
            {"record_kind": "mixed_trial" if draw["law_code"] == 1 else "mixed_bernoulli", **outcome, "uniform_float": draw["value"], "result": int(draw["value"] < .5)},
        ]
        if index == 2:
            result.append({"record_kind": "mixed_binomial", **context, "n": 2, "rounded_n": 2, "p": .5, "d": 0, "trial_count": 2, "success_count": 2, "result": 2})
    result += [
        {"record_kind": "bud_event_end", "event_index": 1, "axis_id": 1, "time": .5, "parent_axis_id": 0},
        {"record_kind": "configuration", "horizon": 2, "topology_simplification": 0, "geometry_simplification": 0},
        {"record_kind": "mixed_tape_complete", "provided": 3, "consumed": 3, "binomial_count": 1, "bernoulli_count": 1},
        {"record_kind": "oracle_complete", "horizon": 2, "axis_count": 0, "geometry_count": 0},
    ]
    return [{"schema_version": 1, **row} for row in result]


class MixedReplayTests(unittest.TestCase):
    def test_thirteen_column_schedule_and_strict_values(self):
        good = "\n".join(" ".join(str(row[key]) for key in replay.COLUMNS) for row in schedule())
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "tape.txt"
            path.write_text("# contextual tape\n" + good + "\n")
            self.assertEqual(replay.tape_rows(path), schedule())
            for text in ("", good + "\0", good + "\n0 " * 1000, good.replace("0.25", "nan", 1), good.replace("0.25", "1", 1), good.replace("1 1 0.5", "0 1 0.5", 1), "1 1 .5", good.replace("1 1 2.0", "1 2 2.0", 1)):
                with self.subTest(text=text[:60]):
                    path.write_text(text)
                    with self.assertRaises(ValueError):
                        replay.tape_rows(path)

    def test_complete_source_context_and_mixed_laws(self):
        replay.validate_rows(rows(), 2, schedule())

    def test_first_wrong_context_law_or_completion_is_rejected(self):
        for field in replay.COLUMNS:
            changed = rows()
            draw = next(row for row in changed if row["record_kind"] == "mixed_draw")
            draw[field] += 1
            with self.subTest(field=field), self.assertRaises(ValueError):
                replay.validate_rows(changed, 2, schedule())
        for kind, field, value in (("mixed_draw_request", "axis_id", 2), ("mixed_trial", "result", 0), ("mixed_binomial", "result", 1), ("mixed_binomial", "event_index", 2), ("mixed_tape_complete", "consumed", 2), ("mixed_tape_complete", "bernoulli_count", 0)):
            changed = rows()
            next(row for row in changed if row["record_kind"] == kind)[field] = value
            with self.subTest(kind=kind, field=field), self.assertRaises(ValueError):
                replay.validate_rows(changed, 2, schedule())
        for kind in ("mixed_draw", "mixed_trial", "mixed_binomial", "mixed_tape_complete"):
            changed = rows()
            changed.remove(next(row for row in changed if row["record_kind"] == kind))
            with self.subTest(missing=kind), self.assertRaises(ValueError):
                replay.validate_rows(changed, 2, schedule())
        changed = rows()
        request = next(row for row in changed if row["record_kind"] == "mixed_draw_request")
        changed.remove(request)
        changed.insert(0, request)
        with self.assertRaises(ValueError):
            replay.validate_rows(changed, 2, schedule())
        with self.assertRaises(ValueError):
            replay.validate_rows(rows(), 2, schedule() + [deepcopy(schedule()[-1])])

    def test_source_survival_observers_distinguish_main_and_tail(self):
        line = "theBud->death = (char)(1-bernouilli(theBranc->getPlant(), pbvie));"
        for newline in ("\n", "\r\n"):
            text = newline + "\t" + line + newline + "\t\t\t\t" + line
            observed = replay.observe_survival(text)
            self.assertIn("oracle_mixed_set_context(2,theBranc);" + newline + "\t" + line, observed)
            self.assertIn("oracle_mixed_set_context(3,theBranc);" + newline + "\t\t\t\t" + line, observed)
            with self.assertRaises(ValueError):
                replay.observe_survival(text + text)

    def test_retained_cpp_contexts_results_and_attachments(self):
        repo = Path(__file__).resolve().parents[3]
        validate_reference_tree(repo, repo / "test/fixtures/mixed_replay")

    def test_missing_corrupt_or_rebound_reference_is_rejected(self):
        repo = Path(__file__).resolve().parents[3]
        original = repo / "test/fixtures/mixed_replay"
        for mutation in ("missing", "corrupt", "context", "rebound_expected", "wrong_attachment", "wrong_draw_context"):
            with self.subTest(mutation=mutation), tempfile.TemporaryDirectory() as temporary:
                fixture = Path(temporary) / "fixture"
                shutil.copytree(original, fixture)
                if mutation == "missing":
                    (fixture / "all_survive/capture-manifest.json").unlink()
                elif mutation == "corrupt":
                    path = fixture / "all_survive/raw.jsonl"
                    path.write_bytes(path.read_bytes() + b"\n")
                elif mutation == "context":
                    path = fixture / "index.toml"
                    path.write_text(path.read_text().replace(replay.SOURCE_TREE_SHA256, "0" * 64))
                else:
                    path = fixture / "all_survive/expected.toml"
                    before = replay.legacy.digest(path.read_bytes())
                    text = path.read_text()
                    if mutation == "rebound_expected":
                        raw_hash = replay.legacy.digest((fixture / "all_survive/raw.jsonl").read_bytes())
                        text = text.replace(raw_hash, "0" * 64)
                    elif mutation == "wrong_attachment":
                        text = text.replace("bearer_axis_test_index_zero_based = 0", "bearer_axis_test_index_zero_based = 1")
                    else:
                        text = text.replace("test_cursor_zero_based = -1", "test_cursor_zero_based = 0")
                    path.write_text(text)
                    after = replay.legacy.digest(path.read_bytes())
                    index = fixture / "index.toml"
                    index.write_text(index.read_text().replace(before, after))
                with self.assertRaises((ValueError, OSError)):
                    validate_reference_tree(repo, fixture)


if __name__ == "__main__":
    unittest.main()
