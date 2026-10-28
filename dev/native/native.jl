"""
Experimental native AMAPSim architecture engine.

This development module keeps MTG/PSE materialization outside growth. It uses
source-compatible native LP64 sampling and retains an independent geometry
parameter table so repeated geometry updates use the qualified source precision.
The ordinary AMAPSim package runtime remains the default.
"""
module NativeAMAP
import AMAPSim
include("core.jl")
include("parameters.jl")
include("engine.jl")
include("geometry_primitives.jl")
include("geometry_scalars.jl")
include("geometry_bending.jl")
include("geometry.jl")
include("random.jl")
include("legacy_parameters.jl")

export NativeModel, simulate, advance_to!, geometry!, observations

"""Owned native arenas and their source-precision analytic-geometry parameters."""
struct NativeModel{P,G}
    plant::P
    geometry_parameters::G
end

function NativeModel(parameters; seed::Integer=1)
    growth = NativeAMAPScientificCore.compile_parameters(parameters)
    geometry = NativeAMAPLegacyParameters.compile_parameters(parameters)
    plant = NativeAMAPPlantEngine.initialize(growth,
        NativeAMAPLegacyRNG.ObservedRNG(seed); compiled=true)
    return NativeModel(plant, geometry)
end
NativeModel(fpa::AbstractString; kwargs...) =
    NativeModel(AMAPSim.read_parameters(fpa); kwargs...)

"""Recompute native analytic cones and all three placement-frame vectors."""
function geometry!(model::NativeModel)
    NativeAMAPPlantEngine.geometry!(model.plant;
        geometry_parameters=model.geometry_parameters,
        geometry_draws=NativeAMAPLegacyRNG.geometry_draws(model.plant))
    return model
end

"""Advance the actual event queue and optionally refresh analytic geometry."""
function advance_to!(model::NativeModel, horizon::Real;
    geometry::Bool=true, max_events::Integer=10_000_000)
    NativeAMAPPlantEngine.advance_to!(model.plant, horizon; max_events=max_events)
    geometry && geometry!(model)
    return model
end

"""Construct a fresh model, advance growth and retain its analytic geometry."""
function simulate(input, horizon::Real; seed::Integer=1,
    geometry::Bool=true, max_events::Integer=10_000_000)
    model = NativeModel(input; seed=seed)
    return advance_to!(model, horizon; geometry=geometry, max_events=max_events)
end

"""Export final scientific observations; serialization is outside engine clocks."""
observations(model::NativeModel; kwargs...) =
    NativeAMAPPlantEngine.observations(model.plant; kwargs...)
end
