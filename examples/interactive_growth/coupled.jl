"""Detached, bounded comparisons over the validated FPA ecophysiology graph."""
module AMAPSimCoupledGrowth

using AMAPSim
using PlantSimEngine
using Serialization
import MultiScaleTreeGraph as MTG
import PlantGeom

include("engine.jl")
const Engine = AMAPSimInteractiveGrowth
const GB = Engine.GB
include(joinpath(@__DIR__, "..", "ecophysiology", "fpa_growth.jl"))
const FPA = FPAGrowthExample

export Settings, State, DisplayFrame, RunResult, Comparison, preset
export run_comparison, compare!, cancel!, close!, select_frame

function _profile(value)
    value isa Union{Symbol,AbstractString} || throw(ArgumentError("profile must be Rauh or Merisier"))
    profile = Symbol(lowercase(strip(string(value))))
    profile in (:rauh, :merisier) || throw(ArgumentError("profile must be Rauh or Merisier"))
    return profile
end

"""The two explicit short cases qualified by the FPA coupling tests."""
function preset(profile=:rauh)
    name = _profile(profile)
    return name === :rauh ? (
        seed=1, steps=3, horizon=1.5, abundant_reserve_gC=10.0,
        limited_reserve_gC=0.3375, internode_mass_g=0.1, leaf_mass_g=0.05,
        construction_cost_gC_per_gDM=0.5,
    ) : (
        seed=1, steps=4, horizon=2.0, abundant_reserve_gC=1.0,
        limited_reserve_gC=0.0002875, internode_mass_g=0.0001,
        leaf_mass_g=0.00005, construction_cost_gC_per_gDM=0.5,
    )
end

function _number(value, name; positive=false)
    parsed = value isa AbstractString ? tryparse(Float64, strip(value)) : value
    parsed isa Real && !(parsed isa Bool) && isfinite(parsed) ||
        throw(ArgumentError("$name must be a finite number"))
    number = try
        Float64(parsed)
    catch
        throw(ArgumentError("$name must fit Float64"))
    end
    isfinite(number) && (positive ? number > 0 : number >= 0) ||
        throw(ArgumentError("$name must be finite and $(positive ? "positive" : "nonnegative")"))
    return number
end

function _integer(value, name, ::Type{T}) where {T<:Integer}
    parsed = value isa AbstractString ? tryparse(T, strip(value)) : value
    parsed isa Integer && !(parsed isa Bool) && 0 <= parsed <= typemax(T) ||
        throw(ArgumentError("$name must be a nonnegative integer fitting $T"))
    return T(parsed)
end

"""Immutable inputs. Horizons are virtual stages; each interval lasts one hour.

Reserves are gC, organ masses g dry matter and construction cost gC/g dry matter.
These are illustrative resource settings, not a species calibration. The high
budget is a reference setting: changing costs can also make that run limited.
"""
struct Settings
    profile::Symbol
    seed::UInt64
    steps::Int
    horizon::Float64
    abundant_reserve_gC::Float64
    limited_reserve_gC::Float64
    internode_mass_g::Float64
    leaf_mass_g::Float64
    construction_cost_gC_per_gDM::Float64

    function Settings(profile, seed, steps, horizon, abundant, limited, internode, leaf, cost)
        name = _profile(profile)
        checked_seed = _integer(seed, "seed", UInt64)
        checked_steps = _integer(steps, "steps", Int)
        1 <= checked_steps <= 8 || throw(ArgumentError("steps must be in 1:8"))
        endpoint = _number(horizon, "horizon"; positive=true)
        endpoint <= 2.0 || throw(ArgumentError("this comparison supports horizon <= 2"))
        high = _number(abundant, "reference reserve (gC)")
        low = _number(limited, "limited reserve (gC)")
        low <= high || throw(ArgumentError("limited reserve must not exceed reference reserve"))
        stem_mass = _number(internode, "internode dry mass (g)"; positive=true)
        leaf_mass = _number(leaf, "leaf dry mass (g)"; positive=true)
        coefficient = _number(cost, "construction cost (gC/gDM)"; positive=true)
        stem_cost, leaf_cost = stem_mass * coefficient, leaf_mass * coefficient
        isfinite(stem_cost) && stem_cost > 0 && isfinite(leaf_cost) && leaf_cost > 0 ||
            throw(ArgumentError("positive organ construction costs must fit Float64"))
        return new(name, checked_seed, checked_steps, endpoint, high, low,
            stem_mass, leaf_mass, coefficient)
    end
end

function Settings(profile=:rauh; seed=preset(profile).seed, steps=preset(profile).steps,
    horizon=preset(profile).horizon,
    abundant_reserve_gC=preset(profile).abundant_reserve_gC,
    limited_reserve_gC=preset(profile).limited_reserve_gC,
    internode_mass_g=preset(profile).internode_mass_g,
    leaf_mass_g=preset(profile).leaf_mass_g,
    construction_cost_gC_per_gDM=preset(profile).construction_cost_gC_per_gDM)
    return Settings(profile, seed, steps, horizon, abundant_reserve_gC,
        limited_reserve_gC, internode_mass_g, leaf_mass_g, construction_cost_gC_per_gDM)
end

struct DisplayFrame
    step::Int
    horizon::Float64
    physical_seconds::Float64
    mesh::Any
    face_to_node::Vector{Int}
    node_count::Int
    leaf_count::Int
    ledger::NamedTuple
end

"""Only numerical history, detached display buffers and serialized RNG survive."""
struct RunResult
    frames::Vector{DisplayFrame}
    architecture_rng::Vector{UInt8}
    source_sha256::String
end

struct Comparison
    settings::Settings
    abundant::RunResult
    limited::RunResult
    generation::Int
end

mutable struct State
    settings::Settings
    comparison::Union{Nothing,Comparison}
    selected_index::Int
    generation::Int
    busy::Bool
    closed::Bool
    cancel_requested::Bool
end

State(; settings=Settings()) = State(settings, nothing, 0, 0, false, false, false)

function _ledger(setup, reserve)
    status = only(model_objects(setup.model; scale=:Plant)).status
    residual = reserve + status.credited_carbon_supply_gC - status.remaining_carbon_gC -
        status.spent_carbon_gC - status.paid_carbon_loss_gC
    isapprox(residual, 0.0; atol=1e-10, rtol=0.0) ||
        throw(ArgumentError("the carbon balance does not close"))
    return (
        initial_reserve_gC=Float64(reserve),
        positive_net_gC=Float64(status.credited_carbon_supply_gC),
        negative_net_gC=Float64(status.paid_carbon_loss_gC),
        construction_gC=Float64(status.spent_carbon_gC),
        reserve_gC=Float64(status.remaining_carbon_gC),
        balance_residual_gC=Float64(residual),
        allocations=length(status.allocation_history),
        deferred_attempts=status.deferred_growth_count,
    )
end

function _capture(setup, step, reserve)
    # Display reconstruction receives no live botanical tree or architecture RNG.
    detached = deepcopy(setup.topology.scene)
    AMAPSim.build_geometry!(detached; parameters=setup.parameters,
        rng=AMAPSim.stochastic_stream(setup.provider.geometry_seed, :dynamic_geometry),
        internode_sides=setup.provider.internode_sides,
        cap_ends=true, organ_prototypes=deepcopy(setup.provider.organ_prototypes))
    nodes = MTG.traverse(detached, identity)
    drawable = any(PlantGeom.has_geometry, nodes)
    merged = drawable ? PlantGeom.build_merged_mesh_with_map(detached) :
        (Engine.empty_mesh(), Int[])
    mesh, owners = Engine.display_buffers(merged)
    length(owners) == length(GB.faces(mesh)) || error("display face owner map mismatch")
    status = only(model_objects(setup.model; scale=:Plant)).status
    return DisplayFrame(step, Float64(status.development_time),
        step * setup.physical_step_seconds, mesh, owners, length(nodes),
        count(node -> MTG.symbol(node) === :Leaf, nodes), _ledger(setup, reserve))
end

_rng_bytes(rng) = let buffer=IOBuffer()
    serialize(buffer, copy(rng))
    take!(buffer)
end

function _cancelled(cancelled)
    yield()
    return cancelled()
end

function _run_case(settings, reserve, cancelled)
    _cancelled(cancelled) && return nothing
    organs = (
        Internode=(potential_dry_mass_g=settings.internode_mass_g,
            construction_cost_gC_per_gDM=settings.construction_cost_gC_per_gDM),
        Leaf=(potential_dry_mass_g=settings.leaf_mass_g,
            construction_cost_gC_per_gDM=settings.construction_cost_gC_per_gDM),
    )
    setup = FPA.scenario(settings.profile; seed=settings.seed, steps=settings.steps,
        horizon=settings.horizon, initial_reserve_gC=reserve, organs)
    _cancelled(cancelled) && return nothing
    simulation = PlantSimEngine.run!(setup.model; steps=0, outputs=:none)
    frames = DisplayFrame[_capture(setup, 0, reserve)]
    for step in 1:settings.steps
        _cancelled(cancelled) && return nothing
        PlantSimEngine.step!(simulation)
        _cancelled(cancelled) && return nothing
        push!(frames, _capture(setup, step, reserve))
    end
    _cancelled(cancelled) && return nothing
    status = only(model_objects(setup.model; scale=:Plant)).status
    return RunResult(frames, _rng_bytes(status.rng), setup.mapping.source_sha256)
end

"""Compute fresh independent runs. Cancellation discards the incomplete pair.

Each result retains at most nine detached frames. Selecting one later performs
no growth, geometry reconstruction, file I/O or random draw.
"""
function run_comparison(settings::Settings; generation=1, cancelled=() -> false)
    abundant = _run_case(settings, settings.abundant_reserve_gC, cancelled)
    abundant === nothing && return nothing
    limited = _run_case(settings, settings.limited_reserve_gC, cancelled)
    limited === nothing && return nothing
    _cancelled(cancelled) && return nothing
    return Comparison(settings, abundant, limited, generation)
end

"""Publish a complete pair atomically; rejected, failed or stale work preserves history."""
function compare!(state::State, settings::Settings=state.settings;
    cancelled=() -> false, runner=run_comparison)
    state.closed && throw(ArgumentError("the comparison is closed"))
    state.busy && throw(ArgumentError("only one comparison may run at a time"))
    original_generation = state.generation
    next_generation = original_generation + 1
    state.busy = true
    state.cancel_requested = false
    stale() = state.closed || state.cancel_requested ||
        state.generation != original_generation || cancelled()
    try
        candidate = runner(settings; generation=next_generation, cancelled=stale)
        candidate === nothing && return nothing
        stale() && return nothing
        candidate isa Comparison || throw(ArgumentError("runner must return a complete Comparison"))
        candidate.generation == next_generation || return nothing
        candidate.settings == settings || throw(ArgumentError("comparison settings do not match the request"))
        length(candidate.abundant.frames) == length(candidate.limited.frames) == settings.steps + 1 ||
            throw(ArgumentError("comparison must contain both complete histories"))
        candidate.abundant.source_sha256 == candidate.limited.source_sha256 ||
            throw(ArgumentError("comparison sources differ"))
        state.settings = settings
        state.comparison = candidate
        state.generation = next_generation
        state.selected_index = length(candidate.abundant.frames)
        return candidate
    finally
        state.busy = false
    end
end

"""Request cooperative cancellation without discarding the last complete pair."""
cancel!(state::State) = (state.cancel_requested=true; nothing)

function select_frame(state::State, index::Integer)
    state.closed && throw(ArgumentError("the comparison is closed"))
    state.comparison === nothing && throw(ArgumentError("run a comparison first"))
    !(index isa Bool) && 1 <= index <= length(state.comparison.abundant.frames) ||
        throw(ArgumentError("capture index is outside the retained comparison"))
    state.selected_index = Int(index)
    return (abundant=state.comparison.abundant.frames[index],
        limited=state.comparison.limited.frames[index])
end

function close!(state::State)
    state.cancel_requested = true
    state.closed = true
    state.comparison = nothing
    state.selected_index = 0
    return nothing
end

end # module AMAPSimCoupledGrowth
