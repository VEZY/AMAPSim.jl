"""Abstract process family for AMAPSim architecture development models."""
abstract type AbstractArchitectureDevelopmentModel <: PlantSimEngine.AbstractModel end

PlantSimEngine.process_(::Type{<:AbstractArchitectureDevelopmentModel}) =
    :architecture_development

"""
    ArchitectureDevelopment{T}()

PlantSimEngine model that advances each plant's private AMAPSim event queue by
the required `development_increment`. `T` is an internal real-valued scheduling
type, not a decision about AMAPSim's future public time or unit API.
"""
struct ArchitectureDevelopment{T<:Real} <: AbstractArchitectureDevelopmentModel end

PlantSimEngine.inputs_(::ArchitectureDevelopment{T}) where {T<:Real} = (
    development_increment=PlantSimEngine.Required(T),
    event_queue=PlantSimEngine.Required(BudEventQueue{T}),
)

PlantSimEngine.outputs_(::ArchitectureDevelopment{T}) where {T<:Real} = (
    development_time=zero(T),
    processed_events=0,
    last_event_id=UInt64(0),
)

function _validate_development_increment(increment::Real)
    isfinite(increment) || throw(ArgumentError("development increment must be finite"))
    increment >= 0 ||
        throw(DomainError(increment, "development increment cannot be negative"))
    return increment
end

function _process_architecture_event!(
    ::ArchitectureDevelopment,
    event::BudEvent,
    status,
    context,
)
    event.process == :noop && return nothing
    throw(ArgumentError(
        "event process :$(event.process) is not implemented by ArchitectureDevelopment",
    ))
end

function PlantSimEngine.run!(
    model::ArchitectureDevelopment{T},
    status,
    environment,
    constants=nothing,
    context=nothing,
) where {T<:Real}
    increment = _validate_development_increment(status.development_increment)
    current_time = status.development_time
    isfinite(current_time) || throw(ArgumentError("development time must be finite"))
    target_time = current_time + increment
    isfinite(target_time) || throw(ArgumentError("target development time must be finite"))
    target_time >= current_time ||
        throw(ArgumentError("target development time must be monotonic"))

    queue = status.event_queue
    queue isa BudEventQueue{T} || throw(ArgumentError(
        "event queue time type must match ArchitectureDevelopment{$T}",
    ))

    processed = 0
    last_event_id = status.last_event_id
    while true
        event = peek_event(queue)
        isnothing(event) && break
        event.time <= target_time || break
        _process_architecture_event!(model, event, status, context)
        popped = pop_event!(queue)
        last_event_id = popped.id.value
        processed += 1
    end

    status.processed_events += processed
    status.last_event_id = last_event_id
    status.development_time = convert(T, target_time)
    return nothing
end

function _increment_for_plant(specification, node)
    if specification isa Real
        return specification
    elseif specification isa Function
        return specification(node)
    elseif specification isa AbstractDict
        plant_index = index(node)
        haskey(specification, plant_index) || throw(ArgumentError(
            "no development increment was supplied for plant index $plant_index",
        ))
        return specification[plant_index]
    end
    throw(ArgumentError(
        "development_increment must be a Real, function, or dictionary keyed by plant index",
    ))
end

function _initial_model_status(node, ::Type{T}, increment_specification) where {T<:Real}
    data = Dict{Symbol,Any}()
    for (key, value) in pairs(MultiScaleTreeGraph.node_attributes(node))
        Symbol(key) == :plantsimengine_status && continue
        data[Symbol(key)] = value
    end
    data[:node] = node

    if symbol(node) == AMAPSIM_MTG_SYMBOLS.plant
        increment = _increment_for_plant(increment_specification, node)
        increment isa Real || throw(ArgumentError(
            "development increment for plant index $(index(node)) must be real",
        ))
        _validate_development_increment(increment)
        data[:development_increment] = convert(T, increment)
        data[:event_queue] = BudEventQueue{T}()
        data[:development_time] = zero(T)
        data[:processed_events] = 0
        data[:last_event_id] = UInt64(0)
    end

    status = PlantSimEngine.Status((; data...))
    node[:plantsimengine_status] = status
    return status
end

function _validate_model_scene(scene::Node)
    parent(scene) === nothing || throw(ArgumentError("model scene must be an MTG root"))
    symbol(scene) == AMAPSIM_MTG_SYMBOLS.scene ||
        throw(ArgumentError("model scene root must have symbol :Scene"))
    any(node -> symbol(node) == AMAPSIM_MTG_SYMBOLS.plant, traverse(scene, identity)) ||
        throw(ArgumentError("model scene must contain at least one :Plant node"))
    return scene
end

function _application_tuple(applications)
    applications === nothing && return ()
    applications isa Tuple && return applications
    applications isa AbstractVector && return Tuple(applications)
    return (applications,)
end

"""
    build_model(source; development_increment, time_type=Float64,
                applications=(), environment=nothing)

Construct a PlantSimEngine `CompositeModel` over one AMAPSim topology, a shared
scene root, or several `AMAPSimTopology` handles belonging to the same scene.
The development increment is deliberately required because its physical
meaning has not yet been chosen. Supply one real value, a function of each
plant node, or a dictionary keyed by plant index.

Additional PlantSimEngine applications may be supplied through `applications`;
they use the same object registry and may produce `development_increment` in
the normal PlantSimEngine binding graph.
"""
function build_model(
    scene::Node;
    development_increment,
    time_type::Type{T}=Float64,
    applications=(),
    environment=nothing,
) where {T<:Real}
    _validate_model_scene(scene)
    isconcretetype(T) || throw(ArgumentError("time_type must be a concrete Real type"))
    application_tuple = _application_tuple(applications)
    architecture = PlantSimEngine.ModelSpec(
        ArchitectureDevelopment{T}();
        name=:architecture_development,
        on=PlantSimEngine.Many(scale=AMAPSIM_MTG_SYMBOLS.plant),
    )
    status = node -> _initial_model_status(node, T, development_increment)
    return PlantSimEngine.CompositeModel(
        scene;
        status=status,
        applications=(application_tuple..., architecture),
        environment=environment,
    )
end

function build_model(topology::AMAPSimTopology; kwargs...)
    return build_model(topology.scene; kwargs...)
end

function build_model(topologies::AbstractVector{<:AMAPSimTopology}; kwargs...)
    isempty(topologies) && throw(ArgumentError("at least one topology is required"))
    scene = first(topologies).scene
    all(topology -> topology.scene === scene, topologies) || throw(ArgumentError(
        "all topologies must belong to the same scene",
    ))
    return build_model(scene; kwargs...)
end
