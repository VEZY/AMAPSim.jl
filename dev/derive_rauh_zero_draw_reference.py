"""Derive ordered zero-draw evidence from the frozen independent C++ JSONL.

No simulator or Julia output is read. Existing files are never overwritten.
"""
from pathlib import Path
import argparse
import hashlib
import json
import math
import tomllib

ROOT = Path(__file__).resolve().parents[1]
FIXTURE = ROOT / "test/fixtures/rauh_stage2_extended_profile_replay"
INDEX_SHA = "7eb78dc696f1f9bcb3664c9111192bbecdf0216574934acaa70124d6fe0d7cfa"
KINDS = {"preformation_binomial_deterministic": "binomial_deterministic",
         "categorical_deterministic": "categorical_deterministic"}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def artifact(record):
    relative = Path(record["path"])
    if relative.is_absolute() or any(p in (".", "..") for p in relative.parts):
        raise ValueError("unsafe fixture path")
    path = FIXTURE / relative
    if path.resolve().is_relative_to(FIXTURE.resolve()) is False or path.is_symlink():
        raise ValueError("fixture path escapes its owner")
    data = path.read_bytes()
    if digest(data) != record["sha256"]:
        raise ValueError("fixture SHA mismatch")
    return data


def derive():
    index_bytes = (FIXTURE / "index.toml").read_bytes()
    if digest(index_bytes) != INDEX_SHA:
        raise ValueError("unexpected frozen index")
    case = tomllib.loads(index_bytes.decode())["cases"][0]
    raw = artifact(case["raw"])
    expected_bytes = artifact(case["expected"])
    expected = tomllib.loads(expected_bytes.decode())
    records = [json.loads(line) for line in raw.splitlines()]
    stream, counts, uniforms = [], {key: 0 for key in KINDS.values()}, 0
    for index, record in enumerate(records):
        kind = record["record_kind"]
        if kind in ("residence_draw", "preformation_binomial_draw"):
            uniforms += 1
            if record["draw_index"] != uniforms:
                raise ValueError("noncontiguous native uniform stream")
        if kind not in KINDS:
            continue
        table = KINDS[kind]
        payload = dict(record)
        if kind == "categorical_deterministic":
            semantic = records[index + 1]
            if semantic["record_kind"] != "categorical_semantic":
                raise ValueError("missing adjacent native semantic observation")
            for key in ("event_index", "axis_id", "time", "test_cursor_zero_based"):
                if semantic[key] != record[key]:
                    raise ValueError("semantic observation context mismatch")
            payload.update({key: semantic[key] for key in (
                "semantic_source_state", "semantic_result_one_based", "categorical_previous_family")})
        frozen = expected[table][counts[table]]
        if set(payload)-set(frozen) not in (set(), {"schema_version", "record_kind"}):
            raise ValueError("unexpected field absent from frozen projection")
        if any(payload[key] != frozen[key] for key in payload if key in frozen):
            raise ValueError("raw observation differs from frozen source projection")
        counts[table] += 1
        stream.append(dict(zero_draw_index=len(stream)+1, source_record_index=index+1,
                           uniforms_before=uniforms, law_kind=table, **payload))
    if counts != {"binomial_deterministic": 80, "categorical_deterministic": 100} or uniforms != 414:
        raise ValueError("incomplete native bounded-stage evidence")
    return {"schema_version": 1, "index_sha256": INDEX_SHA,
            "raw_sha256": digest(raw), "expected_sha256": digest(expected_bytes),
            "uniform_count": uniforms, "event_count": 219, "zero_draws": stream}


def toml_bytes(document):
    def value(item):
        if isinstance(item, float) and not math.isfinite(item):
            raise ValueError("nonfinite observation")
        return json.dumps(item, ensure_ascii=True, allow_nan=False)
    lines = [f"{key} = {value(item)}" for key, item in document.items() if key != "zero_draws"]
    for row in document["zero_draws"]:
        lines += ["", "[[zero_draws]]"]
        lines += [f"{key} = {value(item)}" for key, item in sorted(row.items())]
    return ("\n".join(lines)+"\n").encode()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    data = toml_bytes(derive())
    if args.check:
        if args.output.read_bytes() != data:
            raise SystemExit("derived evidence differs")
    else:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        with args.output.open("xb") as handle:
            handle.write(data)
    print(digest(data))
