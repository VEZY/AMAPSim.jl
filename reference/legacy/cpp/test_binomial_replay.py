"""Offline binomial replay guards; no compiler, Docker or simulator."""
from copy import deepcopy
import json
from pathlib import Path
import shutil
import tempfile
import tomllib
import unittest

import capture_binomial_replay as replay


def validate_reference_tree(repo, fixture):
    """Check retained byte bindings and derive every expected row from C++ only."""
    def require(condition, message):
        if not condition:
            raise ValueError(message)

    digest = lambda path: replay.legacy.digest(path.read_bytes())
    index = tomllib.loads((fixture / "index.toml").read_text())
    require(index["expected_data_origin"] == "native_cpp_binomial_replay_source", "wrong oracle")
    require(index["provenance"]["source_tree_sha256"] == replay.SOURCE_TREE_SHA256, "wrong source context")
    require([case["id"] for case in index["cases"]] == ["success0", "success1", "success2"], "wrong cases")
    require(digest(fixture / index["input"]["path"]) == index["input"]["sha256"], "input hash")
    for name in ("producer", "replay_header", "helper_producer", "historical_producer", "historical_header"):
        artifact = index["provenance"][name]
        require(digest(repo / artifact["path"]) == artifact["sha256"], "producer or header hash")
    for case in index["cases"]:
        for name in ("tape", "raw", "capture_manifest", "expected"):
            artifact = case[name]
            require(digest(fixture / artifact["path"]) == artifact["sha256"], "case artifact hash")
        expected = tomllib.loads((fixture / case["expected"]["path"]).read_text())
        capture = json.loads((fixture / case["capture_manifest"]["path"]).read_text())
        rows = [json.loads(line) for line in (fixture / case["raw"]["path"]).read_text().splitlines()]
        values = replay.tape_values(fixture / case["tape"]["path"])
        replay.validate_rows(rows, case["stage"], values)
        require(expected["provenance"]["expected_data_origin"] == index["expected_data_origin"], "expected origin")
        for key, artifact in (("raw_sha256", "raw"), ("capture_manifest_sha256", "capture_manifest"), ("uniform_tape_sha256", "tape")):
            require(expected["provenance"][key] == case[artifact]["sha256"], "expected byte binding")
        require(expected["provenance"]["input_sha256"] == index["input"]["sha256"], "expected input binding")
        for key, wanted in (("raw_sha256", case["raw"]["sha256"]), ("uniform_tape_sha256", case["tape"]["sha256"]), ("parameter_sha256", index["input"]["sha256"])):
            require(capture[key] == wanted, "capture byte binding")
        for key in ("source_tree_sha256", "instrumented_source_tree_sha256", "build_manifest_sha256", "binary_sha256", "image_sha256"):
            require(capture[key] == index["provenance"][key], "capture source context")
        for key, table in (("producer_sha256", "producer"), ("replay_header_sha256", "replay_header"), ("helper_producer_sha256", "helper_producer"), ("historical_producer_sha256", "historical_producer"), ("historical_header_sha256", "historical_header")):
            require(capture[key] == index["provenance"][table]["sha256"], "capture tool context")
        require((capture["process_exitcode"], capture["termsignal"], capture["harness_exitcode"]) == (1, 0, 0), "capture status")
        require(capture["uniform_values"] == values and capture["stage"] == case["stage"] and capture["seed"] == case["seed"], "capture run context")
        plain = lambda row: {key: value for key, value in row.items() if key not in ("schema_version", "record_kind")}
        law = next(row for row in rows if row["record_kind"] == "positive_binomial_draw")
        require(expected["binomial"] == plain(law), "raw binomial derivation")
        finish = next(row for row in rows if row["record_kind"] == "uniform_tape_complete")
        require(expected["uniform"] == plain(finish), "raw completion derivation")
        trials = [row for row in rows if row["record_kind"] == "binomial_trial"]
        require(expected["trials"] == [{**plain(row), "value": value} for row, value in zip(trials, values)], "raw trial derivation")
        events = [row for row in rows if row["record_kind"] == "bud_event_end"]
        require(expected["events"] == [{**plain(row), "survived": row["death_after_growth"] == 0, "bud_died": row["death_after_growth"] == 1, "realized": row["realized_after"] > row["realized_before"]} for row in events], "raw event derivation")
        axes = {row["axis_id"]: row for row in rows if row["record_kind"] == "axis_snapshot"}
        branches = [row for row in rows if row["record_kind"] == "branch_created"]
        require(expected["branches"] == [{**plain(row), "nature": axes[row["axis_id"]]["nature"], "physiological_age_initial": axes[row["axis_id"]]["physiological_age_initial"]} for row in branches], "raw attachment derivation")
        require(expected["branch_count"] == len(branches) and expected["event_count"] == len(events), "raw row count")
        require(expected["final"] == {"axis_count": rows[-1]["axis_count"], "geometry_count": rows[-1]["geometry_count"], **{key: sum(axis[key] for axis in axes.values()) for key in ("realized_count", "test_count", "growth_unit_count")}}, "raw final count derivation")


class BinomialReplayTests(unittest.TestCase):
    def test_exactly_two_finite_uniforms(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "uniforms.txt"
            for text, expected in [(".25\n.25\n", [.25, .25]), (".25 .75\n", [.25, .75]), (".75 .75", [.75, .75])]:
                path.write_text(text)
                self.assertEqual(replay.tape_values(path), expected)
            for text in ("", ".25", ".25 .75 .25", "nan .25", ".25 inf", "-.1 .25", ".25 1", ".25\0 .75", "0 " * 200):
                with self.subTest(text=text):
                    path.write_text(text)
                    with self.assertRaises(ValueError):
                        replay.tape_values(path)

    @staticmethod
    def rows(values):
        results = [int(value < .5) for value in values]
        rows = [
            {"record_kind": "bud_event_begin", "event_index": 1, "time": .5, "axis_id": 1, "parent_axis_id": 0},
            {"record_kind": "positive_binomial_begin", "n": 2, "p": .5, "d": 0},
        ]
        for index, (value, result) in enumerate(zip(values, results), 1):
            rows += [
                {"record_kind": "uniform_draw", "draw_index": index, "value": value},
                {"record_kind": "binomial_trial", "trial_index": index, "p": .5, "uniform_float": value, "result": result},
            ]
        rows += [
            {"record_kind": "positive_binomial_draw", "n": 2, "rounded_n": 2, "p": .5, "d": 0, "trial_count": 2, "success_count": sum(results), "result": sum(results)},
            {"record_kind": "bud_event_end", "event_index": 1, "time": .5, "axis_id": 1, "parent_axis_id": 0},
            {"record_kind": "configuration", "horizon": 1, "topology_simplification": 0, "geometry_simplification": 0},
            {"record_kind": "uniform_tape_complete", "provided": 2, "consumed": 2, "binomial_count": 1, "trial_count": 2},
            {"record_kind": "oracle_complete", "horizon": 1, "axis_count": 0, "geometry_count": 0},
        ]
        return [{"schema_version": 1, **row} for row in rows]

    def test_three_complete_positive_binomials(self):
        for values in ([.25, .25], [.25, .75], [.75, .75]):
            replay.validate_rows(self.rows(values), 1, values)

    def test_incomplete_or_wrong_law_is_rejected(self):
        mutations = [
            lambda rows: rows.pop(1), lambda rows: rows.pop(2), lambda rows: rows.pop(5),
            lambda rows: rows.pop(6), lambda rows: rows.pop(9),
            lambda rows: rows[1].update(n=3), lambda rows: rows[1].update(d=1),
            lambda rows: rows[2].update(draw_index=2), lambda rows: rows[3].update(p=.25),
            lambda rows: rows[3].update(result=0), lambda rows: rows[5].update(trial_index=1),
            lambda rows: rows[6].update(success_count=1), lambda rows: rows[6].update(rounded_n=3),
            lambda rows: rows[9].update(consumed=1), lambda rows: rows[9].update(binomial_count=2),
            lambda rows: rows.insert(6, deepcopy(rows[6])), lambda rows: rows.reverse(),
            lambda rows: rows[7].update(event_index=2),
        ]
        for mutation in mutations:
            rows = self.rows([.25, .25])
            mutation(rows)
            with self.subTest(mutation=mutation):
                with self.assertRaises(ValueError):
                    replay.validate_rows(rows, 1, [.25, .25])

    def test_observer_patch_requires_exact_anchors_and_keeps_original_return(self):
        text = "if (t>=p)\n\t\treturn(0);\n\telse\n\t\treturn(1);\nif (n>=0)\n\t{\n}\n\treturn (t+d);\n}"
        for newline in ("\n", "\r\n"):
            original = text.replace("\n", newline)
            observed = replay.observe_binomial(original)
            self.assertIn("oracle_binomial_begin(n,p,d)", observed)
            self.assertIn("oracle_binomial_end(n,p,d,t,t+d)", observed)
            self.assertIn("\treturn (t+d);" + newline + "}", observed)
            with self.assertRaises(ValueError):
                replay.observe_binomial(original + original)

    def test_retained_cpp_raw_derivation_and_byte_bindings(self):
        repo = Path(__file__).resolve().parents[3]
        validate_reference_tree(repo, repo / "test/fixtures/binomial_replay")

    def test_missing_corrupt_or_wrong_context_reference_is_rejected(self):
        repo = Path(__file__).resolve().parents[3]
        original = repo / "test/fixtures/binomial_replay"
        for mutation in ("missing", "corrupt", "context", "rebound_expected", "wrong_attachment"):
            with self.subTest(mutation=mutation), tempfile.TemporaryDirectory() as temporary:
                fixture = Path(temporary) / "fixture"
                shutil.copytree(original, fixture)
                if mutation == "missing":
                    (fixture / "success1/capture-manifest.json").unlink()
                elif mutation == "corrupt":
                    raw = fixture / "success1/raw.jsonl"
                    raw.write_bytes(raw.read_bytes() + b"\n")
                elif mutation == "context":
                    index = fixture / "index.toml"
                    index.write_text(index.read_text().replace(replay.SOURCE_TREE_SHA256, "0" * 64))
                else:
                    path = fixture / "success1/expected.toml"
                    before = replay.legacy.digest(path.read_bytes())
                    if mutation == "rebound_expected":
                        raw_sha = replay.legacy.digest((fixture / "success1/raw.jsonl").read_bytes())
                        path.write_text(path.read_text().replace(raw_sha, "0" * 64))
                    else:
                        path.write_text(path.read_text().replace("bearer_axis_test_index_zero_based = 0", "bearer_axis_test_index_zero_based = 1"))
                    after = replay.legacy.digest(path.read_bytes())
                    index = fixture / "index.toml"
                    index.write_text(index.read_text().replace(before, after))
                with self.assertRaises((ValueError, OSError)):
                    validate_reference_tree(repo, fixture)


if __name__ == "__main__":
    unittest.main()
