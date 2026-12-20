from __future__ import annotations

import importlib.util
import hashlib
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from contextlib import ExitStack, redirect_stdout
from unittest.mock import patch


DOCKER_DIR = Path(__file__).resolve().parents[1] / "docker"


def load_module(name: str, filename: str):
    spec = importlib.util.spec_from_file_location(name, DOCKER_DIR / filename)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Cannot load {filename}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


run_case = load_module("amapsim_reference_run_case", "run_case.py")
compare_runs = load_module("amapsim_reference_compare_runs", "compare_runs.py")
canonicalize_mtg = load_module(
    "amapsim_reference_canonicalize_mtg",
    "canonicalize_mtg.py",
)
summarize_mtg = load_module("amapsim_reference_summarize_mtg", "summarize_mtg.py")
summarize_opf = load_module("amapsim_reference_summarize_opf", "summarize_opf.py")
compare_structures = load_module(
    "amapsim_reference_compare_structures",
    "compare_structures.py",
)
compare_meshes = load_module(
    "amapsim_reference_compare_meshes",
    "compare_meshes.py",
)


VALID_CASE = """
case_name = "synthetic_age10_seed2"
source_bundle = "samples/synthetic"
fpa = "synthetic.fpa"
age = 10
seed = 2
output_modes = ["linetree", "opf", "mtg"]
output_prefix = "synthetic_reference"
bundle_files = ["synthetic.fpa", "symbol.smb"]
"""


class CaseValidationTests(unittest.TestCase):
    def write_case(self, root: Path, text: str) -> Path:
        path = root / "case.toml"
        path.write_text(text, encoding="utf-8")
        return path

    def test_valid_case_is_loaded(self):
        with tempfile.TemporaryDirectory() as directory:
            case = run_case.load_case(self.write_case(Path(directory), VALID_CASE))
        self.assertEqual(case["case_name"], "synthetic_age10_seed2")
        self.assertEqual(case["output_modes"], ["linetree", "opf", "mtg"])

    def test_path_escape_is_rejected(self):
        invalid = VALID_CASE.replace('fpa = "synthetic.fpa"', 'fpa = "../synthetic.fpa"')
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(run_case.HarnessError, "normalized relative path"):
                run_case.load_case(self.write_case(Path(directory), invalid))

    def test_duplicate_output_mode_is_rejected(self):
        invalid = VALID_CASE.replace(
            'output_modes = ["linetree", "opf", "mtg"]',
            'output_modes = ["mtg", "mtg"]',
        )
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(run_case.HarnessError, "must not contain duplicates"):
                run_case.load_case(self.write_case(Path(directory), invalid))

    def test_negative_seed_is_rejected(self):
        invalid = VALID_CASE.replace("seed = 2", "seed = -1")
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(run_case.HarnessError, "seed must be non-negative"):
                run_case.load_case(self.write_case(Path(directory), invalid))

    def test_simplification_levels_are_optional_strict_integers(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            unchanged = run_case.load_case(self.write_case(root, VALID_CASE))
            self.assertNotIn("topology_simplification", unchanged)
            self.assertNotIn("geometry_simplification", unchanged)
            for field in run_case.SIMPLIFICATION_FLAGS:
                for level in range(4):
                    with self.subTest(field=field, level=level):
                        loaded = run_case.load_case(self.write_case(root, VALID_CASE + f"{field} = {level}\n"))
                        self.assertEqual(loaded[field], level)
                for invalid in ("true", "false", "0.0", "3.0", "-1", "4", '"0"', "nan"):
                    with self.subTest(field=field, invalid=invalid):
                        with self.assertRaisesRegex(run_case.HarnessError, "integer from 0 to 3"):
                            run_case.load_case(self.write_case(root, VALID_CASE + f"{field} = {invalid}\n"))

    def test_unknown_case_keys_and_simplification_typo_are_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            for key in ("topology_simplfication", "geometry_simplfication", "unknown_option"):
                with self.subTest(key=key):
                    with self.assertRaisesRegex(run_case.HarnessError, f"unknown case fields: {key}"):
                        run_case.load_case(self.write_case(Path(directory), VALID_CASE + f"{key} = 0\n"))


class RunnerCommandTests(unittest.TestCase):
    def test_absent_simplification_preserves_exact_legacy_command(self):
        case = {"age": 10, "seed": 2, "output_modes": ["linetree", "opf", "mtg"]}
        self.assertEqual(run_case.build_command(case, Path("/work/case/example.fpa"), Path("/outputs/raw/tree")), [
            "/amapstudio/ext/linux64/gaspp", "/work/case/example.fpa", "10", "2",
            "-g", "-gl", "-a", "-o/outputs/raw/tree",
        ])
        case.update(topology_simplification=0, geometry_simplification=3)
        command = run_case.build_command(case, Path("/work/case/example.fpa"), Path("/outputs/raw/tree"))
        self.assertEqual(command[-3:], ["-S0", "-s3", "-o/outputs/raw/tree"])
        self.assertEqual(command[:-3], [
            "/amapstudio/ext/linux64/gaspp", "/work/case/example.fpa", "10", "2", "-g", "-gl", "-a",
        ])
        del case["topology_simplification"]
        self.assertEqual(run_case.build_command(case, Path("a.fpa"), Path("tree"))[-2:], ["-s3", "-otree"])
        del case["geometry_simplification"]
        case["topology_simplification"] = 2
        self.assertEqual(run_case.build_command(case, Path("a.fpa"), Path("tree"))[-2:], ["-S2", "-otree"])

    def test_capture_manifest_records_executed_producer_and_optional_flags(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            case_path, output, runtime = root / "case.toml", root / "output", root / "runtime"
            output.mkdir()
            runtime.mkdir()
            (runtime / "gaspp").write_bytes(b"test executable placeholder; never executed")
            case_path.write_text(VALID_CASE + "topology_simplification = 0\ngeometry_simplification = 0\n", encoding="utf-8")
            with ExitStack() as stack:
                stack.enter_context(patch.object(sys, "argv", ["run_case.py", str(case_path), str(output)]))
                stack.enter_context(patch.object(run_case, "RUNTIME_ROOT", runtime))
                stack.enter_context(patch.object(run_case, "stage_case", return_value=[]))
                stack.enter_context(patch.object(Path, "mkdir")) # Suppress the container-only /work/home.
                stack.enter_context(patch.object(run_case, "inspect_binaries", return_value={"missing_libraries": []}))
                for name, value in (("package_inventory", []), ("read_os_release", {}), ("security_runtime", {})):
                    stack.enter_context(patch.object(run_case, name, return_value=value))
                stack.enter_context(patch.object(run_case, "run_text", return_value={"stdout": "", "stderr": "", "exit_status": 0}))
                process = stack.enter_context(patch.object(run_case.subprocess, "run", return_value=subprocess.CompletedProcess([], 0)))
                stack.enter_context(patch.object(run_case, "validate_outputs", return_value={"all_passed": True, "modes": {}}))
                stack.enter_context(redirect_stdout(io.StringIO()))
                self.assertEqual(run_case.main(), 0)
            manifest = json.loads((output / "manifest.json").read_text(encoding="utf-8"))
            expected_hash = hashlib.sha256(Path(run_case.__file__).read_bytes()).hexdigest()
            self.assertEqual(manifest["harness"], {"producer_filename": "run_case.py", "producer_sha256": expected_hash})
            self.assertEqual(manifest["case"]["topology_simplification"], 0)
            self.assertEqual(manifest["case"]["geometry_simplification"], 0)
            self.assertEqual(manifest["execution"]["command_argv"][-3:-1], ["-S0", "-s0"])
            self.assertEqual(process.call_args.args[0], manifest["execution"]["command_argv"])

    def test_wrapper_mounts_current_producer_readonly_without_changing_runtime_security(self):
        # Exercise the shell argument construction with a local Docker stub.
        # No Docker daemon, image, proprietary runtime, or simulation is used.
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            tools, parent = root / "fake tools", root / "private inputs"
            tools.mkdir()
            runtime = parent / "AMAPSTUDIO" / "ext" / "linux64"
            runtime.mkdir(parents=True)
            gaspp = runtime / "gaspp"
            gaspp.write_bytes(b"not executed")
            gaspp.chmod(0o755)
            (parent / "AMAPSTUDIO-source" / "jeeb" / "trunk" / "samples" / "amapsim").mkdir(parents=True)
            log = root / "docker-arguments.jsonl"
            stub = tools / "docker"
            stub.write_text('''#!/usr/bin/env python3
import json, os, sys
args = sys.argv[1:]
with open(os.environ["AMAPSIM_FAKE_DOCKER_LOG"], "a") as stream:
    stream.write(json.dumps(args) + "\\n")
if args[:2] == ["image", "inspect"]:
    if "Architecture" in args[2]: print("amd64")
    elif "RepoDigests" in args[2]: print("[]")
    else: print("sha256:" + "a" * 64)
elif args[0] == "version": print("{}")
elif args[0] != "run": sys.exit(99)
''', encoding="utf-8")
            stub.chmod(0o755)
            case = root / "case.toml"
            case.write_text(VALID_CASE, encoding="utf-8")
            wrapper = DOCKER_DIR / "run_case.sh"
            environment = os.environ.copy()
            environment.update({
                "PATH": str(tools) + os.pathsep + environment.get("PATH", os.defpath),
                "AMAPSTUDIO_ROOT": str(parent), "AMAPSIM_FAKE_DOCKER_LOG": str(log),
                "AMAPSIM_REFERENCE_IMAGE": "sha256:" + "a" * 64,
            })
            result = subprocess.run(["bash", str(wrapper), str(case), str(root / "output space"), "1"],
                                    env=environment, capture_output=True, text=True, timeout=10)
            self.assertEqual(result.returncode, 0, result.stderr)
            calls = [json.loads(line) for line in log.read_text(encoding="utf-8").splitlines()]
            runs = [call for call in calls if call[0] == "run"]
            self.assertEqual(len(runs), 1)
            command = runs[0]
            producer = (DOCKER_DIR / "run_case.py").resolve()
            self.assertIn(f"type=bind,src={producer},dst=/opt/amapsim-reference/run_case.py,readonly", command)
            for flag in ("--platform=linux/amd64", "--network=none", "--read-only", "--cap-drop=ALL",
                         "--security-opt=no-new-privileges", "--pids-limit=256", f"--user={os.getuid()}:{os.getgid()}"):
                self.assertIn(flag, command)
            self.assertIn("/tmp:rw,noexec,nosuid,nodev,size=64m,mode=1777", command)
            self.assertIn("/work:rw,noexec,nosuid,nodev,size=512m,mode=1777", command)
            self.assertEqual(command[-3:], [environment["AMAPSIM_REFERENCE_IMAGE"], "/case.toml", "/outputs"])
            self.assertFalse(any(call[0] == "build" for call in calls))


class OutputValidationTests(unittest.TestCase):
    def test_supported_outputs_are_validated(self):
        with tempfile.TemporaryDirectory() as directory:
            raw = Path(directory)
            (raw / "plant.lig").write_bytes(b"lig")
            (raw / "plant.brc").write_bytes(b"brc")
            (raw / "plant.inf").write_text(
                "File : plant\nAge : 10\nRandom_seed : 2\n",
                encoding="latin-1",
            )
            (raw / "plant.opf").write_text("<?xml version='1.0'?><opf></opf>\n", encoding="utf-8")
            (raw / "plant.mtg").write_text(
                "#timestamp\nCODE: FORM-A\nCLASSES:\n",
                encoding="latin-1",
            )
            validation = run_case.validate_outputs(raw, ["linetree", "opf", "mtg"])
        self.assertTrue(validation["all_passed"])

    def test_missing_companion_fails_linetree_validation(self):
        with tempfile.TemporaryDirectory() as directory:
            raw = Path(directory)
            (raw / "plant.lig").write_bytes(b"lig")
            validation = run_case.validate_outputs(raw, ["linetree"])
        self.assertFalse(validation["all_passed"])


class ComparisonTests(unittest.TestCase):
    def test_future_capture_manifest_schema_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "manifest.json").write_text(
                json.dumps({"schema_version": 2}),
                encoding="utf-8",
            )
            with self.assertRaisesRegex(compare_runs.ComparisonError, "unsupported"):
                compare_runs.load_manifest(root)

    def test_timestamp_only_mtg_difference_is_identified_without_rewriting(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            left = root / "left.mtg"
            right = root / "right.mtg"
            content = b"CODE: FORM-A\nCLASSES:\n"
            left.write_bytes(b"#Tue Aug  4 08:03:27 2026\n" + content)
            right.write_bytes(b"#Tue Aug  4 08:03:50 2026\n" + content)
            before = (left.read_bytes(), right.read_bytes())
            diagnostic = compare_runs.difference_diagnostic(left, right)
            after = (left.read_bytes(), right.read_bytes())

        self.assertEqual(diagnostic["differing_line_numbers"], [1])
        self.assertTrue(diagnostic["content_after_timestamp"]["identical"])
        self.assertEqual(before, after)

    def test_manifest_output_map_uses_relative_paths(self):
        manifest = {
            "raw_outputs": [
                {"path": "raw/a.mtg", "sha256": "abc", "size_bytes": 3},
                {"path": "raw/a.opf", "sha256": "def", "size_bytes": 4},
            ]
        }
        self.assertEqual(sorted(compare_runs.output_map(manifest)), ["raw/a.mtg", "raw/a.opf"])


class CanonicalMtgTests(unittest.TestCase):
    def raw_mtg(self, timestamp: bytes, newline: bytes = b"\n") -> bytes:
        return (
            b"#"
            + timestamp
            + newline
            + b"CODE:\tFORM-A"
            + newline
            + b"CLASSES:"
            + newline
        )

    def test_timestamp_pattern_matches_run_comparison_contract(self):
        self.assertEqual(
            canonicalize_mtg.MTG_TIMESTAMP.pattern,
            compare_runs.MTG_TIMESTAMP.pattern,
        )

    def test_canonical_file_removes_only_timestamp_and_records_hashes(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "raw.mtg"
            output = root / "canonical.mtg"
            manifest = root / "canonicalization.json"
            raw = self.raw_mtg(b"Tue Aug  4 08:03:27 2026")
            source.write_bytes(raw)
            expected = b"CODE:\tFORM-A\nCLASSES:\n"

            record = canonicalize_mtg.canonicalize_file(source, output, manifest)

            self.assertEqual(source.read_bytes(), raw)
            self.assertEqual(output.read_bytes(), expected)
            self.assertEqual(record, json.loads(manifest.read_text(encoding="utf-8")))
            self.assertEqual(record["normalization_version"], 1)
            self.assertEqual(record["source"]["sha256"], canonicalize_mtg.sha256_bytes(raw))
            self.assertEqual(
                record["canonical"]["sha256"],
                canonicalize_mtg.sha256_bytes(expected),
            )
            self.assertEqual(
                record["excluded_fields"],
                [
                    {
                        "field": "MTG generation timestamp",
                        "line_number": 1,
                        "source_value": "#Tue Aug  4 08:03:27 2026",
                    }
                ],
            )

    def test_crlf_content_after_timestamp_is_preserved_byte_for_byte(self):
        raw = self.raw_mtg(b"Tue Aug  4 08:03:27 2026", b"\r\n")
        canonical, _ = canonicalize_mtg.canonicalize_bytes(raw)
        self.assertEqual(canonical, b"CODE:\tFORM-A\r\nCLASSES:\r\n")

    def test_conversion_is_repeatable(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "raw.mtg"
            output = root / "canonical.mtg"
            manifest = root / "canonicalization.json"
            source.write_bytes(self.raw_mtg(b"Tue Aug  4 08:03:27 2026"))

            canonicalize_mtg.canonicalize_file(source, output, manifest)
            first = (output.read_bytes(), manifest.read_bytes())
            canonicalize_mtg.canonicalize_file(source, output, manifest)
            second = (output.read_bytes(), manifest.read_bytes())

        self.assertEqual(first, second)

    def test_invalid_timestamp_fails_without_publishing_outputs(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "raw.mtg"
            output = root / "canonical.mtg"
            manifest = root / "canonicalization.json"
            source.write_bytes(b"#timestamp\nCODE:\tFORM-A\n")

            with self.assertRaisesRegex(
                canonicalize_mtg.CanonicalizationError,
                "documented generation timestamp",
            ):
                canonicalize_mtg.canonicalize_file(source, output, manifest)

            self.assertFalse(output.exists())
            self.assertFalse(manifest.exists())

    def test_raw_input_cannot_be_an_output(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "raw.mtg"
            manifest = root / "canonicalization.json"
            raw = self.raw_mtg(b"Tue Aug  4 08:03:27 2026")
            source.write_bytes(raw)

            with self.assertRaisesRegex(
                canonicalize_mtg.CanonicalizationError,
                "must not overwrite",
            ):
                canonicalize_mtg.canonicalize_file(source, source, manifest)

            self.assertEqual(source.read_bytes(), raw)
            self.assertFalse(manifest.exists())


class LegacyMtgSummaryTests(unittest.TestCase):
    def legacy_mtg(self, timestamp: str) -> bytes:
        return (
            f"#{timestamp}\n\n"
            "#file /work/case/example.fpa\n"
            "#age 12\n"
            "#seed 7\n\n"
            "CODE:\tFORM-A\n\n"
            "MTG:\n\n"
            "ENTITY-CODE\t\tXX\tYY\tZZ\tDia\tSTEP\tDEATH\n"
            "/P1\n"
            "^/B1\t\t0\t0\t0\t2\t\t0\n"
            "^/U1\t\t\t\t\t\t4\t\n"
            "^/Z1\n"
            "^/E1\t\t0\t0\t1.5\t2\t\t\n"
            "^<E2\t\t1\t-2\t3.5\t1.5\t\t\n"
        ).encode("latin-1")

    def legacy_mtg_with_branch(self, timestamp: str) -> bytes:
        return self.legacy_mtg(timestamp) + (
            "\t+B2\t0\t0\t3.5\t1.0\t\t1\n"
            "\t^/U1\t\t\t\t\t5\t\n"
            "\t^/Z1\n"
            "\t^/E1\t0\t0\t4.5\t1.0\t\t\n"
        ).encode("latin-1")

    def legacy_mtg_with_sibling_branches(self, timestamp: str) -> bytes:
        return self.legacy_mtg_with_branch(timestamp) + (
            "\t+B3\t0\t0\t3.5\t0.9\t\t1\n"
            "\t^/U1\t\t\t\t\t6\t\n"
            "\t^/Z1\n"
            "\t^/E1\t0\t0\t4.4\t0.9\t\t\n"
        ).encode("latin-1")

    def legacy_opf_with_partial_axis_ages(self) -> str:
        return """<?xml version="1.0"?>
<opf version="2.0" src="test">
  <topology id="1" class="plant" scale="1">
    <branch id="2" class="branches" scale="2">
      <decomp id="3" class="GU" scale="3"><phyAge>1</phyAge></decomp>
      <follow id="4" class="GU" scale="3"><phyAge>2</phyAge></follow>
      <branch id="5" class="branches" scale="2">
        <decomp id="6" class="GU" scale="3"><phyAge>61</phyAge></decomp>
      </branch>
    </branch>
    <branch id="7" class="inflo" scale="2" />
  </topology>
</opf>
"""

    def test_summary_captures_common_botanical_and_geometry_metrics(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "legacy.mtg"
            path.write_bytes(self.legacy_mtg("Tue Aug  4 08:03:27 2026"))
            before = path.read_bytes()
            summary = summarize_mtg.summarize_mtg(path)
            after = path.read_bytes()

        self.assertEqual(
            summary["legacy_run"],
            {"parameter_file": "example.fpa", "age": 12, "seed": 7},
        )
        self.assertEqual(
            summary["structure"]["symbol_counts"],
            {"B": 1, "E": 2, "P": 1, "U": 1, "Z": 1},
        )
        self.assertEqual(summary["structure"]["axis_death_counts"], {"0": 1})
        self.assertEqual(summary["structure"]["growth_unit_step"]["minimum"], 4)
        self.assertEqual(summary["schema_version"], 5)
        self.assertEqual(
            summary["structure"]["physiological_age_capture"]["status"],
            "not available",
        )
        self.assertEqual(
            summary["structure"]["branch_type_capture"]["status"],
            "not available",
        )
        self.assertEqual(summary["structure"]["bearer_ranks"], [])
        self.assertEqual(
            summary["structure"]["branching_orders"],
            [
                {
                    "branching_order": 0,
                    "symbol_counts": {"B": 1, "E": 2, "U": 1, "Z": 1},
                    "axis_death_counts": {"0": 1},
                }
            ],
        )
        self.assertEqual(
            summary["structure"]["geometry"]["ranges"]["ZZ"],
            {"minimum": 1.5, "maximum": 3.5},
        )
        self.assertEqual(
            summary["structure"]["geometry"]["primary_axis_internodes"],
            [
                {
                    "axis_internode_index": 1,
                    "XX": 0,
                    "YY": 0,
                    "ZZ": 1.5,
                    "Dia": 2,
                },
                {
                    "axis_internode_index": 2,
                    "XX": 1,
                    "YY": -2,
                    "ZZ": 3.5,
                    "Dia": 1.5,
                },
            ],
        )
        self.assertEqual(
            summary["structure"]["geometry"]["axis_internodes"],
            [
                {
                    "axis_path": [],
                    "branching_order": 0,
                    "legacy_axis_index": 1,
                    "internodes": summary["structure"]["geometry"][
                        "primary_axis_internodes"
                    ],
                }
            ],
        )
        self.assertEqual(before, after)

    def test_companion_opf_adds_only_directly_observed_axis_physiological_ages(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            mtg = root / "legacy.mtg"
            opf = root / "legacy.opf"
            mtg.write_bytes(
                self.legacy_mtg_with_sibling_branches(
                    "Tue Aug  4 08:03:27 2026"
                )
            )
            opf.write_text(
                self.legacy_opf_with_partial_axis_ages(),
                encoding="utf-8",
            )
            before = (mtg.read_bytes(), opf.read_bytes())
            summary = summarize_mtg.summarize_mtg(mtg, opf)
            after = (mtg.read_bytes(), opf.read_bytes())

        self.assertEqual(
            summary["structure"]["physiological_ages"],
            [
                {"physiological_age": 1, "axis_count": 1},
                {"physiological_age": 61, "axis_count": 1},
            ],
        )
        self.assertEqual(
            summary["structure"]["physiological_age_capture"],
            {
                "status": "partial",
                "observed_axis_count": 2,
                "unobserved_axis_count": 1,
                "value_definition": (
                    "first own growth-unit phyAge in each scale-2 OPF branch; "
                    "nested branches are excluded"
                ),
            },
        )
        self.assertEqual(summary["companion_opf"]["filename"], "legacy.opf")
        self.assertEqual(before, after)

    def test_companion_opf_age_scope_is_validated_against_mtg_axis_count(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            mtg = root / "legacy.mtg"
            opf = root / "legacy.opf"
            mtg.write_bytes(self.legacy_mtg("Tue Aug  4 08:03:27 2026"))
            opf.write_text(
                self.legacy_opf_with_partial_axis_ages(),
                encoding="utf-8",
            )
            with self.assertRaisesRegex(
                summarize_mtg.SummaryError,
                "more physiological-age-bearing",
            ):
                summarize_mtg.summarize_mtg(mtg, opf)

            mtg.write_bytes(
                self.legacy_mtg_with_sibling_branches(
                    "Tue Aug  4 08:03:27 2026"
                )
            )
            opf.write_text(
                self.legacy_opf_with_partial_axis_ages().replace(
                    "<phyAge>1</phyAge>",
                    "<phyAge></phyAge>",
                ),
                encoding="utf-8",
            )
            with self.assertRaisesRegex(
                summarize_mtg.SummaryError,
                "must not be empty",
            ):
                summarize_mtg.summarize_mtg(mtg, opf)

            opf.write_text(
                self.legacy_opf_with_partial_axis_ages().replace(
                    '<topology id="1" class="plant" scale="1">',
                    '<topology id="1" class="plant" scale="1" '
                    'parameter_file="other.fpa">',
                ),
                encoding="utf-8",
            )
            with self.assertRaisesRegex(
                summarize_mtg.SummaryError,
                "parameter_file does not match",
            ):
                summarize_mtg.summarize_mtg(mtg, opf)

    def test_summary_stratifies_hierarchy_by_entity_code_column(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "branched.mtg"
            path.write_bytes(self.legacy_mtg_with_branch("Tue Aug  4 08:03:27 2026"))
            summary = summarize_mtg.summarize_mtg(path)

        orders = summary["structure"]["branching_orders"]
        self.assertEqual([item["branching_order"] for item in orders], [0, 1])
        self.assertEqual(
            orders[1],
            {
                "branching_order": 1,
                "symbol_counts": {"B": 1, "E": 1, "U": 1, "Z": 1},
                "axis_death_counts": {"1": 1},
            },
        )
        self.assertEqual(
            len(summary["structure"]["geometry"]["primary_axis_internodes"]),
            2,
        )
        axes = summary["structure"]["geometry"]["axis_internodes"]
        self.assertEqual([axis["axis_path"] for axis in axes], [[], [2, 1]])
        self.assertEqual(axes[1]["bearer_axis_internode_index"], 2)
        self.assertEqual(axes[1]["bearer_child_index"], 1)
        self.assertEqual(axes[1]["internodes"][0]["axis_internode_index"], 1)
        self.assertEqual(
            summary["structure"]["bearer_ranks"],
            [{"bearer_axis_internode_index": 2, "axis_count": 1}],
        )

    def test_summary_axis_paths_use_local_child_rank_at_one_bearer(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "siblings.mtg"
            path.write_bytes(
                self.legacy_mtg_with_sibling_branches(
                    "Tue Aug  4 08:03:27 2026"
                )
            )
            summary = summarize_mtg.summarize_mtg(path)

        axes = summary["structure"]["geometry"]["axis_internodes"]
        self.assertEqual(
            [axis["axis_path"] for axis in axes],
            [[], [2, 1], [2, 2]],
        )
        self.assertEqual(
            [axis.get("bearer_child_index") for axis in axes],
            [None, 1, 2],
        )
        self.assertEqual(
            summary["structure"]["bearer_ranks"],
            [{"bearer_axis_internode_index": 2, "axis_count": 2}],
        )

    def test_structural_hash_ignores_timestamp_and_source_filename(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            left = root / "left.mtg"
            right = root / "right.mtg"
            left.write_bytes(self.legacy_mtg("Tue Aug  4 08:03:27 2026"))
            right.write_bytes(self.legacy_mtg("Tue Aug  4 08:03:50 2026"))
            left_summary = summarize_mtg.summarize_mtg(left)
            right_summary = summarize_mtg.summarize_mtg(right)

        self.assertNotEqual(left_summary["source"]["sha256"], right_summary["source"]["sha256"])
        self.assertEqual(left_summary["structural_sha256"], right_summary["structural_sha256"])

    def test_missing_expected_hierarchy_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "invalid.mtg"
            path.write_bytes(self.legacy_mtg("Tue Aug  4 08:03:27 2026").replace(b"^/Z1\n", b""))
            with self.assertRaisesRegex(summarize_mtg.SummaryError, "contains no nodes"):
                summarize_mtg.summarize_mtg(path)

    def compressed_mtg(self, omitted=("U", "Z")):
        raw = self.legacy_mtg("Tue Aug  4 08:03:27 2026").decode("latin-1")
        rows = [line for line in raw.splitlines() if not any(line.startswith(f"^/{symbol}") for symbol in omitted)]
        symbols = ["P", "B", *[symbol for symbol in ("U", "Z") if symbol not in omitted], "E"]
        classes = "CLASSES:\nSYMBOL SCALE DECOMPOSITION INDEXATION DEFINITION\n" + "".join(
            f"{symbol} {scale} LINEAR FREE EXPLICIT\n" for scale, symbol in enumerate(symbols, start=1))
        return ("\n".join(rows).replace("MTG:\n", classes + "\nDESCRIPTION:\n\nMTG:\n") + "\n").encode("latin-1")

    def test_declared_compressed_levels_have_zero_raw_rows_without_logical_gu_reconstruction(self):
        for omitted in (("U", "Z"), ("Z",)):
            with self.subTest(omitted=omitted), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "compressed.mtg"
                raw = self.compressed_mtg(omitted)
                path.write_bytes(raw)
                summary = summarize_mtg.summarize_mtg(path)
                structure = summary["structure"]
                self.assertEqual(structure["export_level_compression"]["omitted_intermediate_symbols"], list(omitted))
                self.assertEqual(structure["export_level_compression"]["count_basis"],
                                 "raw_exported_rows_no_logical_container_reconstruction")
                for symbol in omitted:
                    self.assertEqual(structure["symbol_counts"][symbol], 0)
                    self.assertEqual(structure["branching_orders"][0]["symbol_counts"][symbol], 0)
                self.assertEqual(structure["symbol_counts"]["E"], 2)
                self.assertEqual(structure["growth_unit_step"]["observed_count"], 0 if "U" in omitted else 1)
                self.assertEqual(path.read_bytes(), raw)

    def test_compression_never_permits_missing_primary_plant_axis_or_elements(self):
        raw = self.compressed_mtg()
        for symbol, changed in (
            ("P", raw.replace(b"/P1\n", b"")),
            ("B", b"\n".join(line for line in raw.split(b"\n") if not line.startswith(b"^/B"))),
            ("E", b"\n".join(line for line in raw.split(b"\n") if not line.startswith((b"^/E", b"^<E")))),
        ):
            with self.subTest(symbol=symbol), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "invalid.mtg"
                path.write_bytes(changed)
                with self.assertRaises(summarize_mtg.SummaryError):
                    summarize_mtg.summarize_mtg(path)

    def test_declared_but_empty_intermediate_level_is_not_silently_called_compressed(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "invalid.mtg"
            path.write_bytes(self.compressed_mtg().replace(b"E 3 LINEAR FREE EXPLICIT", b"E 4 LINEAR FREE EXPLICIT")
                             .replace(b"B 2 LINEAR FREE EXPLICIT\n", b"B 2 LINEAR FREE EXPLICIT\nU 3 LINEAR FREE EXPLICIT\n"))
            with self.assertRaisesRegex(summarize_mtg.SummaryError, "not explained"):
                summarize_mtg.summarize_mtg(path)

    def test_compressed_class_table_cannot_omit_present_symbols_or_duplicate_classes(self):
        for changed in (
            self.compressed_mtg(("Z",)).replace(b"U 3 LINEAR FREE EXPLICIT\n", b""),
            self.compressed_mtg().replace(b"B 2 LINEAR FREE EXPLICIT\n", b"B 2 LINEAR FREE EXPLICIT\nB 2 LINEAR FREE EXPLICIT\n"),
            self.compressed_mtg().replace(b"B 2 LINEAR FREE EXPLICIT\n", b"B 2 LINEAR FREE EXPLICIT\nZ invalid LINEAR FREE EXPLICIT\n"),
        ):
            with tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "invalid.mtg"
                path.write_bytes(changed)
                with self.assertRaises(summarize_mtg.SummaryError):
                    summarize_mtg.summarize_mtg(path)

    def test_summary_writer_never_replaces_raw_input(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "legacy.mtg"
            path.write_bytes(self.legacy_mtg("Tue Aug  4 08:03:27 2026"))
            before = path.read_bytes()
            summary = summarize_mtg.summarize_mtg(path)
            with self.assertRaisesRegex(summarize_mtg.SummaryError, "must not replace"):
                summarize_mtg.write_summary(summary, path, True, path)
            after = path.read_bytes()

        self.assertEqual(before, after)

    def test_summary_writer_never_replaces_companion_opf(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            mtg = root / "legacy.mtg"
            opf = root / "legacy.opf"
            mtg.write_bytes(self.legacy_mtg("Tue Aug  4 08:03:27 2026"))
            opf.write_text(
                '<opf version="2.0"><topology scale="1" /></opf>\n',
                encoding="utf-8",
            )
            summary = summarize_mtg.summarize_mtg(mtg, opf)
            with self.assertRaisesRegex(summarize_mtg.SummaryError, "must not replace"):
                summarize_mtg.write_summary(summary, opf, True, (mtg, opf))


class OpfMeshSummaryTests(unittest.TestCase):
    def opf(self) -> str:
        return """<?xml version="1.0"?>
<opf version="2.0" src="test">
  <MeshBDD>
    <Mesh Id="1" name="tube" enableScale="true">
      <Points>0 1 0  1 1 0  1 -1 0  0 -1 0</Points>
      <Faces><Face>0 1 2 3</Face></Faces>
    </Mesh>
  </MeshBDD>
  <MaterialBDD><Material Id="2" /></MaterialBDD>
  <ShapeBDD>
    <Shape Id="7"><Name>tube</Name><MeshIndex>1</MeshIndex><MaterialIndex>2</MaterialIndex></Shape>
  </ShapeBDD>
  <topology id="1" class="plant" scale="1">
    <geometry class="Mesh">
      <shapeIndex>7</shapeIndex>
      <mat>2 0 0 10  0 1 0 0  0 0 1 0</mat>
      <dUp>0.5</dUp><dDwn>2</dDwn>
    </geometry>
  </topology>
</opf>
"""

    def test_materialized_counts_taper_and_transform_are_summarized(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "plant.opf"
            path.write_text(self.opf(), encoding="utf-8")
            before = path.read_bytes()
            summary = summarize_opf.summarize_opf(path)
            after = path.read_bytes()

        mesh = summary["mesh_summary"]
        self.assertEqual(mesh["geometry_count"], 1)
        self.assertEqual(mesh["materialized_vertex_count"], 4)
        self.assertEqual(mesh["materialized_triangle_count"], 2)
        self.assertEqual(mesh["reference_mesh_count"], 1)
        self.assertEqual(mesh["shape_count"], 1)
        self.assertEqual(mesh["material_count"], 1)
        self.assertEqual(mesh["bounds"]["XX"], {"minimum": 10.0, "maximum": 12.0})
        self.assertEqual(mesh["bounds"]["YY"], {"minimum": -2.0, "maximum": 2.0})
        self.assertEqual(mesh["bounds"]["ZZ"], {"minimum": 0.0, "maximum": 0.0})
        self.assertEqual(before, after)

    def test_coordinate_scale_applies_to_points_and_translation(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "plant.opf"
            path.write_text(self.opf(), encoding="utf-8")
            summary = summarize_opf.summarize_opf(path, coordinate_scale=2.0)

        bounds = summary["mesh_summary"]["bounds"]
        self.assertEqual(bounds["XX"], {"minimum": 5.0, "maximum": 6.0})
        self.assertEqual(bounds["YY"], {"minimum": -1.0, "maximum": 1.0})

    def test_invalid_scale_and_unknown_shape_are_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "plant.opf"
            path.write_text(self.opf(), encoding="utf-8")
            with self.assertRaisesRegex(summarize_opf.SummaryError, "finite and positive"):
                summarize_opf.summarize_opf(path, coordinate_scale=0.0)
            path.write_text(self.opf().replace("<shapeIndex>7", "<shapeIndex>8"), encoding="utf-8")
            with self.assertRaisesRegex(summarize_opf.SummaryError, "unknown shape 8"):
                summarize_opf.summarize_opf(path)

    def test_summary_writer_never_replaces_raw_input(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "plant.opf"
            path.write_text(self.opf(), encoding="utf-8")
            summary = summarize_opf.summarize_opf(path)
            with self.assertRaisesRegex(summarize_opf.SummaryError, "must not replace"):
                summarize_opf.write_summary(summary, path, True, path)


class MeshComparisonTests(unittest.TestCase):
    def mesh_summary(self) -> dict:
        return {
            "schema_version": 1,
            "coordinate_unit": "cm",
            "geometry_count": 2,
            "materialized_vertex_count": 16,
            "materialized_triangle_count": 24,
            "bounds": {
                "XX": {"minimum": -1.0, "maximum": 2.0},
                "YY": {"minimum": -3.0, "maximum": 4.0},
                "ZZ": {"minimum": 0.0, "maximum": 8.0},
            },
        }

    def test_bounds_and_geometry_count_define_default_acceptance(self):
        legacy = self.mesh_summary()
        julia = json.loads(json.dumps(legacy))
        julia["materialized_vertex_count"] += 4
        julia["materialized_triangle_count"] += 8
        comparison = compare_meshes.compare_meshes(legacy, julia, 0.0)

        self.assertTrue(comparison["all_equal"])
        self.assertFalse(comparison["counts"]["materialized_vertex_count"]["equal"])
        self.assertFalse(comparison["counts"]["materialized_vertex_count"]["required"])

    def test_exact_discretization_is_an_explicit_stronger_gate(self):
        legacy = self.mesh_summary()
        julia = json.loads(json.dumps(legacy))
        julia["materialized_triangle_count"] += 1
        comparison = compare_meshes.compare_meshes(
            legacy,
            julia,
            0.0,
            require_exact_discretization=True,
        )

        self.assertFalse(comparison["all_equal"])
        self.assertTrue(comparison["counts"]["materialized_triangle_count"]["required"])

    def test_geometry_and_bound_mismatches_are_reported(self):
        legacy = self.mesh_summary()
        julia = json.loads(json.dumps(legacy))
        julia["geometry_count"] -= 1
        julia["bounds"]["ZZ"]["maximum"] += 0.2
        comparison = compare_meshes.compare_meshes(legacy, julia, 0.1)

        self.assertFalse(comparison["all_equal"])
        self.assertFalse(comparison["counts"]["geometry_count"]["equal"])
        self.assertFalse(comparison["bounds"]["ZZ"]["maximum"]["equal"])

    def test_mesh_tolerance_must_be_finite_and_non_negative(self):
        summary = self.mesh_summary()
        for tolerance in (-1.0, float("nan"), float("inf")):
            with self.subTest(tolerance=tolerance):
                with self.assertRaisesRegex(compare_meshes.ComparisonError, "finite"):
                    compare_meshes.compare_meshes(summary, summary, tolerance)

    def test_mesh_coordinate_units_must_match(self):
        legacy = self.mesh_summary()
        julia = json.loads(json.dumps(legacy))
        julia["coordinate_unit"] = "m"
        with self.assertRaisesRegex(compare_meshes.ComparisonError, "units differ"):
            compare_meshes.compare_meshes(legacy, julia, 0.0)

    def test_future_mesh_summary_schema_is_rejected(self):
        future = self.mesh_summary()
        future["schema_version"] = 2
        with self.assertRaisesRegex(compare_meshes.ComparisonError, "unsupported"):
            compare_meshes.compare_meshes(future, self.mesh_summary(), 0.0)
        with self.assertRaisesRegex(compare_meshes.ComparisonError, "unsupported"):
            compare_meshes.compare_meshes(self.mesh_summary(), future, 0.0)


class StructureComparisonTests(unittest.TestCase):
    def legacy_summary(self) -> dict:
        return {
            "schema_version": 1,
            "source": {"sha256": "legacy-raw"},
            "legacy_run": {"parameter_file": "example.fpa", "age": 12, "seed": 7},
            "structural_sha256": "legacy-structure",
            "structure": {
                "symbol_counts": {"P": 1, "B": 3, "U": 5, "Z": 8, "E": 13},
                "axis_death_counts": {"0": 1, "1": 1, "2": 1},
                "geometry": {
                    "complete_internode_rows": 13,
                    "incomplete_internode_rows": 0,
                    "ranges": {
                        "XX": {"minimum": -1.0, "maximum": 2.0},
                        "YY": {"minimum": -3.0, "maximum": 4.0},
                        "ZZ": {"minimum": 0.5, "maximum": 12.0},
                        "Dia": {"minimum": 0.1, "maximum": 1.5},
                    },
                },
            },
        }

    def julia_manifest(
        self,
        *,
        internodes: int = 13,
        geometry: bool = False,
        lateral_geometry: bool = False,
    ) -> dict:
        manifest = {
            "schema_version": 1,
            "generator": "AMAPSim.jl",
            "plants": [
                {
                    "plant_id": 10,
                    "plant_index": 1,
                    "random_seed": "7",
                    "summary": {
                        "axis_count": 3,
                        "active_axis_count": 1,
                        "ended_axis_count": 1,
                        "dead_axis_count": 1,
                        "pruned_axis_count": 0,
                        "other_axis_state_count": 0,
                        "growth_unit_count": 5,
                        "zone_count": 8,
                        "internode_count": internodes,
                    },
                }
            ],
        }
        if geometry:
            manifest["plants"][0]["geometry"] = {
                "complete_internode_rows": internodes,
                "incomplete_internode_rows": 0,
                "primary_axis_internodes": [
                    {
                        "axis_internode_index": 1,
                        "XX": -0.99,
                        "YY": -3.0,
                        "ZZ": 0.5,
                        "Dia": 1.5,
                    },
                    {
                        "axis_internode_index": 2,
                        "XX": 2.0,
                        "YY": 4.0,
                        "ZZ": 12.0,
                        "Dia": 0.1,
                    },
                ],
                "ranges": {
                    "XX": {"minimum": -1.02, "maximum": 2.01},
                    "YY": {"minimum": -3.0, "maximum": 4.0},
                    "ZZ": {"minimum": 0.5, "maximum": 12.0},
                    "Dia": {"minimum": 0.1, "maximum": 1.5},
                },
            }
            if lateral_geometry:
                manifest["plants"][0]["geometry"]["axis_internodes"] = (
                    self.julia_axis_geometry()
                )
        return manifest

    def projected_export_inputs(self, *, exported: bool = False) -> tuple[dict, dict]:
        legacy = self.legacy_summary()
        legacy["schema_version"] = 2
        manifest = self.julia_manifest()
        plant = manifest["plants"][0]
        summary = plant["summary"]
        summary.update(
            legacy_mtg_axis_count=3,
            legacy_mtg_developed_growth_unit_count=5,
            legacy_mtg_developed_zone_count=8,
            legacy_mtg_element_count=13,
            legacy_mtg_export_growth_unit_count=5 if exported else 0,
            legacy_mtg_export_growth_cycle_count=4 if exported else 0,
            legacy_mtg_export_zone_count=8 if exported else 0,
        )
        candidate_rows = [
            {"branching_order": 0, "axis_count": 1, "growth_unit_count": 2,
             "zone_count": 3, "element_count": 4, "active_axis_count": 1,
             "ended_axis_count": 0, "dead_axis_count": 0,
             "pruned_axis_count": 0, "other_axis_state_count": 0},
            {"branching_order": 1, "axis_count": 2, "growth_unit_count": 3,
             "zone_count": 5, "element_count": 9, "active_axis_count": 0,
             "ended_axis_count": 1, "dead_axis_count": 1,
             "pruned_axis_count": 0, "other_axis_state_count": 0},
        ]
        plant["legacy_mtg_branch_orders"] = candidate_rows
        plant["legacy_mtg_export_branch_orders"] = [
            {**row, "growth_unit_count": row["growth_unit_count"] if exported else 0,
             "zone_count": row["zone_count"] if exported else 0,
             "growth_cycle_count": (1 if index == 0 else 3) if exported else 0}
            for index, row in enumerate(candidate_rows)
        ]
        plant["legacy_mtg_observation_contract"] = {
            "element_count": "own_realized_developed_internodes",
            "growth_unit_zone_counts": "own_realized_container_candidates",
            "export_level_projection": "global_max_children_before_visibility_filter",
            "export_projection_scope": "unsimplified_topology",
        }
        plant["legacy_mtg_export_levels"] = {
            name: {"symbol": symbol, "maximum_children": 2 if exported else 1,
                   "exported": exported}
            for name, symbol in (("growth_unit", "U"), ("growth_cycle", "C"), ("zone", "Z"))
        }
        legacy["structure"]["symbol_counts"].update(
            U=5 if exported else 0, Z=8 if exported else 0,
        )
        if exported:
            legacy["structure"]["symbol_counts"]["C"] = 4
        legacy["structure"]["branching_orders"] = [
            {"branching_order": row["branching_order"],
             "symbol_counts": {"B": row["axis_count"], "U": row["growth_unit_count"],
                               "Z": row["zone_count"], "E": row["element_count"]},
             "axis_death_counts": {"0": 1} if index == 0 else {"1": 1, "2": 1}}
            for index, row in enumerate(plant["legacy_mtg_export_branch_orders"])
        ]
        return legacy, manifest

    def test_explicit_projection_selects_exported_counts_and_order_rows_together(self):
        legacy, manifest = self.projected_export_inputs()
        for state_contract in ("historical_012", "raw_only"):
            with self.subTest(axis_state_contract=state_contract):
                result = compare_structures.compare_structures(
                    legacy, manifest, axis_state_contract=state_contract,
                )
                self.assertTrue(result["all_equal"])
                values = {item["metric"]: item["julia"] for item in result["metrics"]}
                self.assertEqual(values["growth_unit_count"], 0)
                self.assertEqual(values["zone_count"], 0)
                self.assertEqual(values["branching_order.1.growth_unit_count"], 0)
                self.assertEqual(values["branching_order.1.zone_count"], 0)
                self.assertEqual(values["growth_cycle_count"], 0)
                self.assertEqual(result["growth_cycle_comparison"], "included")
                self.assertEqual(result["branching_order_growth_cycle_comparison"], "not available")
                self.assertIn("zero exported rows, not zero logical containers",
                              result["julia"]["hierarchy_count_basis"])
                self.assertEqual(result["julia"]["legacy_mtg_export_levels"],
                                 manifest["plants"][0]["legacy_mtg_export_levels"])
        # The candidate view is retained, not rewritten into the export view.
        plant = manifest["plants"][0]
        self.assertEqual(plant["summary"]["legacy_mtg_developed_growth_unit_count"], 5)
        self.assertEqual(plant["legacy_mtg_branch_orders"][1]["growth_unit_count"], 3)

    def test_projected_cycles_are_compared_globally_without_fabricating_legacy_strata(self):
        legacy, manifest = self.projected_export_inputs(exported=True)
        result = compare_structures.compare_structures(legacy, manifest, axis_state_contract="raw_only")
        self.assertTrue(result["all_equal"])
        self.assertEqual(next(item for item in result["metrics"]
                              if item["metric"] == "growth_cycle_count")["legacy"], 4)
        self.assertFalse(any(item["metric"].startswith("branching_order.")
                             and item["metric"].endswith(".growth_cycle_count")
                             for item in result["metrics"]))
        self.assertTrue(any("legacy summaries do not capture C strata" in item
                            for item in result["excluded"]))
        legacy["structure"]["symbol_counts"]["C"] = 3
        mismatch = compare_structures.compare_structures(legacy, manifest, axis_state_contract="raw_only")
        self.assertFalse(mismatch["all_equal"])
        self.assertEqual(next(item for item in mismatch["metrics"]
                              if item["metric"] == "growth_cycle_count")["difference"], 1)

    def test_projection_requires_complete_metadata_and_both_count_views(self):
        removals = [
            ("contract", lambda p: p.pop("legacy_mtg_observation_contract")),
            ("projection declaration", lambda p: p["legacy_mtg_observation_contract"].pop("export_level_projection")),
            ("scope declaration", lambda p: p["legacy_mtg_observation_contract"].pop("export_projection_scope")),
            ("level table", lambda p: p.pop("legacy_mtg_export_levels")),
            ("level entry", lambda p: p["legacy_mtg_export_levels"].pop("growth_cycle")),
            ("level field", lambda p: p["legacy_mtg_export_levels"]["zone"].pop("maximum_children")),
            ("projected orders", lambda p: p.pop("legacy_mtg_export_branch_orders")),
            ("candidate count", lambda p: p["summary"].pop("legacy_mtg_developed_growth_unit_count")),
            ("projected count", lambda p: p["summary"].pop("legacy_mtg_export_growth_cycle_count")),
            ("projected order count", lambda p: p["legacy_mtg_export_branch_orders"][0].pop("growth_cycle_count")),
        ]
        for label, remove in removals:
            with self.subTest(missing=label):
                legacy, manifest = self.projected_export_inputs()
                remove(manifest["plants"][0])
                with self.assertRaises(compare_structures.ComparisonError):
                    compare_structures.compare_structures(legacy, manifest, axis_state_contract="raw_only")

    def test_orphan_projection_metadata_cannot_silently_use_historical_counts(self):
        for field in ("legacy_mtg_export_levels", "legacy_mtg_export_branch_orders",
                      "legacy_mtg_export_growth_unit_count"):
            with self.subTest(field=field):
                legacy, projected = self.projected_export_inputs()
                manifest = self.julia_manifest()
                target = manifest["plants"][0]
                source = projected["plants"][0]
                if field in source:
                    target[field] = source[field]
                else:
                    target["summary"][field] = source["summary"][field]
                with self.assertRaisesRegex(compare_structures.ComparisonError, "explicit unsimplified"):
                    compare_structures.compare_structures(legacy, manifest)

    def test_projection_rejects_invalid_scope_level_types_and_threshold(self):
        mutations = [
            ("scope", lambda p: p["legacy_mtg_observation_contract"].update(export_projection_scope="simplified_topology")),
            ("method", lambda p: p["legacy_mtg_observation_contract"].update(export_level_projection="visible_child_maximum")),
            ("symbol", lambda p: p["legacy_mtg_export_levels"]["zone"].update(symbol="U")),
            ("boolean maximum", lambda p: p["legacy_mtg_export_levels"]["zone"].update(maximum_children=True)),
            ("negative maximum", lambda p: p["legacy_mtg_export_levels"]["zone"].update(maximum_children=-1)),
            ("floating maximum", lambda p: p["legacy_mtg_export_levels"]["zone"].update(maximum_children=1.0)),
            ("integer flag", lambda p: p["legacy_mtg_export_levels"]["zone"].update(exported=0)),
            ("wrong flag", lambda p: p["legacy_mtg_export_levels"]["zone"].update(exported=True)),
            ("extra level", lambda p: p["legacy_mtg_export_levels"].update(axis={})),
            ("negative count", lambda p: p["summary"].update(legacy_mtg_export_zone_count=-1)),
            ("boolean count", lambda p: p["summary"].update(legacy_mtg_export_zone_count=False)),
            ("positive suppressed count", lambda p: p["summary"].update(legacy_mtg_export_zone_count=1)),
        ]
        for label, mutate in mutations:
            with self.subTest(invalid=label):
                legacy, manifest = self.projected_export_inputs()
                mutate(manifest["plants"][0])
                with self.assertRaises(compare_structures.ComparisonError):
                    compare_structures.compare_structures(legacy, manifest, axis_state_contract="raw_only")

    def test_projection_validates_every_order_and_global_total_including_uncompared_cycles(self):
        for field in ("axis_count", "element_count", "growth_unit_count", "growth_cycle_count", "zone_count"):
            for value in (-1, True, 100):
                with self.subTest(field=field, value=value):
                    legacy, manifest = self.projected_export_inputs(exported=True)
                    manifest["plants"][0]["legacy_mtg_export_branch_orders"][0][field] = value
                    with self.assertRaises(compare_structures.ComparisonError):
                        compare_structures.compare_structures(legacy, manifest, axis_state_contract="raw_only")
        legacy, manifest = self.projected_export_inputs(exported=True)
        manifest["plants"][0]["legacy_mtg_export_branch_orders"][1]["branching_order"] = 0
        with self.assertRaisesRegex(compare_structures.ComparisonError, "twice"):
            compare_structures.compare_structures(legacy, manifest, axis_state_contract="raw_only")

    def test_future_structure_summary_and_manifest_schemas_are_rejected(self):
        legacy = self.legacy_summary()
        legacy["schema_version"] = max(
            compare_structures.SUPPORTED_LEGACY_SUMMARY_VERSIONS
        ) + 1
        with self.assertRaisesRegex(
            compare_structures.ComparisonError,
            "unsupported",
        ):
            compare_structures.compare_structures(legacy, self.julia_manifest())

        manifest = self.julia_manifest()
        manifest["schema_version"] = 2
        with self.assertRaisesRegex(
            compare_structures.ComparisonError,
            "schema",
        ):
            compare_structures.compare_structures(self.legacy_summary(), manifest)

    def legacy_primary_axis_geometry(self) -> dict:
        legacy = self.legacy_summary()
        legacy["structure"]["geometry"]["primary_axis_internodes"] = [
            {
                "axis_internode_index": 1,
                "XX": -1.0,
                "YY": -3.0,
                "ZZ": 0.5,
                "Dia": 1.5,
            },
            {
                "axis_internode_index": 2,
                "XX": 2.0,
                "YY": 4.0,
                "ZZ": 12.0,
                "Dia": 0.1,
            },
        ]
        return legacy

    def legacy_axis_geometry(self) -> list[dict]:
        return [
            {
                "axis_path": [],
                "branching_order": 0,
                "legacy_axis_index": 1,
                "internodes": self.legacy_primary_axis_geometry()["structure"][
                    "geometry"
                ]["primary_axis_internodes"],
            },
            {
                "axis_path": [2, 1],
                "branching_order": 1,
                "legacy_axis_index": 2,
                "bearer_axis_internode_index": 2,
                "bearer_child_index": 1,
                "internodes": [
                    {
                        "axis_internode_index": 1,
                        "XX": 2.5,
                        "YY": 4.5,
                        "ZZ": 12.5,
                        "Dia": 0.09,
                    },
                    {
                        "axis_internode_index": 2,
                        "XX": 3.0,
                        "YY": 5.0,
                        "ZZ": 13.0,
                        "Dia": 0.08,
                    },
                ],
            },
            {
                "axis_path": [2, 1, 1, 1],
                "branching_order": 2,
                "legacy_axis_index": 3,
                "bearer_axis_internode_index": 1,
                "bearer_child_index": 1,
                "internodes": [
                    {
                        "axis_internode_index": 1,
                        "XX": 3.5,
                        "YY": 5.5,
                        "ZZ": 13.5,
                        "Dia": 0.07,
                    }
                ],
            },
        ]

    def julia_axis_geometry(self) -> list[dict]:
        rows = self.legacy_axis_geometry()
        rows[1]["internodes"][0]["XX"] = 2.505
        rows[2]["internodes"][0]["ZZ"] = 13.506
        for row in rows:
            row.pop("legacy_axis_index", None)
        return rows

    def legacy_lateral_axis_geometry(self) -> dict:
        legacy = self.legacy_primary_axis_geometry()
        legacy["schema_version"] = 4
        legacy["structure"]["geometry"]["axis_internodes"] = (
            self.legacy_axis_geometry()
        )
        return legacy

    def test_equal_common_structure_passes_without_time_comparison(self):
        result = compare_structures.compare_structures(
            self.legacy_summary(),
            self.julia_manifest(),
        )

        self.assertTrue(result["all_equal"])
        self.assertEqual(result["julia"]["plant_index"], 1)
        self.assertTrue(any("development time" in item for item in result["excluded"]))

    def test_mismatch_is_reported_per_metric(self):
        result = compare_structures.compare_structures(
            self.legacy_summary(),
            self.julia_manifest(internodes=12),
        )

        self.assertFalse(result["all_equal"])
        internodes = next(
            item for item in result["metrics"] if item["metric"] == "element_count"
        )
        self.assertEqual(internodes["difference"], -1)
        self.assertFalse(internodes["equal"])

    def test_developed_counts_exclude_the_initialized_scaffold(self):
        manifest = self.julia_manifest()
        summary = manifest["plants"][0]["summary"]
        summary["growth_unit_count"] = 6
        summary["zone_count"] = 9
        summary["internode_count"] = 14
        summary["developed_growth_unit_count"] = 5
        summary["developed_zone_count"] = 8
        summary["developed_internode_count"] = 13

        result = compare_structures.compare_structures(
            self.legacy_summary(),
            manifest,
        )

        self.assertTrue(result["all_equal"])
        self.assertIn("initialized scaffold", result["julia"]["hierarchy_count_basis"])

    def test_legacy_mtg_counts_exclude_nature_two_axis_subtrees(self):
        manifest = self.julia_manifest()
        summary = manifest["plants"][0]["summary"]
        summary.update(
            {
                "axis_count": 5,
                "active_axis_count": 3,
                "ended_axis_count": 1,
                "dead_axis_count": 1,
                "growth_unit_count": 7,
                "zone_count": 10,
                "internode_count": 15,
                "developed_growth_unit_count": 7,
                "developed_zone_count": 10,
                "developed_internode_count": 15,
                "legacy_mtg_axis_count": 3,
                "legacy_mtg_active_axis_count": 1,
                "legacy_mtg_ended_axis_count": 1,
                "legacy_mtg_dead_axis_count": 1,
                "legacy_mtg_pruned_axis_count": 0,
                "legacy_mtg_other_axis_state_count": 0,
                "legacy_mtg_developed_growth_unit_count": 5,
                "legacy_mtg_developed_zone_count": 8,
                "legacy_mtg_element_count": 13,
            }
        )

        result = compare_structures.compare_structures(
            self.legacy_summary(),
            manifest,
        )

        self.assertTrue(result["all_equal"])
        self.assertIn("nature-2 axes", result["julia"]["hierarchy_count_basis"])
        self.assertIn("including unrealized internodes", result["julia"]["hierarchy_count_basis"])
        manifest["plants"][0]["legacy_mtg_observation_contract"] = {
            "element_count": "own_realized_developed_internodes",
        }
        realized_result = compare_structures.compare_structures(self.legacy_summary(), manifest)
        basis = realized_result["julia"]["hierarchy_count_basis"]
        self.assertIn("own realized developed Internodes", basis)
        self.assertIn("before global writer-level compression", basis)
        self.assertNotIn("including unrealized internodes", basis)
        self.assertEqual(realized_result["metrics"], result["metrics"])

    def test_branching_order_metrics_are_compared_when_both_inputs_supply_them(self):
        legacy = self.legacy_summary()
        legacy["schema_version"] = 2
        legacy["structure"]["branching_orders"] = [
            {
                "branching_order": 0,
                "symbol_counts": {"B": 1, "U": 2, "Z": 3, "E": 4},
                "axis_death_counts": {"0": 1},
            },
            {
                "branching_order": 1,
                "symbol_counts": {"B": 2, "U": 3, "Z": 5, "E": 9},
                "axis_death_counts": {"1": 1, "2": 1},
            },
        ]
        manifest = self.julia_manifest()
        manifest["plants"][0]["legacy_mtg_branch_orders"] = [
            {
                "branching_order": 0,
                "axis_count": 1,
                "active_axis_count": 1,
                "ended_axis_count": 0,
                "dead_axis_count": 0,
                "pruned_axis_count": 0,
                "other_axis_state_count": 0,
                "growth_unit_count": 2,
                "zone_count": 3,
                "element_count": 4,
            },
            {
                "branching_order": 1,
                "axis_count": 2,
                "active_axis_count": 0,
                "ended_axis_count": 1,
                "dead_axis_count": 1,
                "pruned_axis_count": 0,
                "other_axis_state_count": 0,
                "growth_unit_count": 3,
                "zone_count": 5,
                "element_count": 9,
            },
        ]

        result = compare_structures.compare_structures(legacy, manifest)
        self.assertTrue(result["all_equal"])
        self.assertEqual(result["branching_order_comparison"], "included")
        order_one_elements = next(
            item
            for item in result["metrics"]
            if item["metric"] == "branching_order.1.element_count"
        )
        self.assertTrue(order_one_elements["equal"])

        manifest["plants"][0]["legacy_mtg_branch_orders"][1]["element_count"] = 8
        manifest["plants"][0]["summary"]["internode_count"] = 12
        mismatch = compare_structures.compare_structures(legacy, manifest)
        self.assertFalse(mismatch["all_equal"])
        order_one_elements = next(
            item
            for item in mismatch["metrics"]
            if item["metric"] == "branching_order.1.element_count"
        )
        self.assertEqual(order_one_elements["difference"], -1)

    def test_axis_physiological_age_comparison_preserves_partial_capture_boundary(self):
        legacy = self.legacy_summary()
        legacy["companion_opf"] = {"sha256": "legacy-opf"}
        legacy["structure"]["physiological_ages"] = [
            {"physiological_age": 1, "axis_count": 1},
            {"physiological_age": 61, "axis_count": 1},
        ]
        legacy["structure"]["physiological_age_capture"] = {
            "status": "partial",
            "observed_axis_count": 2,
            "unobserved_axis_count": 1,
        }
        manifest = self.julia_manifest()
        manifest["plants"][0]["legacy_mtg_physiological_ages"] = [
            {"physiological_age": 1, "axis_count": 1},
            {"physiological_age": 61, "axis_count": 1},
            {"physiological_age": 78, "axis_count": 1},
        ]

        result = compare_structures.compare_structures(legacy, manifest)

        self.assertTrue(result["all_equal"])
        self.assertEqual(result["legacy"]["companion_opf"]["sha256"], "legacy-opf")
        self.assertEqual(result["physiological_age_comparison"], "partial")
        self.assertEqual(
            result["physiological_age_capture"][
                "julia_ages_not_asserted_from_partial_legacy_capture"
            ],
            ["78"],
        )
        metric_names = {item["metric"] for item in result["metrics"]}
        self.assertIn("physiological_age.61.axis_count", metric_names)
        self.assertNotIn("physiological_age.78.axis_count", metric_names)

    def test_complete_axis_strata_compare_physiological_age_and_branch_type(self):
        legacy = self.legacy_summary()
        legacy["structure"]["physiological_ages"] = [
            {"physiological_age": 1, "axis_count": 1},
            {"physiological_age": 61, "axis_count": 2},
        ]
        legacy["structure"]["physiological_age_capture"] = {
            "status": "complete",
            "observed_axis_count": 3,
            "unobserved_axis_count": 0,
        }
        legacy["structure"]["branch_types"] = [
            {"branch_type": "delayed_type_1", "axis_count": 2},
            {"branch_type": "primary", "axis_count": 1},
        ]
        legacy["structure"]["branch_type_capture"] = {"status": "complete"}
        manifest = self.julia_manifest()
        plant = manifest["plants"][0]
        plant["legacy_mtg_physiological_ages"] = [
            {"physiological_age": 1, "axis_count": 1},
            {"physiological_age": 61, "axis_count": 2},
        ]
        plant["legacy_mtg_branch_types"] = [
            {"branch_type": "delayed_type_1", "axis_count": 2},
            {"branch_type": "primary", "axis_count": 1},
        ]

        result = compare_structures.compare_structures(legacy, manifest)

        self.assertTrue(result["all_equal"])
        self.assertEqual(result["physiological_age_comparison"], "complete")
        self.assertEqual(result["branch_type_comparison"], "included")
        metric_names = {item["metric"] for item in result["metrics"]}
        self.assertIn("physiological_age.61.axis_count", metric_names)
        self.assertIn("branch_type.delayed_type_1.axis_count", metric_names)

    def test_axis_strata_totals_must_match_global_axis_count(self):
        legacy = self.legacy_summary()
        legacy["structure"]["physiological_ages"] = [
            {"physiological_age": 1, "axis_count": 1},
        ]
        legacy["structure"]["physiological_age_capture"] = {
            "status": "complete",
            "observed_axis_count": 1,
            "unobserved_axis_count": 0,
        }
        manifest = self.julia_manifest()
        manifest["plants"][0]["legacy_mtg_physiological_ages"] = [
            {"physiological_age": 1, "axis_count": 3},
        ]

        with self.assertRaisesRegex(
            compare_structures.ComparisonError,
            "global axis_count",
        ):
            compare_structures.compare_structures(legacy, manifest)

    def test_bearer_rank_metrics_compare_the_complete_lateral_population(self):
        legacy = self.legacy_summary()
        legacy["structure"]["bearer_ranks"] = [
            {"bearer_axis_internode_index": 1, "axis_count": 1},
            {"bearer_axis_internode_index": 2, "axis_count": 1},
        ]
        manifest = self.julia_manifest()
        manifest["plants"][0]["legacy_mtg_bearer_ranks"] = [
            {"bearer_axis_internode_index": 1, "axis_count": 1},
            {"bearer_axis_internode_index": 2, "axis_count": 1},
        ]

        result = compare_structures.compare_structures(legacy, manifest)

        self.assertTrue(result["all_equal"])
        self.assertEqual(result["bearer_rank_comparison"], "included")
        metric_names = {item["metric"] for item in result["metrics"]}
        self.assertIn("bearer_rank.1.axis_count", metric_names)
        self.assertIn("bearer_rank.2.axis_count", metric_names)

    def test_initial_and_first_exported_growth_unit_ages_are_not_compared(self):
        legacy = self.legacy_summary()
        legacy["structure"]["physiological_ages"] = [{"physiological_age": 2, "axis_count": 3}]
        legacy["structure"]["physiological_age_capture"] = {
            "status": "complete", "observed_axis_count": 3, "unobserved_axis_count": 0,
            "value_definition": "first own exported growth-unit age",
        }
        manifest = self.julia_manifest()
        manifest["plants"][0]["legacy_mtg_physiological_ages"] = [
            {"physiological_age": 1, "axis_count": 3},
        ]
        contract = {"physiological_age": "axis_initial_age_not_archived_first_exported_growth_unit_age"}
        manifest["plants"][0]["legacy_mtg_observation_contract"] = contract
        result = compare_structures.compare_structures(legacy, manifest)
        self.assertEqual(result["physiological_age_comparison"], "not available")
        self.assertFalse(any(row["metric"].startswith("physiological_age.") for row in result["metrics"]))
        self.assertIn("different observables", result["physiological_age_capture"]["reason"])
        self.assertEqual(result["julia"]["legacy_mtg_observation_contract"], contract)

    def test_bearer_rank_totals_must_match_global_lateral_axis_count(self):
        legacy = self.legacy_summary()
        legacy["structure"]["bearer_ranks"] = [
            {"bearer_axis_internode_index": 1, "axis_count": 1},
        ]
        manifest = self.julia_manifest()
        manifest["plants"][0]["legacy_mtg_bearer_ranks"] = [
            {"bearer_axis_internode_index": 1, "axis_count": 2},
        ]

        with self.assertRaisesRegex(
            compare_structures.ComparisonError,
            "global lateral axis_count",
        ):
            compare_structures.compare_structures(legacy, manifest)

    def test_multiple_plants_require_an_explicit_index(self):
        manifest = self.julia_manifest()
        second = dict(manifest["plants"][0])
        second["plant_index"] = 2
        manifest["plants"].append(second)

        with self.assertRaisesRegex(compare_structures.ComparisonError, "multiple plants"):
            compare_structures.compare_structures(self.legacy_summary(), manifest)
        selected = compare_structures.compare_structures(
            self.legacy_summary(),
            manifest,
            plant_index=2,
        )
        self.assertEqual(selected["julia"]["plant_index"], 2)

    def test_unknown_legacy_axis_state_is_not_silently_ignored(self):
        legacy = self.legacy_summary()
        legacy["structure"]["axis_death_counts"]["missing"] = 1
        result = compare_structures.compare_structures(legacy, self.julia_manifest())
        unclassified = next(
            item
            for item in result["metrics"]
            if item["metric"] == "unclassified_axis_state_count"
        )
        self.assertEqual(unclassified["legacy"], 1)
        self.assertFalse(result["all_equal"])

    def test_axis_state_default_preserves_explicit_unverified_historical_contract(self):
        default = compare_structures.compare_structures(
            self.legacy_summary(), self.julia_manifest(),
        )
        explicit = compare_structures.compare_structures(
            self.legacy_summary(), self.julia_manifest(),
            axis_state_contract="historical_012",
        )
        self.assertEqual(default, explicit)
        self.assertTrue(default["all_equal"])
        self.assertEqual(default["axis_state_comparison"], "included")
        self.assertFalse(default["axis_state_semantics_verified"])
        self.assertIn("Unverified historical assumption", default["axis_state_assumption"])

    def test_raw_death_one_cannot_distinguish_normal_end_from_mortality(self):
        legacy = self.legacy_summary()
        legacy["structure"]["axis_death_counts"] = {"1": 3}
        historical_results = []
        for ended, dead in ((3, 0), (0, 3)):
            with self.subTest(ended=ended, dead=dead):
                manifest = self.julia_manifest()
                manifest["plants"][0]["summary"].update(
                    active_axis_count=0, ended_axis_count=ended, dead_axis_count=dead,
                )
                historical_results.append(compare_structures.compare_structures(
                    legacy, manifest,
                )["all_equal"])
                raw = compare_structures.compare_structures(
                    legacy, manifest, axis_state_contract="raw_only",
                )
                self.assertTrue(raw["all_equal"])
                self.assertEqual(raw["legacy"]["axis_death_counts"], {"1": 3})
                self.assertEqual(raw["axis_state_comparison"], "not available")
                self.assertIsNone(raw["axis_state_assumption"])
                self.assertTrue(set(compare_structures.AXIS_STATE_METRICS).isdisjoint(
                    item["metric"] for item in raw["metrics"]
                ))
        self.assertEqual(historical_results, [True, False])

    def test_raw_only_keeps_codes_and_counts_without_semantic_state_fields(self):
        legacy = self.legacy_summary()
        legacy["schema_version"] = 2
        legacy["structure"]["axis_death_counts"] = {"1": 1, "42": 1, "missing": 1}
        legacy["structure"]["branching_orders"] = [
            {"branching_order": 0, "symbol_counts": {"B": 1, "U": 2, "Z": 3, "E": 4},
             "axis_death_counts": {"1": 1}},
            {"branching_order": 1, "symbol_counts": {"B": 2, "U": 3, "Z": 5, "E": 9},
             "axis_death_counts": {"42": 1, "missing": 1}},
        ]
        manifest = self.julia_manifest()
        summary = manifest["plants"][0]["summary"]
        for name in (*compare_structures.LEGACY_AXIS_STATES,
                     "pruned_axis_count", "other_axis_state_count"):
            del summary[name]
        orders = [
            {"branching_order": 0, "axis_count": 1, "growth_unit_count": 2,
             "zone_count": 3, "element_count": 4},
            {"branching_order": 1, "axis_count": 2, "growth_unit_count": 3,
             "zone_count": 5, "element_count": 9},
        ]
        manifest["plants"][0]["legacy_mtg_branch_orders"] = orders
        raw = compare_structures.compare_structures(
            legacy, manifest, axis_state_contract="raw_only",
        )
        self.assertTrue(raw["all_equal"])
        self.assertEqual(raw["legacy"]["axis_death_counts"],
                         {"1": 1, "42": 1, "missing": 1})
        self.assertEqual(raw["legacy"]["branching_order_axis_death_counts"], [
            {"branching_order": 0, "axis_death_counts": {"1": 1}},
            {"branching_order": 1, "axis_death_counts": {"42": 1, "missing": 1}},
        ])
        self.assertTrue(all(not item["metric"].endswith(compare_structures.AXIS_STATE_METRICS)
                            for item in raw["metrics"]))
        orders[1]["element_count"] = 8
        summary["internode_count"] = 12
        mismatch = compare_structures.compare_structures(
            legacy, manifest, axis_state_contract="raw_only",
        )
        self.assertFalse(mismatch["all_equal"])
        self.assertEqual(next(item for item in mismatch["metrics"]
                              if item["metric"] == "branching_order.1.element_count")["difference"], -1)
        orders[1]["axis_count"] = 1
        with self.assertRaisesRegex(compare_structures.ComparisonError, "axis_count total"):
            compare_structures.compare_structures(legacy, manifest, axis_state_contract="raw_only")

    def test_unknown_axis_state_contract_is_rejected_before_inputs(self):
        with self.assertRaisesRegex(compare_structures.ComparisonError, "axis_state_contract"):
            compare_structures.compare_structures({}, {}, axis_state_contract="raw_onyl")

    def test_geometry_envelopes_pass_with_explicit_tolerance(self):
        result = compare_structures.compare_structures(
            self.legacy_summary(),
            self.julia_manifest(geometry=True),
            geometry_absolute_tolerance=0.021,
        )

        self.assertTrue(result["all_equal"])
        self.assertEqual(result["geometry_absolute_tolerance"], 0.021)
        x_minimum = next(
            item
            for item in result["metrics"]
            if item["metric"] == "geometry.XX.minimum"
        )
        self.assertAlmostEqual(x_minimum["absolute_difference"], 0.02)
        self.assertTrue(
            any("per-internode coordinate pairing" in item for item in result["excluded"])
        )

    def test_geometry_envelope_mismatch_is_reported(self):
        result = compare_structures.compare_structures(
            self.legacy_summary(),
            self.julia_manifest(geometry=True),
            geometry_absolute_tolerance=0.01,
        )

        self.assertFalse(result["all_equal"])
        x_minimum = next(
            item
            for item in result["metrics"]
            if item["metric"] == "geometry.XX.minimum"
        )
        self.assertFalse(x_minimum["equal"])

    def test_geometry_uses_visible_elements_even_with_typed_native_organs(self):
        legacy, manifest = self.projected_export_inputs()
        plant = manifest["plants"][0]
        geometry = self.julia_manifest(internodes=11, geometry=True)["plants"][0]["geometry"]
        plant["geometry"] = geometry
        geometry["legacy_mtg"] = json.loads(json.dumps(legacy["structure"]["geometry"]))

        def compare():
            return compare_structures.compare_structures(
                legacy, manifest, geometry_absolute_tolerance=0.0,
            )

        result = compare()
        self.assertTrue(result["all_equal"])
        self.assertEqual(result["julia"]["geometry_basis"], "geometry.legacy_mtg")
        geometry["legacy_mtg"]["ranges"]["XX"]["maximum"] += 0.1
        self.assertFalse(compare()["all_equal"])
        geometry["legacy_mtg"]["complete_internode_rows"] -= 1
        with self.assertRaisesRegex(compare_structures.ComparisonError, "row total"):
            compare()
        for invalid in (None, {}, {"complete_internode_rows": True}):
            geometry["legacy_mtg"] = invalid
            with self.assertRaisesRegex(compare_structures.ComparisonError, "legacy_mtg"):
                compare()

    def test_geometry_comparison_requires_opt_in_manifest_data(self):
        with self.assertRaisesRegex(
            compare_structures.ComparisonError,
            "include_geometry=true",
        ):
            compare_structures.compare_structures(
                self.legacy_summary(),
                self.julia_manifest(),
                geometry_absolute_tolerance=0.1,
            )

    def test_geometry_tolerance_must_be_finite_and_non_negative(self):
        for tolerance in (-0.1, float("inf"), float("nan")):
            with self.subTest(tolerance=tolerance):
                with self.assertRaisesRegex(
                    compare_structures.ComparisonError,
                    "finite and non-negative",
                ):
                    compare_structures.compare_structures(
                        self.legacy_summary(),
                        self.julia_manifest(geometry=True),
                        geometry_absolute_tolerance=tolerance,
                    )

    def test_primary_axis_geometry_pairs_every_index_with_explicit_tolerance(self):
        result = compare_structures.compare_structures(
            self.legacy_primary_axis_geometry(),
            self.julia_manifest(geometry=True),
            primary_axis_geometry_absolute_tolerance=0.011,
        )

        self.assertTrue(result["all_equal"])
        primary = result["primary_axis_geometry"]
        self.assertTrue(primary["all_equal"])
        self.assertEqual(primary["compared_internode_count"], 2)
        self.assertEqual(primary["fields"]["XX"]["mismatch_count"], 0)
        self.assertAlmostEqual(
            primary["fields"]["XX"]["maximum_absolute_difference"],
            0.01,
        )
        self.assertTrue(
            any("lateral-axis" in item for item in result["excluded"])
        )
        self.assertFalse(
            any("primary- and lateral-axis" in item for item in result["excluded"])
        )

    def test_primary_axis_geometry_reports_indexed_field_mismatches(self):
        result = compare_structures.compare_structures(
            self.legacy_primary_axis_geometry(),
            self.julia_manifest(geometry=True),
            primary_axis_geometry_absolute_tolerance=0.005,
        )

        self.assertFalse(result["all_equal"])
        primary = result["primary_axis_geometry"]
        self.assertFalse(primary["all_equal"])
        self.assertEqual(primary["fields"]["XX"]["mismatch_count"], 1)
        self.assertEqual(
            primary["mismatches"][0]["axis_internode_index"],
            1,
        )
        self.assertEqual(primary["mismatches"][0]["field"], "XX")

    def test_primary_axis_geometry_requires_contiguous_complete_rows(self):
        legacy = self.legacy_primary_axis_geometry()
        legacy["structure"]["geometry"]["primary_axis_internodes"][1][
            "axis_internode_index"
        ] = 3
        with self.assertRaisesRegex(
            compare_structures.ComparisonError,
            "contiguous one-based sequence",
        ):
            compare_structures.compare_structures(
                legacy,
                self.julia_manifest(geometry=True),
                primary_axis_geometry_absolute_tolerance=0.1,
            )

        incomplete = self.legacy_primary_axis_geometry()
        incomplete["structure"]["geometry"]["primary_axis_internodes"][0][
            "XX"
        ] = None
        with self.assertRaisesRegex(compare_structures.ComparisonError, "must be numeric"):
            compare_structures.compare_structures(
                incomplete,
                self.julia_manifest(geometry=True),
                primary_axis_geometry_absolute_tolerance=0.1,
            )

    def test_primary_axis_geometry_tolerance_must_be_finite_and_non_negative(self):
        for tolerance in (-0.1, float("inf"), float("nan")):
            with self.subTest(tolerance=tolerance):
                with self.assertRaisesRegex(
                    compare_structures.ComparisonError,
                    "finite and non-negative",
                ):
                    compare_structures.compare_structures(
                        self.legacy_primary_axis_geometry(),
                        self.julia_manifest(geometry=True),
                        primary_axis_geometry_absolute_tolerance=tolerance,
                    )

    def test_lateral_axis_geometry_pairs_recursive_botanical_paths(self):
        result = compare_structures.compare_structures(
            self.legacy_lateral_axis_geometry(),
            self.julia_manifest(geometry=True, lateral_geometry=True),
            lateral_axis_geometry_absolute_tolerance=0.0061,
        )

        self.assertTrue(result["all_equal"])
        lateral = result["lateral_axis_geometry"]
        self.assertTrue(lateral["all_equal"])
        self.assertEqual(lateral["compared_axis_count"], 2)
        self.assertEqual(lateral["compared_internode_count"], 3)
        self.assertEqual(lateral["unmatched_legacy_axis_paths"], [])
        self.assertEqual(lateral["unmatched_julia_axis_paths"], [])
        self.assertAlmostEqual(
            lateral["fields"]["ZZ"]["maximum_absolute_difference"],
            0.006,
        )
        self.assertFalse(
            any("lateral-axis" in item for item in result["excluded"])
        )
        self.assertTrue(
            any("primary-axis" in item for item in result["excluded"])
        )

    def test_lateral_axis_geometry_does_not_hide_unmatched_paths(self):
        julia = self.julia_manifest(geometry=True, lateral_geometry=True)
        changed = julia["plants"][0]["geometry"]["axis_internodes"][2]
        changed["axis_path"] = [2, 2]
        changed["branching_order"] = 1
        changed["bearer_axis_internode_index"] = 2
        changed["bearer_child_index"] = 2

        result = compare_structures.compare_structures(
            self.legacy_lateral_axis_geometry(),
            julia,
            lateral_axis_geometry_absolute_tolerance=0.01,
        )

        self.assertFalse(result["all_equal"])
        lateral = result["lateral_axis_geometry"]
        self.assertEqual(lateral["unmatched_legacy_axis_paths"], [[2, 1, 1, 1]])
        self.assertEqual(lateral["unmatched_julia_axis_paths"], [[2, 2]])

    def test_lateral_axis_geometry_reports_path_and_internode_mismatch(self):
        julia = self.julia_manifest(geometry=True, lateral_geometry=True)
        julia["plants"][0]["geometry"]["axis_internodes"][1]["internodes"][1][
            "YY"
        ] = 5.02

        result = compare_structures.compare_structures(
            self.legacy_lateral_axis_geometry(),
            julia,
            lateral_axis_geometry_absolute_tolerance=0.01,
        )

        self.assertFalse(result["all_equal"])
        mismatch = next(
            item
            for item in result["lateral_axis_geometry"]["mismatches"]
            if item["field"] == "YY"
        )
        self.assertEqual(mismatch["axis_path"], [2, 1])
        self.assertEqual(mismatch["axis_internode_index"], 2)

    def test_lateral_axis_geometry_reports_axes_without_realized_geometry(self):
        julia = self.julia_manifest(geometry=True, lateral_geometry=True)
        julia["plants"][0]["geometry"]["axis_internodes"][1]["internodes"] = []

        result = compare_structures.compare_structures(
            self.legacy_lateral_axis_geometry(),
            julia,
            lateral_axis_geometry_absolute_tolerance=0.01,
        )

        self.assertFalse(result["all_equal"])
        lateral = result["lateral_axis_geometry"]
        self.assertEqual(lateral["unmatched_legacy_internodes"], [
            {"axis_path": [2, 1], "axis_internode_index": 1},
            {"axis_path": [2, 1], "axis_internode_index": 2},
        ])
        self.assertEqual(lateral["unmatched_julia_internodes"], [])

    def test_lateral_axis_geometry_requires_valid_opt_in_rows(self):
        with self.assertRaisesRegex(
            compare_structures.ComparisonError,
            "include_lateral_geometry=true",
        ):
            compare_structures.compare_structures(
                self.legacy_lateral_axis_geometry(),
                self.julia_manifest(geometry=True),
                lateral_axis_geometry_absolute_tolerance=0.1,
            )

        malformed = self.julia_manifest(geometry=True, lateral_geometry=True)
        malformed["plants"][0]["geometry"]["axis_internodes"][1][
            "axis_path"
        ] = [2]
        with self.assertRaisesRegex(
            compare_structures.ComparisonError,
            "even-length array",
        ):
            compare_structures.compare_structures(
                self.legacy_lateral_axis_geometry(),
                malformed,
                lateral_axis_geometry_absolute_tolerance=0.1,
            )

    def test_lateral_axis_geometry_tolerance_must_be_finite_and_non_negative(self):
        for tolerance in (-0.1, float("inf"), float("nan")):
            with self.subTest(tolerance=tolerance):
                with self.assertRaisesRegex(
                    compare_structures.ComparisonError,
                    "finite and non-negative",
                ):
                    compare_structures.compare_structures(
                        self.legacy_lateral_axis_geometry(),
                        self.julia_manifest(geometry=True, lateral_geometry=True),
                        lateral_axis_geometry_absolute_tolerance=tolerance,
                    )

    def test_file_loaders_and_writer_preserve_both_inputs(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            legacy_path = root / "legacy-summary.json"
            julia_path = root / "run.toml"
            output_path = root / "comparison.json"
            legacy_path.write_text(
                json.dumps(self.legacy_summary()),
                encoding="utf-8",
            )
            julia_path.write_text(
                """
schema_version = 1
generator = "AMAPSim.jl"

[[plants]]
plant_id = 10
plant_index = 1
random_seed = "7"

[plants.summary]
axis_count = 3
active_axis_count = 1
ended_axis_count = 1
dead_axis_count = 1
pruned_axis_count = 0
other_axis_state_count = 0
growth_unit_count = 5
zone_count = 8
internode_count = 13
""".lstrip(),
                encoding="utf-8",
            )
            before = (legacy_path.read_bytes(), julia_path.read_bytes())
            result = compare_structures.compare_structures(
                compare_structures.load_legacy_summary(legacy_path),
                compare_structures.load_julia_manifest(julia_path),
            )
            compare_structures.write_comparison(
                result,
                output_path,
                (legacy_path, julia_path),
            )
            after = (legacy_path.read_bytes(), julia_path.read_bytes())

            cli_output = root / "raw-comparison.json"
            with patch.object(sys, "argv", [
                "compare_structures", str(legacy_path), str(julia_path), str(cli_output),
                "--axis-state-contract", "raw_only",
            ]):
                self.assertEqual(compare_structures.main(), 0)
            self.assertEqual(
                json.loads(cli_output.read_text(encoding="utf-8"))["axis_state_contract"],
                "raw_only",
            )

            self.assertTrue(json.loads(output_path.read_text(encoding="utf-8"))["all_equal"])
            with self.assertRaisesRegex(compare_structures.ComparisonError, "already exists"):
                compare_structures.write_comparison(
                    result,
                    output_path,
                    (legacy_path, julia_path),
                )

        self.assertEqual(before, after)


if __name__ == "__main__":
    unittest.main()
