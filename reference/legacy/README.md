# Archived AMAPSim reference harness

This directory contains a reproducible Docker harness for running the archived
Linux64 `gaspp` executable. It is a controlled reference environment for future
AMAPSim.jl validation, not a Julia implementation and not a redistribution of
AMAPStudio.

Only the Docker recipe, runner support code, case metadata, and this
documentation belong in the repository. AMAPStudio executables, libraries,
parameter files, symbol files, and raw/generated outputs remain external.

The runner and comparison support code has a hermetic unit suite that requires
Python 3.11 or newer but does not use Docker, AMAPStudio, or the network:

```sh
python3 -m unittest discover -s reference/legacy/tests -v
```

CI runs only this support-code suite. Building the image and executing `gaspp`
remain explicit local reference-capture operations.

After a capture, create a compact deterministic summary without changing the
raw MTG:

```sh
python3 reference/legacy/docker/summarize_mtg.py \
  /external/capture/run-1/raw/plant.mtg \
  /external/capture/plant-summary.json
```

The JSON keeps the raw file hash and run headers separately from a structural
hash over common legacy botanical counts, axis states, growth-unit step bounds,
and coordinate/diameter ranges. It deliberately does not convert the legacy
`P/B/U/Z/E` hierarchy into the richer Julia MTG schema. Promotion of any
generated summary still requires the same provenance and redistribution review
as every other derived reference artifact.

Once AMAPSim.jl has generated a run manifest for the scientifically matched
case, compare only the hierarchy shared by both formats:

```sh
python3 reference/legacy/docker/compare_structures.py \
  /external/capture/plant-summary.json \
  /external/julia-run/run.toml \
  /external/comparison/structure-comparison.json
```

For a multi-plant Julia manifest, add `--plant-index N`. The command returns
zero only when the common plant, axis, growth-unit, zone, internode, and axis
state counts match. Its report explicitly excludes stage/clock interpretation,
random-draw parity, Julia-only hierarchy scales, and geometry comparison by
default. It does not make those unresolved equivalence claims implicitly.

After reconstructing every Julia internode, opt into the legacy-compatible
geometry summary when writing the run manifest:

```julia
build_geometry!(topology; parameters)
write_run_manifest("run.toml", model; include_geometry=true)
```

Then add an explicitly reviewed absolute tolerance to compare the legacy `E`
row tip-coordinate and top-diameter envelopes:

```sh
python3 reference/legacy/docker/compare_structures.py \
  /external/capture/plant-summary.json \
  /external/julia-run/run.toml \
  /external/comparison/structure-and-geometry-comparison.json \
  --geometry-absolute-tolerance 0.01
```

The tolerance is expressed in the model's coordinate and diameter units and
must be selected for the declared case; the tool supplies no scientific
default. This optional check compares complete/incomplete internode counts and
the minima and maxima of `XX`, `YY`, `ZZ`, and `Dia`. It still excludes
per-internode correspondence and meshes.

## Prerequisites

- Docker with amd64 emulation when the host is not x86-64 (Docker Desktop on
  Apple Silicon provides this);
- a local directory containing sibling `AMAPSTUDIO/` and
  `AMAPSTUDIO-source/` trees;
- enough external writable space for two copies of each case's outputs.

Set `AMAPSTUDIO_ROOT` to the parent of the two trees. The scripts contain no
machine-specific AMAPStudio path:

```sh
export AMAPSTUDIO_ROOT=/path/to/AMAPSTUDIO-parent
```

The expected paths below that root are:

```text
AMAPSTUDIO/ext/linux64/gaspp
AMAPSTUDIO-source/jeeb/trunk/samples/amapsim/
```

## Build

Build the image for the archived binary's architecture:

```sh
reference/legacy/docker/build_image.sh
```

The Dockerfile pins Debian 12 slim by digest:

```text
debian@sha256:7b140f374b289a7c2befc338f42ebe6441b7ea838a042bbd5acbfca6ec875818
```

It also pins the directly requested Debian packages to the amd64 versions
resolved on 2026-08-04: `binutils=2.40-2`, `file=1:5.44-3`,
`libxml2=2.9.14+dfsg-1.3~deb12u6`, and `python3=3.11.2-1+b1`.
The manifest records every installed package and version, including transitive
dependencies. An exact top-level version can eventually disappear from a live
Debian mirror; if that occurs, use a dated Debian snapshot without changing the
recorded versions silently.

Set `AMAPSIM_REFERENCE_IMAGE` to override the local image tag for both build
and execution.

## Run and repeat

The runner defaults to two independently staged runs. The output root must not
already exist, which prevents accidental overwrites:

```sh
reference/legacy/docker/run_case.sh \
  reference/legacy/cases/mod_rauh_age14_seed1.toml \
  /private/tmp/amapsim-reference/mod-rauh

reference/legacy/docker/run_case.sh \
  reference/legacy/cases/merisier_age20_seed1.toml \
  /private/tmp/amapsim-reference/merisier
```

Pass a third positive integer to change the run count. The byte-for-byte
comparison currently compares `run-1` and `run-2`; all requested runs are kept.

For each run, the container:

1. validates the case definition;
2. copies only the selected sample bundle from the read-only source mount into
   `/work/case` on a fresh writable tmpfs;
3. hashes every staged resource;
4. inspects `gaspp`, its core libraries, and the requested output plugins with
   `file`, `readelf`, and `ldd`;
5. runs `gaspp` from the staged directory with an explicit `.fpa`, age, seed,
   `-g`, `-gl`, `-a`, and output prefix;
6. validates output companions and format headers;
7. hashes every untouched raw output and writes `manifest.json` beside it.

## Security and write boundaries

Reference execution uses `--platform=linux/amd64`, `--network=none`,
`--read-only`, `--cap-drop=ALL`, `no-new-privileges`, a PID limit, and the host
user's numeric UID/GID. Both AMAPStudio trees and the case definition are
mounted read-only. Only two tmpfs mounts and the explicit external output
directory are writable. `LD_LIBRARY_PATH` is set explicitly to
`/amapstudio/ext/linux64`.

Each manifest also records the selected `/proc/self/mountinfo` entries,
effective UID/GID and capability mask, `NoNewPrivs` and seccomp status, visible
network interfaces, and cgroup PID limit so these runtime boundaries can be
audited rather than inferred only from the host script.

The external installation and source trees must still be treated as
read-only outside this harness. A successful run manifest records the exact
staged inputs; it does not authorize redistribution.

## Output layout

```text
OUTPUT_ROOT/
  comparison.json
  run-1/
    manifest.json
    stdout.log
    stderr.log
    harness_exit_status.txt
    raw/
      ... untouched gaspp outputs ...
  run-2/
    ...
```

Each manifest records the effective argv and shell rendering, raw `gaspp` exit
status, elapsed time, log hashes, Docker client/server versions, image name and
content ID/digest, requested platform, container architecture, kernel and C
library information, exact OS package inventory, `gaspp` hash, `file` and
`readelf` output, resolved libraries and hashes, every staged input hash, and
every raw output hash and size.

`comparison.json` compares raw output hashes only. If a file differs it records
both hashes and sizes plus the first differing byte offset and line number. It
also recognizes a sole MTG generation-timestamp difference, names that field,
and hashes the content after the timestamp line in memory. It is a separate
derived diagnostic and never rewrites either raw run. The comparison still
returns nonzero when the raw byte hashes differ, even if the only difference is
identified volatile metadata.

## Exit status and validation

The historical AMAPStudio integration reports that a successful `gaspp` run
may return status 1. This harness always preserves the raw status. Status 0 is
accepted only when all requested outputs, format checks, logs, and dependencies
validate. Status 1 is classified separately as
`success_with_validated_status_1` and is accepted under the same complete
validation. Every other combination fails. Status 1 is never translated to
success on its own.

LineTree validation requires non-empty `.lig`, `.brc`, and `.inf` companions
and the expected metadata fields in `.inf`. OPF validation requires an XML
declaration and `<opf` element. MTG validation requires the `FORM-A` `CODE` and
`CLASSES` headers.

## Compatibility evidence and provenance limits

An amd64 probe of the mounted runtime on 2026-08-04 reported `gaspp` as an ELF
64-bit x86-64 dynamically linked executable for Linux 2.6.24, with interpreter
`/lib64/ld-linux-x86-64.so.2` and build ID
`1cf45d88e4b6d6f93487095adc29cb2f5345f258`. Its direct archived dependencies
are `libVitisCore.so.0`, `libAmapSimMod.so.0`, and `libMIRScript.so.0`; standard
C, C++, math, dynamic-loader, and GCC runtime libraries resolve from the pinned
Debian base. The LineTree and MTG plugin closures also resolve from those two
sources. The OPF closure initially reported `libxml2.so.2 => not found`; the
pinned Debian `libxml2` package resolves it and its standard transitive closure.
Every actual run repeats and records this inspection before execution.

The bundled `gaspp` binary has not yet been tied to a specific legacy source
revision, so its source revision is recorded as unknown. These cases are newly
defined with explicit commands and seeds. They are not claimed to reproduce
the shipped `mod_Rauh_14.opf` or `merisier_20_1-1.mtg`; those archived outputs
lack a demonstrated complete command and binary provenance.

AMAPStudio inputs, binaries, plugins, symbols, and generated outputs must not
be committed or redistributed without explicit permission. Keep exploratory
results in `/private/tmp` or another external directory.

## Verification snapshot: 2026-08-04

The final local image was amd64 with content ID
`sha256:cae1ecaf847ab713472dc02d00414163ccec8a31b469465793f3748818d072cc`.
The mounted `gaspp` SHA-256 was
`8d768744edbd4677f96d27c723e34d4b104be81fb001797fa49bb0fe3c4c6603`.

Both `mod_rauh_age14_seed1` and `merisier_age20_seed1` were run twice in
fresh external directories. All four runs returned raw status 1 and were
classified `success_with_validated_status_1`: LineTree, OPF, and MTG outputs
were present, non-empty, and passed their format checks, logs contained no
known fatal marker, and no required library was missing.

For each case, five of six raw files were byte-identical. Only the MTG differed:
line 1 contains the wall-clock generation timestamp. The separate comparison
artifact identified that field, and the complete MTG content after line 1 was
byte-identical for each pair. The raw MTG files were preserved unchanged, so
the strict raw comparison correctly remained false and the wrapper returned
nonzero after preserving the successful runs.

Full content fingerprints of the AMAPStudio installation and source trees were
identical before and after all reference executions:

```text
AMAPSTUDIO         137491799153d2b3558255b7706155a2485b06d7310d5335f7a412ab78884395
AMAPSTUDIO-source  53b6bfbe637693d4e73cc363079741c4963e2d2e6d3f1c7a5e05bddeb6c83013
```

The compact, non-redistributable evidence fingerprints and classifications
from this verified capture are recorded in
`verification/2026-08-04.toml`. Complete manifests and raw outputs remain
external; the committed verification file is not a substitute for them when a
fixture is promoted.

## Add a case

Add a TOML file under `cases/` with:

```toml
case_name = "example_age10_seed1"
source_bundle = "relative/path/below/AMAPSTUDIO-source"
fpa = "example.fpa"
age = 10
seed = 1
output_modes = ["linetree", "opf", "mtg"]
output_prefix = "example_reference"
```

For a self-contained directory, omit `bundle_files` and every regular file is
staged. For a bundle sharing a directory with unrelated samples, add an exact
`bundle_files = [...]` list. Paths must be normalized relative paths, symlinks
are rejected, and the `.fpa` must be among the staged files.
