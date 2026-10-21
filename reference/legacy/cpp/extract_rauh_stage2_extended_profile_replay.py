#!/usr/bin/env python3
"""Source-only 512-uniform Rauh extraction, preserving the prior native prefix."""
from __future__ import annotations

import argparse
import hashlib
import json
import types
from pathlib import Path

HERE = Path(__file__).resolve().parent
PARENT_SHA256 = "48c07cd9eabbfb55d536a2510ad932805d4ea909c0d6dc285cf9baea762690f6"
PREVIOUS_RAW_SHA256 = "0041bb58b7b0a3d2b92af38e330e3c35b139338aebf46e0bc7f57b4c7810111e"
PREVIOUS_RAW = HERE.parents[2] / "test/fixtures/rauh_stage2_profile_replay/rauh_stage2_prefix/raw.jsonl"


def _load_parent():
    raw = (HERE / "extract_rauh_stage2_profile_replay.py").read_bytes()
    if hashlib.sha256(raw).hexdigest() != PARENT_SHA256:
        raise ValueError("immutable Rauh extractor changed")
    text = raw.decode()
    edits = (
        ("capture_rauh_stage2_profile_replay", "capture_rauh_stage2_extended_profile_replay"),
        ("rauh_stage2_replay_validation", "rauh_stage2_extended_replay_validation"),
        ("native_cpp_rauh_stage2_profile_source", "native_cpp_rauh_stage2_extended_profile_source"),
    )
    for old, new in edits:
        if text.count(old) != 1:
            raise ValueError("extended extractor derivation anchor changed")
        text = text.replace(old, new, 1)
    module = types.ModuleType("_amapsim_rauh_extended_extractor_parent")
    module.__file__ = __file__
    exec(compile(text, str(HERE / "rauh_extended_extractor.derived.py"), "exec"), module.__dict__)
    return module, dict(parent_sha256=PARENT_SHA256,
                        derived_sha256=hashlib.sha256(text.encode()).hexdigest(),
                        edits=[dict(old=old, new=new, match_count=1) for old, new in edits])


_parent, DERIVATION = _load_parent()
_calls = _parent._calls
_projector = _parent._projector


def validate_previous_prefix(raw):
    previous = PREVIOUS_RAW.read_bytes()
    if hashlib.sha256(previous).hexdigest() != PREVIOUS_RAW_SHA256:
        raise ValueError("immutable 256-uniform native reference changed")
    lines = previous.splitlines(keepends=True)
    terminal = json.loads(lines[-1])
    if terminal.get("record_kind") != "endpoint_terminal" or terminal.get("stop_kind") != "uniform_budget" or terminal.get("uniform_count") != 256:
        raise ValueError("previous source boundary differs")
    prefix = b"".join(lines[:-1])
    if not raw.startswith(prefix):
        raise ValueError("extended source changed the immutable pre-U257 prefix")
    return dict(previous_raw_sha256=PREVIOUS_RAW_SHA256,
                compared_prefix_sha256=hashlib.sha256(prefix).hexdigest(),
                compared_prefix_bytes=len(prefix),
                excluded_previous_record="endpoint_terminal:uniform_budget:256",
                exact_raw_prefix_preserved=True)


def extract(raw_path, capture_path, tape_path, values_path):
    prefix = validate_previous_prefix(Path(raw_path).read_bytes())
    data = _parent.extract(raw_path, capture_path, tape_path, values_path)
    data["provenance"].update(uniform_capacity=512, event_capacity=512,
                              previous_256_uniform_reference=prefix,
                              extended_extractor_derivation=DERIVATION)
    return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("raw", "capture", "tape", "values", "output"):
        parser.add_argument("--" + name, type=Path, required=True)
    args = parser.parse_args()
    try:
        if args.output.exists():
            raise ValueError("refuse overwrite")
        native, _ = _projector()
        args.output.write_bytes(native.mechanisms.toml_bytes(extract(args.raw, args.capture, args.tape, args.values)))
    except (ValueError, OSError, KeyError) as error:
        parser.exit(1, str(error) + "\n")


if __name__ == "__main__":
    main()
