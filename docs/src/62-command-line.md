# [Command-line application](@id command-line-application)

AMAPSim includes an optional application for inspecting species profiles,
querying organ models and generating one plant. The application declares
ArgParse and JSON in `app/Project.toml`. From the repository root, install the
application environment and inspect the help.

```sh
julia --project=app -e 'using Pkg; Pkg.develop(PackageSpec(path=pwd())); Pkg.instantiate()'
julia --project=app app/amapsim.jl --help
```

## Species profiles and model discovery

These queries run without generating a plant. Start with an organ name,
then use a versioned model reference from the returned list.

```sh
julia --project=app app/amapsim.jl models
julia --project=app app/amapsim.jl models Leaf
julia --project=app app/amapsim.jl models Internode
julia --project=app app/amapsim.jl describe AMAPSim.RankedBlade@1
julia --project=app app/amapsim.jl describe AMAPSim.AxillaryEar@1
julia --project=app app/amapsim.jl inspect examples/profiles/maize.toml
julia --project=app app/amapsim.jl validate examples/profiles/maize.toml
```

| Command | JSON `result` |
| --- | --- |
| `models [ORGAN]` | Array of model references, optionally filtered by organ |
| `describe MODEL` | Description of an exact reference from `models`, including its version |
| `inspect PROFILE.toml` | Architecture source, product roles, effective values, units and provenance |
| `validate PROFILE.toml` | `true` if `AMAPSim.validate_profile` succeeds |

For maize, inspect `result.parameters`. The row with the path
`organs.Leaf.shape.lengths_m` gives blade lengths in metres, ordered from
the base. Its `origin` and `source` document how these values were obtained.
The row for `organs.Ear.ear.ear_rank` identifies an assumed attachment at
rank 11. Use `describe` to check the model's organ, slot, parameter types,
units and bounds before editing.

The same commands work for the other profiles. Use `models Infructescence`
to find the oil palm cluster model and `models Axis` to find the branch
posture model shared by coffee and cacao.

```sh
julia --project=app app/amapsim.jl inspect examples/profiles/oil.toml
julia --project=app app/amapsim.jl describe AMAPSim.BranchPosture@1
julia --project=app app/amapsim.jl inspect examples/profiles/coffee.toml
julia --project=app app/amapsim.jl inspect examples/profiles/cacao.toml
```

The queries are read-only. Edit a copy of the TOML alongside its architecture
file and update the provenance for every changed field. Run `validate` again
before generation. See [single-plant profiles](@ref single-plant-profiles)
for programmatic edits with `with_parameter` and the model combinations
accepted in each slot.

Use the command name first. Add `--help` for text help on one command. The
queries return JSON by default. Generation uses the same protocol with
`--json`. On success, read one object from stdout. For example, validating
the maize profile returns

```json
{"ok":true,"command":"validate","result":true}
```

On failure, check the nonzero exit code and read a diagnostic from stderr.
For example, calling `inspect` without a profile returns exit code 2.

```json
{"ok":false,"command":"inspect","error":{"code":"usage_error","message":"required argument PROFILE.toml was not provided","hint":"usage: amapsim inspect [--json] PROFILE.toml"}}
```

The `error.code` field distinguishes `usage_error` (2) from `workflow_error`
(1). Use the message and hint for human feedback. Their wording can change.
When AMAPSim issues a warning, the response also includes a `warnings` string.
For example, a missing drawing may lead to default organ geometry.

## Generate a plant

```text
amapsim PARAMETER_FILE STAGE [options]
```

`STAGE` is a nonnegative integer target on AMAPSim's legacy virtual
developmental coordinate. It is not calendar time, thermal time, physiological
age, or calibrated phenology.

A version-2 species profile points to a local `.fpa` file or `.axis.toml`
project relative to the profile's directory. Keep the referenced files
together when copying an example.

```sh
julia --project=app app/amapsim.jl examples/profiles/maize.toml 10 \
  --seed 2026 --format mtg --output maize.mtg --manifest maize-run.toml --json
```

The response has `command` set to `generate`. Its `result.plant` and
`result.manifest` fields contain absolute paths. The latter is `null` when
`--manifest` is omitted. Without `--json`, generation prints plain text paths.

!!! compat "This is not the historical `gaspp` interface"
    The application writes only native MTG and standalone embedded OPF 2.0.
    It does not expose linked OPS packages, LineTree, NatFX, compiled module or
    output-plugin loading, or the historical output-step flags. A repeated Julia
    seed is deterministic within AMAPSim.jl but does not promise the same random
    stream as the archived C++ generator. See [Legacy command-line and plugin
    boundaries](@ref legacy-boundaries) for the complete mapping and known
    numerical differences.

## MTG and OPF examples

To keep the simulated architecture of an oil palm and the profile used for
the run, request MTG and a manifest.

```sh
julia --project=app app/amapsim.jl examples/profiles/oil.toml 10 \
  --seed 2026 \
  --format mtg \
  --output oil.mtg \
  --manifest oil-run.toml
```

For native coffee geometry in a standalone embedded OPF file, use stage 3
of the example scenario.

```sh
julia --project=app app/amapsim.jl examples/profiles/coffee.toml 3 \
  --seed 2026 \
  --format opf \
  --output coffee.opf \
  --manifest coffee-run.toml \
  --internode-sides 8
```

OPF generation calls [`build_geometry!`](@ref) before [`write_plant`](@ref).
The maize, coffee and cacao profiles export the native reconstruction used
by `geometry_table`. The extra display meshes in
`profile_geometry(p; detailed=true)`, such as the maize ear and tassel, are
absent from OPF.
Oil palm and coconut have detached pinnate crowns. Their OPF requests fail
with exit code 1. Use MTG for their architectural state and
`profile_geometry(p)` in Julia for the crown.

Existing FPA commands still work, for example
`julia --project=app app/amapsim.jl species.fpa 20 --seed 1 --format mtg`.
Insertion mode 8 requires an explicit vector such as
`--light-direction 0 0 100`. The `--cap-ends` flag requests capped internode
meshes.

## Arguments and publication behavior

| Argument | Meaning |
| --- | --- |
| `PARAMETER_FILE` | version-2 `.fpa` parameter file or species profile in TOML |
| `STAGE` | nonnegative integer legacy developmental horizon |
| `--seed N` | deterministic nonnegative seed; default `1` |
| `--format mtg\|opf` | output dialect; default `mtg` |
| `--output PATH` | explicit plant path |
| `--manifest PATH` | optional deterministic TOML run manifest |
| `--position X Y Z` | plant coordinates in centimetres |
| `--light-direction X Y Z` | explicit light vector for insertion mode 8 |
| `--internode-sides N` | OPF internode mesh sides; default `8` |
| `--cap-ends` | cap OPF internode meshes |
| `--overwrite` | replace existing selected destinations |
| `--json` | report generation paths or diagnostics as JSON |

Without `--output`, the application writes
`<parameter>_<stage>_<seed>.<format>` in the current directory. Output and
manifest destinations are checked before generation, must use existing parent
directories, and must be different paths. Publication retains the
same-directory temporary-file behavior and overwrite protection of
[`write_plant`](@ref) and [`write_run_manifest`](@ref); it does not coordinate
concurrent writers.

## Exit codes and architecture boundary

| Code | Meaning |
| --- | --- |
| `0` | help, query or generation completed successfully |
| `1` | profile, model, parameter, generation, geometry or publication failure |
| `2` | command-line syntax or type error |

The application calls [`generate_plant`](@ref), [`build_geometry!`](@ref),
[`write_plant`](@ref), and [`write_run_manifest`](@ref). It contains no event
loop or botanical simulation logic. Its tests cover help, parsing, stable exit
codes, deterministic naming and seeds, MTG and OPF end-to-end generation,
manifests, overwrite behavior, failures, and the absence of Makie from the
loaded core graph. The help text also pins the physical-time, output-format,
linked-OPS, legacy-writer, and compiled-plugin boundaries above. Relocatable
standalone packaging remains a later decision.
