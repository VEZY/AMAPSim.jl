"""One ArchimedLight solve for leaf absorption and shoot growth in a Rubi stand."""
module CoffeeLightModel

using Dates: Hour
import ArchimedLight as AL
import MultiScaleTreeGraph as MTG
import PlantSimEngine as PSE

include(joinpath(@__DIR__, "coffee_phototropism.jl"))
import .CoffeePhototropism as C

# An illustrative hour of light sampled at each virtual age, with sun in the west.
const DEFAULT_FORCING = (
    duration=Hour(1), sun_azimuth_deg=270., sun_elevation_deg=45.,
    Ri_PAR_f=400., Ri_NIR_f=0., direct_fraction=0.65,
)

default_options() = AL.LightOptions(;
    turtle_sectors=6, all_in_turtle=false, pixel_size=0.002, toricity=false,
    scattering=false, nir_interception=false, cache_radiation=false,
    cache_pixel_table=false, include_sky_fraction=false,
)

function light_simulation(scene, options; interception_backend=:raster_cpu)
    # Wood still casts shadows. Only the small horizontal probes are transparent.
    models = AL.models_for(
        "coffee" => (
            "Leaf" => AL.translucent(par=0.15, nir=0.85),
            "*" => AL.translucent(par=0.20, nir=0.50),
        ),
        "apex" => ("Bud" => AL.virtual_sensor(),),
    )
    return AL.LightSimulation(scene, models; options, interception_backend)
end

function light_writer(sim, leaf_outputs)
    light = AL.ArchimedLightModel(sim;
        output_schema=(leaf_outputs..., :Ri_PAR_0_f, :light_vector))
    return PSE.ModelSpec(light; name=:archimed_light, on=PSE.One(scale=:Scene),
        outputs_to=(
            PSE.OutputTo(PSE.Many(scale=:Leaf, within=PSE.SceneScope()); vars=leaf_outputs),
            PSE.OutputTo(PSE.Many(scale=:Bud, within=PSE.SceneScope());
                vars=(:Ri_PAR_0_f, :light_vector)),
        ))
end

function solve(sim, forcing)
    writer = light_writer(sim, (:aPPFD,))
    # Bind by identity to this exact optical MTG, including both plants.
    runtime = PSE.CompositeModel(sim.scene.mtg; applications=(writer,), environment=forcing)
    PSE.run!(runtime; outputs=:none)
    return runtime
end

function readings(runtime, scene, tips; leaf_record=s -> (; aPPFD=s.aPPFD))
    measurements = Vector{NamedTuple}(undef, length(tips))
    leaves = NamedTuple[]
    serials = Int[]
    for root in MTG.children(scene.mtg)
        node = only(MTG.children(root))
        if MTG.symbol(node) === :Bud
            # The probe ordinal lives on the object root. The child carries
            # its optical status and has an unrelated scene-local MTG ID.
            i = root[:id]
            isassigned(measurements, i) && error("duplicate probe for tip $i")
            status = PSE.model_status(runtime, node)
            measurements[i] = merge(tips[i], (;
                par_total=status.Ri_PAR_0_f, light_vector=status.light_vector))
        elseif MTG.symbol(node) === :Leaf
            push!(serials, root[:id])
            status = PSE.model_status(runtime, node)
            push!(leaves, (; plant=root[:coffee_plant], organ_id=root[:coffee_organ],
                leaf_record(status)...))
        end
    end
    all(i -> isassigned(measurements, i), eachindex(tips)) || error("missing bud probe")
    # Newly attached leaves may follow older trees in the optical MTG.
    # Preserve the source traversal order for per-plant carbon reductions.
    issorted(serials) || (leaves = leaves[sortperm(serials)])
    return (; measurements, leaves)
end

"""
    run_example(; steps=8, forcing=DEFAULT_FORCING, options=default_options(),
                interception_backend=:raster_cpu, kwargs...)

Grow Rubi coffee trees under a direct and diffuse sky. Supply one forcing row
or a function `step -> row`. Each row describes the light sampled just before
growth. Its duration does not set the virtual age increment.
Set incident PAR through `Ri_PAR_f` in the forcing row and pixel size through
`options`. The `interception_backend` selector goes directly to ArchimedLight
for every new scene. Load the appropriate GPU package before requesting a
GPU backend. For four prescribed beams or a custom light model, use
`CoffeePhototropism.run_example` directly.

Each frame records the forcing, leaf `aPPFD` (μmol m⁻² s⁻¹) and bud measurements
of first-order incident PAR (`par_total`, W m⁻²) and its dimensionless mean
direction towards the sky (`light_vector`). Identify leaves by `(plant, organ_id)`
and buds by `(plant, bud_id)`. An optional `on_frame(plants, frame)` observer
receives the grown plants and the readings used for that increment. See
`CoffeePhototropism.run_example` for the growth parameters.
"""
function run_example(; forcing=DEFAULT_FORCING, options=default_options(),
                     interception_backend=:raster_cpu, on_frame=nothing, kwargs...)
    haskey(kwargs, :par) && throw(ArgumentError(
        "The four-beam par keyword is unavailable here. Set Ri_PAR_f in the forcing row."))
    haskey(kwargs, :pixel_size) && throw(ArgumentError(
        "Set pixel_size in the ArchimedLight LightOptions passed as options."))
    haskey(kwargs, :light_model) && throw(ArgumentError(
        "Use CoffeePhototropism.run_example to supply a custom light_model."))
    samples = NamedTuple[]
    function light_model(plants, tips, step)
        row = forcing isa NamedTuple ? forcing : forcing(step)
        scene = C.light_scene(plants, tips)
        sim = light_simulation(scene, options; interception_backend)
        runtime = solve(sim, row)
        result = readings(runtime, scene, tips)
        push!(samples, (; forcing=row, leaves=result.leaves))
        return result.measurements
    end
    observe(plants, frame) = on_frame(plants, merge(frame, last(samples)))
    run = C.run_example(; light_model, on_frame=isnothing(on_frame) ? nothing : observe, kwargs...)
    return (; run.plants, frames=merge.(run.frames, samples))
end

end # module
