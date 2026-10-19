# Independent historical C++ mechanism oracle

This opt-in producer builds the external historical Vitis/AMAPsim sources and
records numeric observations from that engine. It does not call Julia or read
Julia expected outputs. No historical C++ source, executable, parameter library,
or mesh library is redistributed in this directory.

The reviewed compiler is the locally installed Linux arm64 GCC 15.2 image with
image ID `sha256:7fdd5dc27e319623cb87a34be40eb4a6775933076fd1ae04e83966ddf02e7cf8`.
The producer uses that image by ID, refuses a different platform, and disables
network access. Builds and captures require Docker; ordinary package tests do
not start Docker or compile C++.

```sh
python3 reference/legacy/cpp/capture_mechanisms.py build \
  --source-root /external/amapsim/thevitisnew \
  --build-root /temporary/amapsim-oracle-build

python3 reference/legacy/cpp/capture_mechanisms.py capture \
  --build-root /temporary/amapsim-oracle-build \
  --input /external/authored-case.fpa --stage 3 --seed 14 --geometry \
  --output-root /external/new-capture-directory
```

Both destination directories must be new. The build destination must be outside
the original source tree. Source mounts and parameter mounts remain read-only;
copies, compilation products, and capture output are written only to explicit
destinations. The build records inventories of original and observed source
files, their content hashes, compiler and image identity, compilation command,
and binary hash. Capture rejects a changed producer, header, binary, or retained
observed source tree.

Four exact-source-hash-pinned observer edits record:

- bud operations after the original empty-hierarchy guard and current-hierarchy
  selection, with a separate post-growth observation;
- newly created branches, their directly observed ramification code, whorl
  slot, bearer test position, and theoretical birth and next-event times;
- progressive and total pruning;
- the final live axis graph and its actual developmental counts and states;
- optional full-precision values read from the engine's computed geometry; and
- configuration and completion records used to reject incomplete captures.

`bud_event_end` is the post-growth observation before the historical pruning
schedule overloads `death = 1`. Traumatic ramification may occur after that
observation; it still belongs to the same dispatch up to the next
`bud_event_begin`. An initial dormancy event can have no growth unit yet, so
the raw growth-unit, cycle, and test indices are `-1`. Other source indices are
explicitly zero-based. Observer-local axis IDs identify creation order and
never expose process-local addresses. The producer passes `-S0 -s0` explicitly:
the historical source otherwise defaults to topology simplification level 3.

Producer version 6 also records the actual `CycleAMAP::end` flag, separately
from the bud's end-unit bit mask. It snapshots whether `setupNewCycle` created
a main test and its growth-unit test index immediately after that existing
call, before mortality can append unrealized tail tests. A separate completed
growth-unit test count is read after growth. Missing cycles or main tests use
`-1`; a dispatch without a main test reports `main_test_created = 0`. This
keeps event-site indices distinct from post-event counts.

Two separately recorded ABI compatibility edits preserve intended numeric
values at historical variadic call sites. The existing
`AmapSimModele::createInstanceBud` callee reads
`BrancAMAP *, int, double, double, double`, whereas the primary-axis initializer
passes integer literals for zero and one, and the geometry helper passes an
integer physiological age and integer one. The producer explicitly promotes
those arguments to `double`; it pins the callee and both original call sites
by hash. These changes are listed under `compatibility_source_patches`, apart
from observer edits. Developmental laws, random draws, and scheduler rules are
not replaced.

The source executable deliberately returns status 1. The producer preserves
`gaspp_exit_status = 1` and records `harness_exit_status = 0` only after checking
the complete observation stream. It captures two independent runs and requires
byte-identical raw JSONL. Raw capture is not normalization: a separate extractor
owns any conversion to shared comparison fields and its own content hash.

Geometry calls the actual `Plant::computeGeometry` implementation. Coordinates,
lengths, and diameters retain native legacy model units and float arithmetic;
printing more digits does not add precision. The tip-vector expression follows
the historical MTG writer. Known near-vertical frame deformation therefore
remains observable and must not be hidden by changing Julia or post-processing
the reference coordinates.

The source-built oracle and the archived Linux64 executable remain distinct
references: their revisions have not been tied together. Repeated numeric
captures establish reproducible historical-source observations, not biological
calibration, archived-binary identity, or an exact runtime checkpoint. Sanitizers
are not enabled in the reviewed GCC build, and its metadata says `not_run`.
