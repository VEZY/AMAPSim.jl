# AMAPSim.jl

AMAPSim.jl is a Julia implementation of the AMAPSim plant architecture model,
built around PlantSimEngine, MultiScaleTreeGraph, and PlantGeom.

Start with [your first plant](https://vezy.github.io/AMAPSim.jl/first-plant.html), then
[read a coffee tree](https://vezy.github.io/AMAPSim.jl/read-coffee.html),
[calibrate a model from a field sheet](https://vezy.github.io/AMAPSim.jl/calibrate.html),
[record a plant in the field](https://vezy.github.io/AMAPSim.jl/field.html) and
[build its branching orders](https://vezy.github.io/AMAPSim.jl/axes.html).
The [AMAPSim guide](https://vezy.github.io/AMAPSim.jl/) includes
[growth sequences](https://vezy.github.io/AMAPSim.jl/gallery.html), a searchable
catalogue of FPA laws and worked calibration examples. Explore 818 historical
drawings and ten procedural shapes in the
[PlantGeom mesh library](https://vezy.github.io/AMAPSim.jl/meshes.html)
or [build the guide locally](docs/README.md).

The [project roadmap](ROADMAP.md) distinguishes implemented features from the
remaining legacy-parity, performance, interface, and coupling work. It replaces
the superseded temporary plans, which have been removed from the repository.

To select actual leaves or inflorescences in the MTG, give the lateral
programs botanical names when generating the plant.

```julia
using AMAPSim
file = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "mod_Rauh.fpa")
profile = joinpath(pkgdir(AMAPSim), "examples", "organs", "rauh.toml")
tree = generate_plant(file; stage=2, seed=1, product_symbols=profile)
only(summary_table(tree)).leaf_count # 54
```

The [worked example](https://vezy.github.io/AMAPSim.jl/50-topology.html#inspecting-products)
shows how the same tree retains its historical C++ element counts.
Omit `product_symbols` to read the raw FPA alone.

An experimental [native arena engine](dev/native/README.md) reaches 0.22–1.16×
the C++ CPU time on four original Rauh/Merisier workloads, with equivalent
architecture and analytic geometry. It removes MTG/PSE from the growth loop;
the public runtime remains the default while ecosystem boundaries are integrated.
See the [qualified measurements](dev/evidence/native-originals-2026-10-28/README.md).
The experimental [PSE boundary](dev/native/PSE.md) exposes native entities only
when declared models select their mapped scales, with native properties supplied
on demand.

The optional [interactive example](examples/interactive_growth/README.md) shows
progressive Rauh/Merisier growth and a small FPA editor: compare length/diameter
edits at the same seed and horizon, then save a reproducible parameter patch.

The package is under active implementation. Its current API reads and validates
version-2 AMAPSim parameter files while preserving their legacy positional
indices, source values, and file hash:

```julia
using AMAPSim

parameters = read_parameters("my_species.fpa")
parameters.initialization.maximum_age
parameters.axis.growth.local_growth_rhythm(physiological_age)
```

Parameter curves use explicit previous-step or linear interpolation with flat
endpoint behavior. The complete positional mapping is available to model
implementers through `AMAPSim.Modeling.legacy_parameter_schema()`.

`using AMAPSim` imports only the concise plant-composition, generation,
inspection, geometry, and exchange API. Researchers implementing or testing
the underlying parameter, stochastic, event, developmental, or geometry
kernels can opt into the second tier explicitly:

```julia
using AMAPSim
using AMAPSim.Modeling
```

The shortest public workflow reads parameters and generates directly to the
requested legacy developmental horizon:

```julia
using AMAPSim

parameters = read_parameters("my_species.fpa")
plant = generate_plant(parameters; stage=20, seed=42)
write_plant("plant.mtg", plant)

build_geometry!(plant)
write_plant("plant.opf", plant)
```

`plant.topology`, `plant.model`, and `plant.simulation` are the ordinary
MultiScaleTreeGraph and PlantSimEngine objects, not a second hidden runtime.
Here `stage` is AMAPSim's legacy virtual developmental horizon. It is not days,
degree-days, physiological age, or a calibrated phenological stage.

The optional application delegates to the same functions from its separate
environment:

```sh
julia --project=app app/amapsim.jl my_species.fpa 20 \
  --seed 42 --format mtg --output plant.mtg --manifest run.toml
```

The implemented simulation path covers initial proleptic dormancy, preformed
and neoformed apical growth, apical mortality and axis limits, and immediate,
delayed, cycle-delayed, traumatic, and reiterative branching for the
corresponding legacy modes. A simulation is composed and run through
PlantSimEngine:

```julia
using PlantSimEngine: run!

topology = build_initial_topology(parameters)
model = build_model(
    topology;
    development_increment=0.25,
    parameters=parameters,
    seed=42,
)
run!(model; steps=10, outputs=:none)
```

`development_increment` is deliberately required. It advances the same legacy
virtual coordinate during one outer PlantSimEngine execution; an optional
physical-time coupling must supply and document any calendar or thermal
mapping. Multi-plant simulations can use
`coordinate_plants=true` to process private plant queues in one global
chronological order, with explicit `after_event_calls` when a PlantSimEngine
model must observe or modify the scene between those events. A PlantGeom
reconstruction bridge builds tapered internode geometry. MTG preserves the
complete structural, state, provenance, and reconstruction attributes, while
standalone OPF 2.0 embeds the reconstructed mesh for exchange and visualization.
A single native OPF `Scene` can contain several plants; this does not require an
OPS bundle:

```julia
build_geometry!(topology; parameters)
coordinates = geometry_table(topology)
plant_path = write_plant("plant.mtg", topology)
opf_path = write_plant("plant.opf", topology)
write_run_manifest(
    "run.toml",
    model;
    outputs=(plant_path, opf_path),
    include_geometry=true,
)
```

Parameterized initialization retains the historical truncated-node values on
an internal runtime scaffold. Because the legacy seed itself contains no
developed geometric organ, reconstruction, `geometry_table`, geometry
manifests, and OPF meshes start with the first geometric Internode or Leaf
created by development. Each developmental program declares the botanical
symbol of its realized product through `organ_symbol`; existing and unresolved
legacy programs retain the compatible `:Internode` default. The ordinary
developmental event creates that product below its realized `Phytomer` and
registers it with PlantSimEngine in the same transaction. A `Leaf` therefore
owns its node, state, provenance, and reconstructed mesh directly. The symbol
declares identity only: geometry, lifecycle, physiology, arrangement, and
multiplicity still require their own explicit configuration.

This parameter-aware reconstruction applies the supported insertion and
mechanical-bending laws and persists their realized attributes for a later
`build_geometry!(topology)` call. Source insertion mode 8 additionally requires
an explicit plant-level light vector, for example
`light_direction=(0.0, 0.0, 100.0)` to select the untouched legacy default.
AMAPSim does not infer this directional signal from PlantMeteo or from a
generated plant's simulation environment.

Load a Makie backend such as CairoMakie and call `plantviz(topology)` or
`plantviz(result)`. AMAPSim re-exports PlantGeom's function and adds both
methods when Makie loads.

AMAPSim reconstructs insertion modes 1 through 9 on the primary axis and
lateral branches. Mode 9 shares the rotation of mode 1 and adds a radial
offset for laterals with a nonzero nominal insertion angle.
A 90° target keeps a vertical stem upright. A small tilt defines the
azimuth, so branch positions can differ from older reconstructions.
If light interception or growth depends on those positions, reload the
original FPA file, regenerate the plant and repeat those calculations.
A parameter-free rebuild reuses the original insertion frames stored
in the MTG.

## Which results can I reproduce?

Keep the input file, development stage, sampler and seed together.
The workshop starts with historical LP64 sampling. The public Julia
generator uses `Xoshiro` by default. Even with the same seed, those two
samplers can give different branches.

The [stage-two comparison](dev/parity/KNOWN_DIFFERENCES.md#stage-two-release-comparison)
replays recorded C++ inputs for 195 Rauh and 105 Merisier internodes.
Growth decisions, lengths and diameters agree within the stated checks.
Some branch positions and orientations differ. The
[validation guide](docs/src/70-validation.md) explains the two Merisier
parameter files, the older trees, and how to interpret the counts.
These historical examples check the implementation. For a calibration
using measurements, see the [Rubi coffee tutorial](docs/src/54-coffee-calibration.md).

If you used an earlier development version, rerun growth from the original
FPA whenever the maximum axis age (`rtmaxetap`) can evaluate to a fraction
or exceed 9,999. This includes Merisier. Interpolation can produce a
fraction even if every value in the file is an integer.

Rebuild stochastic geometry and rerun calculations that depend on it,
including light interception. With Xoshiro, each lateral axis and each
sympodial transition now has its own random stream. This can change the
orientation of a branch even for a single reconstruction. Use the same
geometry stream for [previews during growth](docs/src/first-plant.md#preview-a-tree).

The hermetic Julia suite also consumes twelve self-contained hashed synthetic
fixtures. Together they pin exact unbranched, forced-immediate Markov and
semi-Markov, forced-delayed, cycle-delayed, traumatic, initial-dormancy, and
progressive-pruning event traces, plus an unrealized test without an internode
and deterministic mortality followed by total pruning. An independent
two-plant scene additionally pins derived seeds and proves each plant's trace,
summary, and local topology are unchanged when the other is present. A coupled
two-plant scene pins the global interleaving and an explicit after-event
PlantSimEngine modifier that observes updated state and injects a deterministic
target-plant event. Each case is explicitly algorithmic and non-calibrated.
Current raw legacy OPF files leave some axis ages unobserved and do not record
branch mechanism, so neither is inferred. See the documentation for the
current workflow and exact unsupported-feature boundary.
