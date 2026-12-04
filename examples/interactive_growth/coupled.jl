"""Detached, bounded comparisons over the native light–carbon–growth engine."""
module AMAPSimCoupledGrowth

using AMAPSim
using PlantSimEngine
using Serialization
using SHA
import PlantGeom

include("engine.jl")
const Engine = AMAPSimInteractiveGrowth
const GB = Engine.GB
include(joinpath(@__DIR__, "..", "ecophysiology", "native_growth.jl"))
const FPA = NativePhysiologyExample
const Native = FPA.Native
const Adapter = FPA.Adapter
const Physiology = FPA.Physiology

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
    return (seed=1, steps=4, horizon=2.0, abundant_reserve_gC=1.0,
        limited_reserve_gC=name === :rauh ? 0.08 : 0.01,
        density_gDM_per_cm3=0.5, construction_cost_gC_per_gDM=0.5,
        metres_per_native_unit=0.0001, leaf_width_per_native_diameter=Engine.demo_lamina_width(name))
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

Reserves are gC, density is g dry matter/cm³ and construction cost gC/g dry
matter. The explicit native-unit conversion and lamina width rule are example
hypotheses, not a species calibration. The high budget is a reference setting:
changing demand coefficients can also make that run limited.
"""
struct Settings
    profile::Symbol
    seed::UInt64
    steps::Int
    horizon::Float64
    abundant_reserve_gC::Float64
    limited_reserve_gC::Float64
    density_gDM_per_cm3::Float64
    construction_cost_gC_per_gDM::Float64
    metres_per_native_unit::Float64
    leaf_width_per_native_diameter::Float64

    function Settings(profile, seed, steps, horizon, abundant, limited, density, cost,
        conversion, width_ratio)
        name = _profile(profile)
        checked_seed = _integer(seed, "seed", UInt64)
        checked_steps = _integer(steps, "steps", Int)
        1 <= checked_steps <= 8 || throw(ArgumentError("steps must be in 1:8"))
        endpoint = _number(horizon, "horizon"; positive=true)
        endpoint <= 2.0 || throw(ArgumentError("this comparison supports horizon <= 2"))
        high = _number(abundant, "reference reserve (gC)")
        low = _number(limited, "limited reserve (gC)")
        low <= high || throw(ArgumentError("limited reserve must not exceed reference reserve"))
        density_value = _number(density, "density (gDM/cm³)"; positive=true)
        coefficient = _number(cost, "construction cost (gC/gDM)")
        conversion_value = _number(conversion, "metres per native unit"; positive=true)
        width = _number(width_ratio, "leaf width/native diameter"; positive=true)
        centimetres = 100 * conversion_value
        isfinite(centimetres) && centimetres > 0 ||
            throw(ArgumentError("native-to-centimetre conversion must fit Float64"))
        return new(name, checked_seed, checked_steps, endpoint, high, low,
            density_value, coefficient, conversion_value, width)
    end
end

function Settings(profile=:rauh; seed=preset(profile).seed, steps=preset(profile).steps,
    horizon=preset(profile).horizon,
    abundant_reserve_gC=preset(profile).abundant_reserve_gC,
    limited_reserve_gC=preset(profile).limited_reserve_gC,
    density_gDM_per_cm3=preset(profile).density_gDM_per_cm3,
    construction_cost_gC_per_gDM=preset(profile).construction_cost_gC_per_gDM,
    metres_per_native_unit=preset(profile).metres_per_native_unit,
    leaf_width_per_native_diameter=preset(profile).leaf_width_per_native_diameter)
    return Settings(profile, seed, steps, horizon, abundant_reserve_gC,
        limited_reserve_gC, density_gDM_per_cm3, construction_cost_gC_per_gDM,
        metres_per_native_unit, leaf_width_per_native_diameter)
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
    face_owners::Vector{ObjectId}
    botanical_fingerprint::String
end

# Transaction/UI fixtures can still describe an empty detached endpoint without
# a scientific model or fabricated source identities.
DisplayFrame(step, horizon, seconds, mesh, owners, nodes, leaves, ledger) =
    DisplayFrame(step, horizon, seconds, mesh, owners, nodes, leaves, ledger,
        ObjectId[], "")

"""Only numerical history, detached buffers and canonical RNG state bytes survive."""
struct RunResult
    frames::Vector{DisplayFrame}
    architecture_rng::Vector{UInt8}
    source_sha256::String
    botanical_fingerprint::String
end
RunResult(frames, rng, digest) = RunResult(frames, rng, digest,
    isempty(frames) ? "" : last(frames).botanical_fingerprint)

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
    status = model_status(setup.model, setup.plant.id)
    state = Adapter.native_state(setup.model, setup.plant.id)
    growth = state.organ_growth
    initialized = growth.bank_initialized
    positive = initialized ? growth.credited_supply_gC : 0.0
    negative = initialized ? growth.paid_carbon_loss_gC : 0.0
    construction = initialized ? growth.spent_carbon_gC : 0.0
    expected = reserve + positive - negative - construction
    remaining = initialized ? Float64(status.remaining_carbon_gC) : Float64(reserve)
    isapprox(remaining, expected; atol=1e-12, rtol=1e-12) ||
        throw(ArgumentError("the published and native carbon banks differ"))
    residual = reserve + positive - remaining - construction - negative
    isapprox(residual, 0.0; atol=1e-10, rtol=0.0) ||
        throw(ArgumentError("the carbon balance does not close"))
    return (
        initial_reserve_gC=Float64(reserve),
        positive_net_gC=Float64(positive),
        negative_net_gC=Float64(negative),
        construction_gC=Float64(construction),
        reserve_gC=Float64(remaining),
        balance_residual_gC=Float64(residual),
        potential_organ_count=count(growth.active),
        realized_organ_count=count(>(0), growth.structural_mass_gDM),
        unfunded_organ_count=count(id -> growth.active[id] &&
            iszero(growth.structural_mass_gDM[id]), eachindex(growth.active)),
        underfunded_organ_count=count(row -> row.increment_gDM <
            row.demand.increment_gDM, status.growth_allocation.rows),
        partial_organ_count=count(row -> 0 < row.increment_gDM <
            row.demand.increment_gDM, status.growth_allocation.rows),
        unmet_demand_gC=sum(row -> max(0.0, row.demand.carbon_gC-row.carbon_gC),
            status.growth_allocation.rows; init=0.0),
        living_dry_mass_gDM=sum(growth.structural_mass_gDM; init=0.0),
        removed_dry_mass_gDM=growth.removed_dry_mass_gDM,
    )
end

function _capture(setup, step, reserve)
    state = Adapter.native_state(setup.model, setup.plant.id)
    # Light's cached scene describes the opening, whereas the display shows the
    # completed endpoint. Observation creates new CPU geometry without changing
    # native placement, RNG or the radiative cache.
    detached = Physiology.realized_scene(setup.radiation, (state,))
    owners = Int[]
    face_owners = ObjectId[]
    if detached === nothing
        mesh = Engine.empty_mesh()
    else
        mesh, _ = Engine.display_buffers((detached.merged_mesh, detached.face2node))
        sizehint!(owners, length(detached.face2node))
        sizehint!(face_owners, length(detached.face2node))
        for id in detached.face2node
            owner = PlantGeom.source_owner(detached, id)
            owner === nothing && error("display surface has no native source owner")
            owner.source_instance_id == 1 || error("display surface belongs to another plant")
            slot = Int(owner.source_node_id)
            1 <= slot <= length(state.native.plant.organs) || error("invalid native display owner")
            organ = state.native.plant.organs[slot]
            organ.active || error("display surface belongs to a removed native organ")
            kind = Adapter._product_symbol(state, organ) === :Leaf ? :Leaf : :Internode
            push!(owners, slot)
            push!(face_owners, Adapter.native_object_id(state.plant_id, kind, slot))
        end
    end
    length(owners) == length(GB.faces(mesh)) || error("display face owner map mismatch")
    leaf_count = count(id -> Adapter._product_symbol(state,
        state.native.plant.organs[id]) === :Leaf, unique(owners))
    return DisplayFrame(step, Float64(state.native.plant.time),
        Float64(state.development.physical_time), mesh, owners,
        count(organ -> organ.active, state.native.plant.organs), leaf_count,
        _ledger(setup, reserve), face_owners, _botanical_fingerprint(state.native))
end

_serialized_bytes(value) = let buffer=IOBuffer()
    serialize(buffer, value)
    take!(buffer)
end
_rng_bytes(rng) = _serialized_bytes(_snapshot(rng))

_snapshot(x::Union{Number,Symbol,AbstractString,Nothing,Missing}) = x
_snapshot(x::Enum) = (nameof(typeof(x)), Int(x))
_snapshot(x::Tuple) = map(_snapshot, x)
function _snapshot(x::AbstractArray)
    # Serialization bulk-writes isbits arrays. Native events and NamedTuples
    # may contain undefined alignment padding, which is not botanical state.
    # Preserve dense primitive arrays (including every RNG word), but box
    # structural elements so serialization visits their logical fields.
    values = isprimitivetype(eltype(x)) && eltype(x) <: Number ?
        Array(x) : Any[_snapshot(value) for value in x]
    return (size(x), values)
end
_snapshot(x::AbstractDict) = Any[(_snapshot(key), _snapshot(x[key]))
    for key in sort!(collect(keys(x)); by=repr)]
_snapshot(x) = NamedTuple{fieldnames(typeof(x))}(
    map(name -> _snapshot(getfield(x, name)), fieldnames(typeof(x))))

"""All changing botanical fields, queue and RNG, excluding realized geometry."""
function _botanical_fingerprint(model)
    plant = model.plant
    names = filter(name -> name ∉ (:parameters, :organs), fieldnames(typeof(plant)))
    values = NamedTuple{names}(map(name -> _snapshot(getfield(plant, name)), names))
    record = merge(values, (organs=Any[(site=organ.site, axis=organ.axis,
        rank=organ.rank, active=organ.active) for organ in plant.organs],))
    return bytes2hex(sha256(_serialized_bytes(record)))
end

function _setup(settings, reserve)
    return FPA.scenario(settings.profile; seed=settings.seed, steps=settings.steps,
        horizon=settings.horizon, initial_reserve_gC=reserve,
        density_gDM_per_cm3=settings.density_gDM_per_cm3,
        construction_cost_gC_per_gDM=settings.construction_cost_gC_per_gDM,
        metres_per_native_unit=settings.metres_per_native_unit,
        leaf_width_per_native_diameter=settings.leaf_width_per_native_diameter,
        # Fine enough to sample the small, partially funded Merisier blade.
        radiation_pixel_size=0.625 * settings.metres_per_native_unit)
end

function _cancelled(cancelled)
    yield()
    return cancelled()
end

function _run_case(settings, reserve, cancelled)
    _cancelled(cancelled) && return nothing
    setup = _setup(settings, reserve)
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
    native = Adapter.native_state(setup.model, setup.plant.id).native
    return RunResult(frames, _rng_bytes(native.plant.rng),
        setup.plant.parameters.source.sha256, last(frames).botanical_fingerprint)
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
    abundant.architecture_rng == limited.architecture_rng || throw(ArgumentError(
        "matching developmental controls produced different native random streams"))
    abundant.botanical_fingerprint == limited.botanical_fingerprint || throw(ArgumentError(
        "matching developmental controls produced different native architectures"))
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
