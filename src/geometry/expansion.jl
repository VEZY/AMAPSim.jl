function _expansion_value(value, name)
    value isa Real && !(value isa Bool) && isfinite(value) ||
        throw(ArgumentError("$name must be a finite real number"))
    value >= 0 || throw(DomainError(value, "$name cannot be negative"))
    converted = Float64(value)
    isfinite(converted) || throw(ArgumentError("$name must fit in Float64"))
    return converted
end

"""
    AMAPSim.ExpansionLaw(; duration, delay=0, initial=0, curve=:smoothstep)

Describe the deployment of one dimension. The fraction stays at `initial`
through `delay`, then rises to one over `duration` using either `:linear`
or a cubic `:smoothstep`. Duration must be positive, delay nonnegative
and initial in [0, 1]. Use the same time unit for age, delay and duration.
"""
struct ExpansionLaw
    duration::Float64
    delay::Float64
    initial::Float64
    curve::Symbol

    function ExpansionLaw(; duration, delay=0, initial=0, curve=:smoothstep)
        span = _expansion_value(duration, :duration)
        span > 0 || throw(DomainError(duration, "duration must be positive"))
        start = _expansion_value(delay, :delay)
        fraction = _expansion_value(initial, :initial)
        initial <= 1 || throw(DomainError(initial, "initial cannot exceed one"))
        curve === :linear || curve === :smoothstep ||
            throw(ArgumentError("curve must be :linear or :smoothstep"))
        return new(span, start, fraction, curve)
    end
end

"""
    AMAPSim.expansion_fraction(law::ExpansionLaw, age)

Return the dimension multiplier at a finite nonnegative organ age. Between
delay and maturity, the smoothstep curve uses `x^2 * (3 - 2x)` for normalized
time `x`. The function has no state and can be evaluated in any order.
"""
function expansion_fraction(law::ExpansionLaw, age)
    elapsed = _expansion_value(age, :age) - law.delay
    elapsed <= 0 && return law.initial
    elapsed >= law.duration && return 1.0
    x = elapsed / law.duration
    progress = law.curve === :linear ? x : x^2 * (3 - 2x)
    return clamp(law.initial + (1 - law.initial) * progress, law.initial, 1.0)
end

const _EXPANSION_DIMENSIONS = (length=:Length, width=:Width, thickness=:Thickness)

function _check_expansion_laws(laws)
    for (product, dimensions) in pairs(laws)
        product in _DRAWABLE_PRODUCTS ||
            throw(ArgumentError("unsupported expansion product $product"))
        dimensions isa NamedTuple && !isempty(dimensions) ||
            throw(ArgumentError("expected named dimension laws for $product"))
        for (name, law) in pairs(dimensions)
            haskey(_EXPANSION_DIMENSIONS, name) ||
                throw(ArgumentError("unsupported expansion dimension $name"))
            law isa ExpansionLaw ||
                throw(ArgumentError("expected an ExpansionLaw for $product.$name"))
        end
    end
end

function _expansion_origin(node, products, now, remaining=length(products))
    remaining > 0 || throw(ArgumentError("cycle in bearer chain for organ $(node_id(node))"))
    attributes = MultiScaleTreeGraph.node_attributes(node)
    emission = get(attributes, :EmissionTime, nothing)
    birth = _expansion_value(emission, "EmissionTime on $(symbol(node)) $(node_id(node))")
    birth <= now || throw(DomainError(birth,
        "EmissionTime on $(symbol(node)) $(node_id(node)) exceeds development time $now"))
    # Retrospective branching can schedule a lateral before its physical bearer.
    id = get(attributes, :BearerInternodeID, nothing)
    (isnothing(id) || ismissing(id) || id == 0) && return birth
    bearer = get(products, id, nothing)
    isnothing(bearer) && throw(ArgumentError("missing bearer $id for organ $(node_id(node))"))
    return max(birth, _expansion_origin(bearer, products, now, remaining - 1))
end

"""
    AMAPSim.expanded_geometry(plant::GeneratedPlant; laws, kwargs...) -> AMAPSimTopology

Reconstruct a detached copy of the current topology. For example, pass
`laws=(Leaf=(length=blade, width=blade), Internode=(length=stem,))` with
[`ExpansionLaw`](@ref) values. Dimensions omitted from a rule stay unchanged.
Only active products on active axes are scaled. Age starts at the latest
`EmissionTime` of the product and its bearer chain, in virtual development
units. Missing or future emission times are errors.

Expansion is applied before [`build_geometry!`](@ref) so attachment frames
follow their bearers. Geometry keywords are forwarded. This optional view
does not advance the simulation, allocate resources or change live dimensions.
"""
function expanded_geometry(
    plant::GeneratedPlant;
    laws::NamedTuple,
    parameters=plant.parameters,
    rng::AbstractRNG=Xoshiro(0),
    kwargs...,
)
    _check_expansion_laws(laws)
    status = PlantSimEngine.model_status(plant.model, plant.topology.plant)
    now = _expansion_value(status.development_time, :development_time)
    topology = deepcopy(plant.topology)
    products = Dict(node_id(n) => n for n in traverse(topology.plant, identity)
                    if symbol(n) in _DRAWABLE_PRODUCTS && !_is_runtime_scaffold(n))
    for node in values(products)
        product = symbol(node)
        haskey(laws, product) || continue
        axis = _ancestor_with_symbol(node, AMAPSIM_MTG_SYMBOLS.axis)
        organ_is_active(node) && (axis === nothing || organ_is_active(axis)) || continue
        attributes = MultiScaleTreeGraph.node_attributes(node)
        birth = _expansion_origin(node, products, now)
        for (name, law) in pairs(laws[product])
            key = _EXPANSION_DIMENSIONS[name]
            target = _expansion_value(get(attributes, key, nothing), key)
            node[key] = target * expansion_fraction(law, now - birth)
        end
    end
    return build_geometry!(topology; parameters, rng=copy(rng), kwargs...)
end
