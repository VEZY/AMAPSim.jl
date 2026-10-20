# PAR-3: mixed replay with a growing child

Three independent source-built C++ captures now combine positive binomial
preformation and Bernoulli survival with identical contextualized input tapes
in Julia. Each run consumes six uniforms: two binomial trials, then four
standalone survival tests. One immediate child is born at `.5` and grows at
`.75` and `1`, with higher priority than the parent at the common time `1`.

| Case | Six uniform values | Realized parent / child internodes | Outcome |
| --- | --- | ---: | --- |
| `all_survive` | `.25 .25 .25 .25 .25 .25` | 2 / 2 | Both survive |
| `parent_child_die` | `.25 .25 .25 .25 .75 .75` | 2 / 2 | Both die on their second dispatch |
| `cycle_tail_child_dies` | `.25 .75 .25 .25 .25 .75` | 1 / 2 | Parent survives the empty-test tail; child dies on its second dispatch |

The original tapes were declared before C++ execution. Their thirteen columns
identify event, actor, time, growth unit, cycle, test cursor, role, law,
arguments, trial number and uniform value. C++ reads the real call-site context;
Julia reads the actual pending event and live candidate state through
RNG-specific wrappers that invoke the existing engine methods. Neither engine
obtains its observed context from the expected tape. A mismatched context,
unsupported draw, missing entry or leftover suffix fails the replay.

The third capture exposed a real architecture discrepancy. After filling the
cycle's empty test tail, the historical `Bud::process_event` temporarily
repositions on the last realized internode before ramification. Julia instead
used the post-tail position, rejecting the sole eligible branching site and
leaving the two child uniforms unused. The initial failing run and diagnostic
state are retained externally. The production fix keeps the realized site's
position for branching, while retaining the two completed tests and the tail
survival count. Neither FPA, C++ output nor tape was changed to obtain agreement.

The child birth time is directly compared with C++. The initial Julia axis
has no observed `BirthTime`; that field remains unavailable rather than being
silently equated to the C++ initial timestamp of zero.

The [new fixtures](../../../test/fixtures/mixed_replay/index.toml) bind input,
tapes, raw JSONL, expected observations and capture manifests. Expectations are
derived only from C++ observations. The pinned original source tree is
`30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273`;
the separate mixed replay executable is
`04f286d217c91183d53370d7151a0583dfd9c8e7540a3b769443398dcee3d78b`,
built with GCC 15.2.0 on Linux arm64. Complete private sources, binary, build
manifest, probe results and process receipts remain in the parent workspace
under `archive/validation/mixed-replay-2026-10-20`. They are not redistributed.

The [protocol](../../../reference/legacy/cpp/MIXED_REPLAY.md) documents input
columns, codes, rebuilds, observer behavior and ordinary offline tests. Earlier
Bernoulli/binomial helpers, captures and C++ producers remain unchanged. Normal
tests do not launch Docker or compile C++. No ensemble or geometry was generated.

Final validation through Kaimon, Julia 1.13.1: **1,601 assertions passed**,
including **844 mixed replay assertions** and the previous 757 regressions.
Focused discovery and execution took **28.387 s**, excluding Julia startup and
dependency loading; the mixed testset reported **3.8 s**. The
[log](tests.log) retains expected diagnostics from existing negative tests.
The production change additionally passes **92 assertions** over all **26
historical C++ mechanism cases**, in **18.559 s**; their reviewed geometry
residuals remain constrained by the original ledger. See the separate
[regression log](mechanism-regressions.log).

The offline capture harness passes **6 tests** and the separate C++ header
probe passes **14 cases**. All 195 original reference files were compared with
`77cb0246f95df9852faae2bc93ad350a580b17c2`; all previous replay references and
producers also remain unchanged. In total, **636 existing tracked files** were
preserved, with existing edits limited to the roadmap, focused runner and the
identified architecture correction. The [receipt](validation.json) records
tested file hashes, external receipts and earlier failed attempts. No new
full-package test run is claimed.

This validates a bounded mixed-law mechanism and the identified branching fix.
It is not global Rauh/Merisier parity, general replay/checkpoint compatibility,
distribution equivalence or validation against the archived historical binary.
