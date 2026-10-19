```@meta
CurrentModule = AMAPSim
```

# [A year of growth and daily light interception](@id yearly-light-coupling)

This tutorial couples a growing AMAPSim architecture to
[ArchimedLight](https://github.com/VEZY/ArchimedLight.jl). AMAPSim advances the
botanical structure, PlantGeom materializes its geometry, and ArchimedLight
computes intercepted and absorbed photosynthetically active radiation (PAR)
once per day. Like the ArchiCrop workflow that motivated the example, the
coupling passes a dated sequence of plant scenes and matching weather rows to
the light model.

The complete 365-day simulation is run only when regenerating the example
assets. Building this manual uses the reviewed outputs below and does **not**
rerun AMAPSim, ArchimedLight, or the video encoder.

```@raw html
<video
  style="display:block; width:min(100%,1000px); margin:1rem auto; border-radius:0.75rem;"
  autoplay muted loop playsinline controls preload="metadata"
  poster="assets/amapsim-archimedlight-year-poster.png"
  aria-label="A synthetic AMAPSim plant growing during 2023 with daily absorbed PAR computed by ArchimedLight">
  <source src="assets/amapsim-archimedlight-year.mp4" type="video/mp4">
</video>
```

!!! warning "A coupling demonstration, not a calibrated plant"
    The architecture is an authored synthetic branching fixture. Calendar day
    is mapped linearly to AMAPSim's virtual developmental coordinate, and the
    daily-mean PAR forcing is synthetic. The current AMAPSim geometry contains
    woody internodes but no explicit leaves. ArchimedLight reads that geometry;
    light does not feed back into growth in this example.

## The coupling boundary

One daily iteration has five explicit stages:

1. map the date to a target on AMAPSim's virtual developmental horizon;
2. call [`advance_to!`](@ref) to realize every botanical event due by that
   target;
3. rebuild PlantGeom geometry only when the architecture has changed;
4. initialize or update the ArchimedLight scene; and
5. call `run_light` with one daily weather interval and retain one result row.

AMAPSim and ArchimedLight deliberately do not assign meaning to each other's
time coordinates. The adapter owns the calendar-to-development mapping:

```julia
const DEVELOPMENT_START = 0.5
const DEVELOPMENT_END = 2.0
const GROWTH_START_DAY = 60
const GROWTH_END_DAY = 240

function development_target(date::Date)
    progress = clamp(
        (dayofyear(date) - GROWTH_START_DAY) /
        (GROWTH_END_DAY - GROWTH_START_DAY),
        0.0,
        1.0,
    )
    DEVELOPMENT_START +
        progress * (DEVELOPMENT_END - DEVELOPMENT_START)
end
```

This mapping keeps the plant at target `0.5` through day 60, advances it to
`2.0` by day 240, and then holds the mature synthetic architecture through the
end of the year. Those numbers illustrate an adapter contract; they are not a
phenological calibration.

## Define one daily light interval

Each ArchimedLight call receives a 24-hour interval whose PAR value is an
interval mean:

```julia
function daily_weather(date::Date)
    seasonal_cycle = sin(2π * (dayofyear(date) - 80) / 365)
    daily_mean_par = clamp(85.0 + 45.0 * seasonal_cycle, 35.0, 130.0)
    return (
        date=DateTime(date),
        step_duration=86400.0,
        latitude=43.61,
        Ri_PAR_f=daily_mean_par,
    )
end
```

The reviewed run uses eight sky sectors and a six-hour internal radiation
step. Scattering and toricity are disabled. This deliberately coarse setting
is sufficient to validate daily scene updates and unit flow while keeping the
one-off asset generation practical:

```julia
options = LightOptions(
    turtle_sectors=8,
    all_in_turtle=true,
    pixel_size=0.005,
    scattering=false,
    cache_radiation=true,
    toricity=false,
    radiation_timestep_minutes=360.0,
    radiation_input_semantics=:interval_mean,
    nir_interception=false,
)
```

Use finer angular and intra-day discretization, measured forcing, scattering,
and an explicit soil or canopy domain for a scientific application.

## Convert geometry units explicitly

AMAPSim's legacy geometry convention is centimetres; ArchimedLight scene
geometry is expressed in metres. The driver materializes each procedural
internode mesh and attaches a `0.01` transformation before assembling the light
scene. The full run checks that the resulting scene remains below a two-metre
sanity bound.

```julia
function materialize_metres!(root)
    centimetres_to_metres = PlantGeom.scale3(0.01)
    pending = Any[root]
    while !isempty(pending)
        node = pop!(pending)
        if PlantGeom.has_geometry(node)
            mesh_cm = PlantGeom.refmesh_to_mesh(node)
            node[:geometry] = PlantGeom.Geometry(
                ref_mesh=PlantGeom.RefMesh(
                    "amapsim_internode_$(node_id(node))",
                    mesh_cm,
                ),
                transformation=centimetres_to_metres,
            )
        end
        append!(pending, children(node))
    end
    root
end
```

The final reviewed architecture spans approximately 0.24 m horizontally and
0.73 m vertically, with about 0.0376 m² of modeled woody surface.

## Advance, update, and run

The full driver stores one `LightStepResult` and one compact summary per date.
It avoids rebuilding the light scene on days for which the architecture is
unchanged:

```julia
for date in Date(2023, 1, 1):Day(1):Date(2023, 12, 31)
    advance_to!(simulation, development_target(date))
    summary = compact_summary(topology)

    if geometry_signature(summary) != previous_signature
        build_geometry!(topology; parameters, internode_sides=8, cap_ends=true)
        scene = light_scene(topology, date)
        if light_simulation === nothing
            light_simulation = LightSimulation(scene, models; options)
        else
            update_scene!(light_simulation, scene)
        end
        previous_signature = geometry_signature(summary)
    end

    step = run_light(light_simulation, daily_weather(date))
    push!(steps, step)
end
```

In this deterministic fixture, geometry changes on four dates. ArchimedLight
still evaluates all 365 daily intervals, using the current scene and that
date's solar geometry and PAR forcing.

The retained daily summary makes the structural and radiative changes easy to
separate:

| Date | Axes | Developed internodes | Total internode length (cm) | Absorbed PAR (kJ day⁻¹) |
| --- | ---: | ---: | ---: | ---: |
| 1 January | 1 | 1 | 20.25 | 14.71 |
| 30 April | 3 | 2 | 40.25 | 49.98 |
| 29 June | 3 | 4 | 80.25 | 97.71 |
| 28 August | 3 | 6 | 120.25 | 103.97 |
| 31 December | 3 | 6 | 120.25 | 46.88 |

The sharp increases coincide with AMAPSim events that add intercepting
surface. The smoother change between events comes from the synthetic seasonal
PAR curve and solar geometry. After 28 August the architecture is fixed, so
the declining autumn and winter values isolate the forcing side of the
coupling.

## Reproduce the reviewed assets

The complete environment and driver are under `examples/yearly_light`. They
use the local AMAPSim checkout and registered dependencies. The reviewed
assets above retain their original provenance; a new run records the versions
actually resolved. Start a Kaimon Julia session with that directory as its
project, then run:

```julia
include("run.jl")
main()
```

For a quick four-date API, geometry, and video check:

```julia
include("run.jl")
main(smoke=true, render_video=true, output_dir=mktempdir())
```

The complete source is available in
[`examples/yearly_light/run.jl`](https://github.com/VEZY/AMAPSim.jl/blob/main/examples/yearly_light/run.jl),
with the synthetic parameter edits documented beside the input file.

## Inspect the retained evidence

The documentation package retains four outputs from the validated run:

- [daily architecture and absorbed-PAR summary](assets/amapsim-archimedlight-year-daily.csv);
- [poster frame](assets/amapsim-archimedlight-year-poster.png);
- [MP4 animation](assets/amapsim-archimedlight-year.mp4); and
- [run record with inputs, options, bounds, versions, and artifact hashes](assets/amapsim-archimedlight-year-run.toml).

Keep this separation in larger workflows: generate expensive results in an
auditable run, inspect them, and let the documentation consume immutable
artifacts. Continue with the [PlantSimEngine architecture model](@ref
architecture-model) for AMAPSim's runtime contract or [Plant input and
output](@ref plant-input-output) for persistent plant state.
