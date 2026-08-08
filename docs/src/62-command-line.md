# [Command-line application](@id command-line-application)

AMAPSim includes an optional command-line application for one-plant generation.
ArgParse belongs only to `app/Project.toml`; it is not a core AMAPSim
dependency. From a repository checkout, provision the pinned development graph
and inspect the help:

```sh
julia --project=. dev/setup.jl --core-only --app
julia --project=app app/amapsim.jl --help
```

The basic form is:

```text
amapsim PARAMETER_FILE STAGE [options]
```

`STAGE` is a nonnegative integer target on AMAPSim's legacy virtual
developmental coordinate. It is not calendar time, thermal time, physiological
age, or calibrated phenology.

## MTG and OPF examples

Write the complete restart-oriented architecture and a deterministic manifest:

```sh
julia --project=app app/amapsim.jl species.fpa 20 \
  --seed 1 \
  --format mtg \
  --output plant.mtg \
  --manifest run.toml
```

Write standalone embedded OPF geometry instead:

```sh
julia --project=app app/amapsim.jl species.fpa 20 \
  --seed 1 \
  --format opf \
  --output plant.opf \
  --manifest run.toml \
  --internode-sides 8
```

OPF generation calls [`build_geometry!`](@ref) before [`write_plant`](@ref).
Insertion mode 8 requires an explicit vector such as
`--light-direction 0 0 100`; this preserves the historical default as a
visible caller choice. `--cap-ends` requests capped internode meshes.

## Arguments and publication behavior

| Argument | Meaning |
| --- | --- |
| `PARAMETER_FILE` | version-2 `.fpa` parameter file |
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

Without `--output`, the application writes
`<parameter>_<stage>_<seed>.<format>` in the current directory. Output and
manifest destinations are checked before generation, must use existing parent
directories, and must be different paths. Publication retains the atomic
per-file behavior and overwrite protection of [`write_plant`](@ref) and
[`write_run_manifest`](@ref).

## Exit codes and architecture boundary

| Code | Meaning |
| --- | --- |
| `0` | help or generation completed successfully |
| `1` | parameter, generation, geometry, or publication failure |
| `2` | command-line syntax or type error |

The application calls [`generate_plant`](@ref), [`build_geometry!`](@ref),
[`write_plant`](@ref), and [`write_run_manifest`](@ref). It contains no event
loop or botanical simulation logic. Its tests cover help, parsing, stable exit
codes, deterministic naming and seeds, MTG and OPF end-to-end generation,
manifests, overwrite behavior, failures, and the absence of Makie from the
loaded core graph. Relocatable standalone packaging remains a later decision.
