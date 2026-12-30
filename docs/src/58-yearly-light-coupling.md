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

AMAPSim generates geometry in centimetres. The radiative scene uses metres.
Declare the source unit at insertion so PlantGeom composes the conversion
with each existing transformation and keeps the original procedural geometry
until scene assembly. The live botanical tree stays in centimetres.

```julia
using Unitful

plant = LightGeometry.detached_plant(topology.plant)
scene = make_scene(domain=(-1.0, -1.0, 1.0, 1.0)) do builder
    add_plant!(builder, plant; group="amapsim", id=1, geometry_length_unit=u"cm")
end
```

The example imports `LightGeometry` from `examples/ecophysiology/light_geometry.jl`.
The helper copies the selected plant with `deepcopy(plant)`. On older
MTG versions it also detaches the copy from its parent. The full run checks
that the resulting scene remains below a two-metre sanity bound.

The final architecture spans approximately 0.61 m horizontally and
0.48 m vertically, with about 0.0376 m² of modeled woody surface.
The camera uses the combined bounds of all growth stages so that you can
compare their sizes on a fixed scale.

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
| 1 January | 1 | 1 | 20 | 18.67 |
| 30 April | 3 | 2 | 40 | 52.14 |
| 29 June | 3 | 4 | 80 | 103.05 |
| 28 August | 3 | 6 | 120 | 136.04 |
| 31 December | 3 | 6 | 120 | 102.00 |

The jumps on 30 April, 29 June and 28 August coincide with new internodes.
After 28 August the architecture stays fixed. Look at 25–26 September.
Incident PAR drops from 80.75 to 79.98 W m⁻² while absorbed energy rises
from 158.19 to 176.09 kJ per day. The eight sky sectors receive different
shares of the light as the sun moves, and the same branches present different
areas to each direction. The coarse angular and time steps make this change
abrupt. Check the scene update dates before interpreting a jump as growth.

## Run the annual example

The table, plot and video come from the same run with ArchimedLight 0.4.0
and PlantGeom 0.21.1. The current example accepts ArchimedLight 0.4.1 or
later in the 0.4 series and 0.5.x. Version 0.5 changes the rasterization
and defaults to `area_ratio=false`, so a new run may give different PAR
values. [Install AMAPSim](@ref install-amapsim) in Julia 1.12 or later.

The annual run records a checksum of its own `Manifest.toml`. Use a
temporary copy of the installed package so Julia can create that file
alongside the script and keep its relative dependencies intact.

```julia
import Pkg
using AMAPSim
work = joinpath(mktempdir(), "AMAPSim")
cp(pkgdir(AMAPSim), work)
example = joinpath(work, "examples", "yearly_light")
Pkg.activate(example)
Pkg.instantiate()
```

Load the script in the same session. Write the results to a folder
you want to keep.

```julia
include(joinpath(example, "run.jl"))
main(output_dir=joinpath(pwd(), "yearly-light-results"))
```

For a quick four-date check including video, replace the last line with
the following call.

```julia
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
