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

"""
    ArchitectureCoordinator{T}()

Scene-level architecture model that merges due events from private per-plant
queues into one deterministic chronological order. Use this path when models
can observe or modify more than one plant during an outer step.
"""
struct ArchitectureCoordinator{T<:Real} <: AbstractArchitectureDevelopmentModel end

PlantSimEngine.inputs_(::ArchitectureDevelopment{T}) where {T<:Real} = (
    development_increment=PlantSimEngine.Required(T),
    event_queue=PlantSimEngine.Required(BudEventQueue{T}),
)

PlantSimEngine.outputs_(::ArchitectureDevelopment{T}) where {T<:Real} = (
    development_time=zero(T),
    processed_events=0,
    last_event_id=UInt64(0),
)

PlantSimEngine.inputs_(::ArchitectureCoordinator{T}) where {T<:Real} = (
    development_increments=PlantSimEngine.Required(AbstractVector{T}),
)

PlantSimEngine.outputs_(::ArchitectureCoordinator) = (
    coordinated_events=0,
    coordination_trace=NamedTuple[],
)

function _validate_development_increment(increment::Real)
    isfinite(increment) || throw(ArgumentError("development increment must be finite"))
    increment >= 0 ||
        throw(DomainError(increment, "development increment cannot be negative"))
    return increment
end

function _process_architecture_event!(
    ::AbstractArchitectureDevelopmentModel,
    event::BudEvent,
    status,
    context,
)
    event.process == :noop && return nothing
    throw(ArgumentError(
        "event process :$(event.process) is not implemented by ArchitectureDevelopment",
    ))
end

function _coordinated_event_key(event::BudEvent, plant_id::Int)
    return (
        event.time,
        event.legacy_priority,
        plant_id,
        event.sequence,
    )
end

function PlantSimEngine.run!(
    model::ArchitectureCoordinator{T},
    status,
    environment,
    constants=nothing,
    context=nothing,
) where {T<:Real}
    isnothing(context) && throw(ArgumentError(
        "ArchitectureCoordinator requires a PlantSimEngine runtime context",
    ))
    runtime = PlantSimEngine.runtime_model(context)
    plants = PlantSimEngine.model_objects(
        runtime;
        scale=AMAPSIM_MTG_SYMBOLS.plant,
    )
    length(status.development_increments) == length(plants) || throw(ArgumentError(
        "coordinator increment binding does not match the number of plants",
    ))

    targets = Dict{Int,T}()
    for plant in plants
        plant_id = node_id(plant.status.node)
        increment = _validate_development_increment(plant.status.development_increment)
        current_time = plant.status.development_time
        isfinite(current_time) || throw(ArgumentError("development time must be finite"))
        target_time = current_time + increment
        isfinite(target_time) ||
            throw(ArgumentError("target development time must be finite"))
        target_time >= current_time ||
            throw(ArgumentError("target development time must be monotonic"))
        plant.status.event_queue isa BudEventQueue{T} || throw(ArgumentError(
            "event queue time type must match ArchitectureCoordinator{$T}",
        ))
        targets[plant_id] = convert(T, target_time)
    end

    while true
        selected_plant = nothing
        selected_event = nothing
        selected_key = nothing
        for plant in plants
            plant_id = node_id(plant.status.node)
            event = peek_event(plant.status.event_queue)
            isnothing(event) && continue
            event.time <= targets[plant_id] || continue
            key = _coordinated_event_key(event, plant_id)
            if isnothing(selected_key) || key < selected_key
                selected_plant = plant
                selected_event = event
                selected_key = key
            end
        end
        isnothing(selected_event) && break

        _process_architecture_event!(
            model,
            selected_event,
            selected_plant.status,
            context,
        )
        popped = pop_event!(selected_plant.status.event_queue)
        selected_plant.status.processed_events += 1
        selected_plant.status.last_event_id = popped.id.value
        status.coordinated_events += 1
        push!(
            status.coordination_trace,
            (
                time=popped.time,
                legacy_priority=popped.legacy_priority,
                plant_id=node_id(selected_plant.status.node),
                event_id=popped.id.value,
                process=popped.process,
            ),
        )
    end

    for plant in plants
        plant.status.development_time = targets[node_id(plant.status.node)]
    end
    return nothing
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

function _coordinator_increment_selector(source)
    if isnothing(source)
        return PlantSimEngine.Many(
            scale=AMAPSIM_MTG_SYMBOLS.plant,
            within=PlantSimEngine.Subtree(),
            var=:development_increment,
            from_status=true,
        )
    end
    return PlantSimEngine.Many(
        scale=AMAPSIM_MTG_SYMBOLS.plant,
        within=PlantSimEngine.Subtree(),
        application=Symbol(source),
        var=:development_increment,
    )
end

"""
    build_model(source; development_increment, time_type=Float64,
                applications=(), environment=nothing,
                coordinate_plants=false, development_increment_source=nothing)

Construct a PlantSimEngine `CompositeModel` over one AMAPSim topology, a shared
scene root, or several `AMAPSimTopology` handles belonging to the same scene.
The development increment is deliberately required because its physical
meaning has not yet been chosen. Supply one real value, a function of each
plant node, or a dictionary keyed by plant index.

Additional PlantSimEngine applications may be supplied through `applications`;
they use the same object registry and may produce `development_increment` in
the normal PlantSimEngine binding graph. Set `coordinate_plants=true` when
cross-plant effects require all due events to be merged chronologically. If an
additional application produces the increments in that mode, name it with
`development_increment_source` to make the scheduling dependency explicit.
"""
function build_model(
    scene::Node;
    development_increment,
    time_type::Type{T}=Float64,
    applications=(),
    environment=nothing,
    coordinate_plants::Bool=false,
    development_increment_source=nothing,
) where {T<:Real}
    _validate_model_scene(scene)
    isconcretetype(T) || throw(ArgumentError("time_type must be a concrete Real type"))
    application_tuple = _application_tuple(applications)
    architecture = if coordinate_plants
        PlantSimEngine.ModelSpec(
            ArchitectureCoordinator{T}();
            name=:architecture_development,
            on=PlantSimEngine.One(scale=AMAPSIM_MTG_SYMBOLS.scene),
            inputs=(
                :development_increments => _coordinator_increment_selector(
                    development_increment_source,
                ),
            ),
        )
    else
        isnothing(development_increment_source) || throw(ArgumentError(
            "development_increment_source is only needed with coordinate_plants=true",
        ))
        PlantSimEngine.ModelSpec(
            ArchitectureDevelopment{T}();
            name=:architecture_development,
            on=PlantSimEngine.Many(scale=AMAPSIM_MTG_SYMBOLS.plant),
        )
    end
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
