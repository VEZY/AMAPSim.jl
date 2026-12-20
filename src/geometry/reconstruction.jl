function _geometry_scope(topology::AMAPSimTopology)
    return topology.scene
end

function _geometry_scope(node::Node)
    return node
end

const _GEOMETRY_SOURCE_ATTRIBUTE_DENYLIST = (
    :geometry,
    :plantsimengine_status,
    :BaseDiameterRatio,
    :OrganKind,
    :GeometryPrototype,
    :SourceNodeID,
    :BearerDeviationRecordsV1,
)

const _BEARER_DEVIATION_RECORDS_V1_ATTRIBUTE = :BearerDeviationRecordsV1
const _BEARER_DEVIATION_RECORDS_V1_PREFIX = "1|"

mutable struct _BearerDeviationRecord
    child_initial_physiological_age::Float64
    lateral_production_index::Int
    whorl_slot::Int
    whorl_size::Int
    angle::Union{Nothing,Float64}
    random_draw::Union{Nothing,Float64}
    rotation_axis::Union{Nothing,NTuple{3,Float64}}
end

function _encode_bearer_deviation_records(records)
    encoded_records = String[]
    sizehint!(encoded_records, length(records))
    for record in records
        draw = isnothing(record.random_draw) ? "_" : repr(record.random_draw)
        axis = if isnothing(record.rotation_axis)
            ("_", "_", "_")
        else
            repr.(record.rotation_axis)
        end
        push!(encoded_records, join((
            repr(record.child_initial_physiological_age),
            string(record.lateral_production_index),
            string(record.whorl_slot),
            string(record.whorl_size),
            isnothing(record.angle) ? "_" : repr(record.angle),
            draw,
            axis...,
        ), ','))
    end
    return _BEARER_DEVIATION_RECORDS_V1_PREFIX * join(encoded_records, ':')
end

function _parse_bearer_deviation_float(token, name; optional::Bool=false)
    if token == "_"
        optional && return nothing
        throw(ArgumentError("serialized bearer deviation is missing $name"))
    end
    value = tryparse(Float64, token)
    value !== nothing && isfinite(value) || throw(ArgumentError(
        "serialized bearer-deviation $name must be a finite real number",
    ))
    return value
end

function _parse_bearer_deviation_integer(token, name)
    value = tryparse(Int, token)
    value !== nothing || throw(ArgumentError(
        "serialized bearer-deviation $name must be an integer",
    ))
    return value
end

function _decode_bearer_deviation_records(value::AbstractString)
    startswith(value, _BEARER_DEVIATION_RECORDS_V1_PREFIX) || throw(
        ArgumentError(
            "unsupported serialized bearer-deviation record version",
        ),
    )
    serialized = String(value)
    payload = SubString(
        serialized,
        length(_BEARER_DEVIATION_RECORDS_V1_PREFIX) + 1,
    )
    isempty(payload) && return _BearerDeviationRecord[]

    records = _BearerDeviationRecord[]
    for encoded_record in split(payload, ':'; keepempty=true)
        fields = split(encoded_record, ','; keepempty=true)
        length(fields) == 9 || throw(ArgumentError(
            "serialized bearer-deviation records must contain nine fields",
        ))
        child_age = _validated_physiological_age(
            _parse_bearer_deviation_float(
                fields[1],
                "child initial physiological age",
            ),
            "serialized borne-axis initial physiological age",
        )
        lateral_index = _parse_bearer_deviation_integer(
            fields[2],
            "lateral-production index",
        )
        lateral_index > 0 || throw(DomainError(
            lateral_index,
            "serialized lateral-production index must be one-based",
        ))
        slot = _parse_bearer_deviation_integer(fields[3], "whorl slot")
        slot_count = _parse_bearer_deviation_integer(fields[4], "whorl size")
        slot_count > 0 || throw(DomainError(
            slot_count,
            "serialized whorl size must be positive",
        ))
        1 <= slot <= slot_count || throw(DomainError(
            slot,
            "serialized whorl slot must lie between one and the whorl size",
        ))
        angle = _parse_bearer_deviation_float(
            fields[5],
            "angle";
            optional=true,
        )
        draw = _parse_bearer_deviation_float(
            fields[6],
            "random draw";
            optional=true,
        )
        if draw !== nothing
            0 <= draw <= 1 || throw(DomainError(
                draw,
                "serialized bearer-deviation random draw must lie between zero and one",
            ))
        end
        axis_components = map(fields[7:9]) do field
            _parse_bearer_deviation_float(
                field,
                "rotation-axis component";
                optional=true,
            )
        end
        axis_present = .!isnothing.(axis_components)
        all(axis_present) || !any(axis_present) || throw(ArgumentError(
            "serialized bearer-deviation rotation axis must provide all three components",
        ))
        rotation_axis = if all(axis_present)
            axis = Tuple(Float64(component) for component in axis_components)
            sum(abs2, axis) > 0 || throw(DomainError(
                axis,
                "serialized bearer-deviation rotation axis cannot be zero",
            ))
            axis
        else
            nothing
        end
        push!(records, _BearerDeviationRecord(
            Float64(child_age),
            lateral_index,
            slot,
            slot_count,
            angle,
            draw,
            rotation_axis,
        ))
    end
    return records
end

function _sync_bearer_deviation_records!(node, records)
    attributes = MultiScaleTreeGraph.node_attributes(node)
    attributes[_BEARER_DEVIATION_RECORDS_V1_ATTRIBUTE] =
        _encode_bearer_deviation_records(records)
    return records
end

function _record_bearer_deviation!(
    bearer_internode,
    parameters::AMAPSimParameters;
    child_initial_physiological_age,
    lateral_production_index,
    whorl_slot,
    whorl_size,
)
    child_age = _validated_physiological_age(
        child_initial_physiological_age,
        "borne-axis initial physiological age for bearer deviation",
    )
    lateral_production_index isa Integer &&
        !(lateral_production_index isa Bool) || throw(ArgumentError(
        "bearer-deviation lateral-production index must be an integer",
    ))
    lateral_index = Int(lateral_production_index)
    1 <= lateral_index <= length(parameters.lateral_productions) || throw(
        BoundsError(parameters.lateral_productions, lateral_index),
    )
    whorl_slot isa Integer && !(whorl_slot isa Bool) || throw(ArgumentError(
        "bearer-deviation whorl slot must be an integer",
    ))
    whorl_size isa Integer && !(whorl_size isa Bool) || throw(ArgumentError(
        "bearer-deviation whorl size must be an integer",
    ))
    slot = Int(whorl_slot)
    slot_count = Int(whorl_size)
    slot_count > 0 || throw(DomainError(
        slot_count,
        "bearer-deviation whorl size must be positive",
    ))
    1 <= slot <= slot_count || throw(DomainError(
        slot,
        "bearer-deviation whorl slot must lie between one and the whorl size",
    ))
    creation_angle = valueat(
        parameters.axis.geometry.bearing_axis_deviation_angle,
        Float64(Int(trunc(child_age)) - 1),
    )
    isfinite(creation_angle) || throw(ArgumentError(
        "bearing-axis deviation angle must be finite",
    ))
    iszero(creation_angle) && return nothing

    records = _bearer_deviation_records(bearer_internode)
    record = _BearerDeviationRecord(
        Float64(child_age),
        lateral_index,
        slot,
        slot_count,
        nothing,
        nothing,
        nothing,
    )
    push!(records, record)
    _sync_bearer_deviation_records!(bearer_internode, records)
    return record
end

function _bearer_deviation_records(node)
    attributes = MultiScaleTreeGraph.node_attributes(node)
    serialized = get(
        attributes,
        _BEARER_DEVIATION_RECORDS_V1_ATTRIBUTE,
        nothing,
    )
    (serialized === nothing || ismissing(serialized)) &&
        return _BearerDeviationRecord[]
    serialized isa AbstractString || throw(ArgumentError(
        "BearerDeviationRecordsV1 must be a string",
    ))
    return _decode_bearer_deviation_records(serialized)
end

function _geometry_attribute_copy(node)
    source_attributes = _leaf_geometry_scar(node) ?
                        _abscised_leaf_geometry_attributes(node) :
                        MultiScaleTreeGraph.node_attributes(node)
    # A fresh, unbound container is attached directly by Node; staging in a
    # Dict would copy every pair again during columnar attribute binding.
    copied = MultiScaleTreeGraph.ColumnarAttrs()
    for (name, value) in pairs(source_attributes)
        value === nothing && continue
        attribute = Symbol(name)
        attribute in _GEOMETRY_SOURCE_ATTRIBUTE_DENYLIST && continue
        copied[attribute] = value
    end
    return copied
end

_leaf_geometry_scar(node) = symbol(node) == AMAPSIM_MTG_SYMBOLS.phytomer &&
                            _has_abscised_leaf_product(node)

"""Retain scalar placement provenance, never a removed Leaf or its mesh/status.

The current dimensions can be supplied by a progressive-expansion model. They
are fixed at abscission: the retained Phytomer remains a frame and length
anchor, without an organ, surface, runtime status, or further expansion.
"""
function _leaf_abscission_geometry(leaf; dimensions=nothing)
    symbol(leaf) == AMAPSIM_MTG_SYMBOLS.leaf || throw(ArgumentError(
        "abscission geometry can only be captured from a Leaf",
    ))
    attributes = Dict{Symbol,Any}()
    for (name, value) in pairs(MultiScaleTreeGraph.node_attributes(leaf))
        key = Symbol(name)
        key in _GEOMETRY_SOURCE_ATTRIBUTE_DENYLIST && continue
        key in (:geometry_prototype, :prototype) && continue
        value isa Union{Real,Symbol,AbstractString} || continue
        attributes[key] = value
    end
    if dimensions !== nothing
        dimensions isa NamedTuple && keys(dimensions) == (:Length, :Width, :Thickness) ||
            throw(ArgumentError("abscission dimensions require Length, Width and Thickness"))
        for (name, value) in pairs(dimensions)
            attributes[name] = value
        end
    end
    for name in (:Length, :Width, :Thickness)
        value = get(attributes, name, nothing)
        value isa Real && !(value isa Bool) && isfinite(value) && value >= 0 ||
            throw(ArgumentError("abscission $name must be finite and nonnegative"))
    end
    return (; attributes...)
end

function _abscised_leaf_geometry_attributes(phytomer)
    attributes = get(MultiScaleTreeGraph.node_attributes(phytomer), :AbscisedLeafGeometry, nothing)
    attributes isa NamedTuple || throw(ArgumentError(
        "an abscised Leaf Phytomer needs its scalar AbscisedLeafGeometry snapshot",
    ))
    all(value -> value isa Union{Real,Symbol,AbstractString}, values(attributes)) ||
        throw(ArgumentError("AbscisedLeafGeometry must contain only scalar provenance"))
    for name in (:Length, :Width, :Thickness)
        value = get(attributes, name, nothing)
        value isa Real && !(value isa Bool) && isfinite(value) && value >= 0 ||
            throw(ArgumentError("abscised Leaf $name must be finite and nonnegative"))
    end
    return attributes
end

function _internode_axis_index_value(node)
    for source in (node, parent(node))
        source === nothing && continue
        value = get(
            MultiScaleTreeGraph.node_attributes(source),
            :AxisInternodeIndex,
            nothing,
        )
        value === nothing || return value
    end
    return nothing
end

function _axis_geometry_products(axis)
    organ_is_active(axis) || return Node[]
    candidates = if symbol(axis) == AMAPSIM_MTG_SYMBOLS.axis
        _axis_owned_nodes(axis, (_DRAWABLE_PRODUCTS..., AMAPSIM_MTG_SYMBOLS.phytomer))
    else
        # Retain the former validation of non-axis scopes, including the
        # missing-ancestor error for an orphan drawable organ.
        filter(traverse(axis, identity)) do node
            symbol(node) in (_DRAWABLE_PRODUCTS..., AMAPSIM_MTG_SYMBOLS.phytomer) || return false
            return _ancestor_with_symbol(node, AMAPSIM_MTG_SYMBOLS.axis) === axis
        end
    end
    filter!(node -> symbol(node) != AMAPSIM_MTG_SYMBOLS.phytomer ||
                    _leaf_geometry_scar(node), candidates)
    products = filter(organ_is_active, candidates)
    scaffold_count = count(products) do node
        symbol(node) == AMAPSIM_MTG_SYMBOLS.internode &&
            _is_runtime_scaffold(node)
    end
    scaffold_count <= 1 || throw(ArgumentError(
        "an axis may have at most one runtime scaffold internode",
    ))
    filter!(products) do node
        symbol(node) != AMAPSIM_MTG_SYMBOLS.internode ||
            !_is_runtime_scaffold(node)
    end
    sort!(products; by=node -> begin
        axis_index = _internode_axis_index_value(node)
        (axis_index isa Integer ? Int(axis_index) : 0, node_id(node))
    end)
    missing_indices = count(products) do node
        _internode_axis_index_value(node) === nothing
    end
    missing_indices <= 1 || throw(ArgumentError(
        "an axis may have at most one initial product without AxisInternodeIndex",
    ))
    return products
end

function _geometry_owner_contract(geometry_owner, organ_prototypes, prototypes, parameters, unit)
    if _leaf_geometry_scar(geometry_owner)
        return (organ_kind=:leaf, geometry_symbol=:AbscisedLeafFrame)
    end
    owner_symbol = symbol(geometry_owner)
    organ_kind = _PRODUCT_KINDS[owner_symbol]
    drawing_role = _drawing_role(owner_symbol)
    drawing = _product_drawing(parameters, unit)
    geometry_symbol = owner_symbol
    # A legacy Internode can carry any drawing. Explicit botanical roles
    # take priority when the FPA drawing describes a different organ.
    if drawing !== nothing && (owner_symbol === :Internode || drawing_role === _SHAPE_KEYS[drawing.kind])
        role = owner_symbol === :Internode ? _SHAPE_KEYS[drawing.kind] : owner_symbol
        if organ_prototypes !== nothing && haskey(organ_prototypes, role)
            geometry_symbol = role
        else
            geometry_symbol = Symbol(drawing.name)
            get!(prototypes, geometry_symbol) do
                _drawing_prototype(drawing.name)
            end
        end
    elseif !haskey(prototypes, owner_symbol)
        prototypes[owner_symbol] = PlantGeom.organ_prototype(_DEFAULT_SHAPES[drawing_role])
    end
    return (; organ_kind, geometry_symbol)
end

function _geometry_prototypes(
    internode_sides::Int,
    cap_ends::Bool,
    organ_prototypes::Union{Nothing,AbstractDict},
)
    prototypes = Dict{Symbol,PlantGeom.AbstractMeshPrototype}(
        :Internode => PlantGeom.organ_prototype(:internode; n_sides=internode_sides, cap_ends),
    )
    organ_prototypes === nothing && return prototypes

    for (organ_symbol, prototype) in pairs(organ_prototypes)
        organ_symbol isa Symbol || throw(ArgumentError(
            "organ prototype keys must be symbols",
        ))
        organ_symbol in (_DRAWABLE_PRODUCTS..., :Bud) || throw(ArgumentError(
            "unsupported prototype $organ_symbol. Use :Internode, :Leaf, :Flower, :Inflorescence, :Fruit or :Bud",
        ))
        prototype isa PlantGeom.AbstractMeshPrototype || throw(ArgumentError(
            "prototype for $organ_symbol must be a PlantGeom.AbstractMeshPrototype",
        ))
        prototypes[organ_symbol] = prototype
    end
    return prototypes
end

function _clear_runtime_scaffold_geometry!(scope)
    changed = false
    for node in traverse(scope, identity)
        symbol(node) == AMAPSIM_MTG_SYMBOLS.internode || continue
        _is_runtime_scaffold(node) || continue
        attributes = MultiScaleTreeGraph.node_attributes(node)
        for name in (:geometry, :BaseDiameterRatio)
            value = get(attributes, name, nothing)
            (value === nothing || ismissing(value)) && continue
            attributes[name] = nothing
            changed = true
        end
    end
    return changed
end

function _clear_inactive_geometry!(scope)
    changed = false
    for node in traverse(scope, identity)
        symbol(node) in _DRAWABLE_PRODUCTS || continue
        axis = _ancestor_with_symbol(node, AMAPSIM_MTG_SYMBOLS.axis)
        active = organ_is_active(node) &&
                 (axis === nothing || organ_is_active(axis))
        active && continue
        attributes = MultiScaleTreeGraph.node_attributes(node)
        for name in (:geometry, :BaseDiameterRatio)
            value = get(attributes, name, nothing)
            (value === nothing || ismissing(value)) && continue
            attributes[name] = nothing
            changed = true
        end
    end
    return changed
end

function _bending_axis_initial_reference_age(axis)
    value = _axis_initial_physiological_age(axis)
    return Float64(value) - 1.0
end

function _internode_reference_age(internode, fallback::Float64)
    return _geometry_reference_age(internode, fallback)
end

function _axis_test_position(internode, fallback::Int)
    phytomer = _leaf_geometry_scar(internode) ? internode : parent(internode)
    phytomer === nothing && return fallback
    value = get(
        MultiScaleTreeGraph.node_attributes(phytomer),
        :LegacyAxisTestIndex,
        nothing,
    )
    value === nothing && return fallback
    value isa Integer || throw(ArgumentError(
        "LegacyAxisTestIndex must be an integer for bending",
    ))
    value >= 0 || throw(DomainError(
        value,
        "LegacyAxisTestIndex cannot be negative for bending",
    ))
    return Int(value)
end

function _axis_actual_last_test_index(axis, internodes)
    positions = Int[_axis_test_position(node, position - 1) for
                    (position, node) in enumerate(internodes)]
    development_site_count = get(
        MultiScaleTreeGraph.node_attributes(axis),
        :DevelopmentSiteCount,
        nothing,
    )
    if !isnothing(development_site_count)
        development_site_count isa Integer || throw(ArgumentError(
            "axis DevelopmentSiteCount must be an integer for bending",
        ))
        push!(positions, _validate_development_count(
            development_site_count,
            "axis developmental-site count for bending",
        ))
    end
    return isempty(positions) ? 0 : maximum(positions)
end

function _projection_axis_actual_test_count(axis)
    symbol(axis) == AMAPSIM_MTG_SYMBOLS.axis || throw(ArgumentError(
        "projection metadata can only be synthesized for an :Axis node",
    ))
    scale(axis) == AMAPSIM_MTG_SCALES.axis || throw(ArgumentError(
        "an AMAPSim projection axis must use the axis MTG scale",
    ))

    value = get(
        MultiScaleTreeGraph.node_attributes(axis),
        :DevelopmentSiteCount,
        nothing,
    )
    value isa Integer || throw(ArgumentError(
        "axis DevelopmentSiteCount must be an integer for projection synthesis",
    ))
    count = _validate_development_count(
        value,
        "axis developmental-site count for projection synthesis",
    )
    ranks = Set{Int}()
    for node in traverse(axis, identity)
        symbol(node) == AMAPSIM_MTG_SYMBOLS.phytomer || continue
        _ancestor_with_symbol(node, AMAPSIM_MTG_SYMBOLS.axis) === axis || continue
        rank = get(
            MultiScaleTreeGraph.node_attributes(node),
            :LegacyAxisTestIndex,
            nothing,
        )
        rank isa Integer || throw(ArgumentError(
            "Phytomer $(node_id(node)) LegacyAxisTestIndex must be an integer for projection synthesis",
        ))
        rank = _validate_development_count(
            rank,
            "phytomer legacy axis test index for projection synthesis",
        )
        rank > 0 || throw(DomainError(
            rank,
            "phytomer legacy axis test index must be one-based for projection synthesis",
        ))
        rank <= count || throw(DomainError(
            rank,
            "phytomer legacy axis test index cannot exceed axis DevelopmentSiteCount",
        ))
        rank in ranks && throw(ArgumentError(
            "axis $(node_id(axis)) has duplicate LegacyAxisTestIndex $rank",
        ))
        push!(ranks, rank)
    end
    return count
end

function _growth_unit_internode_counts(internodes)
    counts = IdDict{Any,Int}()
    owners = IdDict{Any,Any}()
    for internode in internodes
        scope = internode
        while !isnothing(scope) &&
              symbol(scope) != AMAPSIM_MTG_SYMBOLS.growth_unit &&
              symbol(scope) != AMAPSIM_MTG_SYMBOLS.axis
            scope = parent(scope)
        end
        isnothing(scope) && throw(ArgumentError(
            "every bent internode must belong to an Axis",
        ))
        owners[internode] = scope
        counts[scope] = get(counts, scope, 0) + 1
    end
    return owners, counts
end

function _axis_geometry_random_draw(
    axis,
    randomness_ratio::Real,
    lateral::Bool,
    rng::AbstractRNG,
    required::Bool=false;
    primary_insertion::Bool=false,
)
    ((!lateral && !primary_insertion) ||
     (!required && iszero(randomness_ratio))) && return nothing
    attributes = MultiScaleTreeGraph.node_attributes(axis)
    draw = get(attributes, :GeometryRandomDraw, nothing)
    if draw === nothing
        # Primary insertion has its own persisted geometric realization.
        # Fork it without advancing the caller's existing lateral draw stream.
        draw_rng = lateral ? rng : deepcopy(rng)
        for _ in 1:4
            draw = rand(draw_rng)
        end
        axis[:GeometryRandomDraw] = draw
    end
    draw isa Real && isfinite(draw) || throw(ArgumentError(
        "GeometryRandomDraw must be a finite real number",
    ))
    0 <= draw <= 1 || throw(DomainError(
        draw,
        "GeometryRandomDraw must lie between zero and one",
    ))
    axis[:GeometryRandomDraw] = Float64(draw)
    return Float64(draw)
end

function _axis_bending_random_multiplier(randomness_ratio, lateral, draw)
    (!lateral || draw === nothing) && return 1.0
    multiplier = 1.0 + Float64(randomness_ratio) / 10.0 * draw
    multiplier > 0 || throw(DomainError(
        multiplier,
        "the randomized axis Young-modulus multiplier must be positive",
    ))
    return multiplier
end

function _axis_bending_spec(
    axis,
    internodes,
    parameters::AMAPSimParameters,
    bearer_id,
    rng::AbstractRNG,
)
    geometry = parameters.axis.geometry
    initial_reference_age = _bending_axis_initial_reference_age(axis)
    first_reference_age = _internode_reference_age(
        first(internodes),
        initial_reference_age,
    )
    final_reference_age = _internode_reference_age(
        last(internodes),
        initial_reference_age,
    )
    randomness_ratio = valueat(
        geometry.geometric_randomness_ratio,
        first_reference_age,
    )
    isfinite(randomness_ratio) || throw(ArgumentError(
        "geometric randomness ratio must be finite for bending",
    ))
    insertion_type = valueat(geometry.insertion_type, first_reference_age)
    isfinite(insertion_type) || throw(ArgumentError(
        "insertion type must be finite for geometry reconstruction",
    ))
    insertion_type == trunc(insertion_type) || throw(DomainError(
        insertion_type,
        "insertion type must be integer-valued for geometry reconstruction",
    ))
    lateral = bearer_id !== nothing
    insertion_mode = Int(insertion_type)
    lateral && !(insertion_mode in 1:9) && throw(ArgumentError(
        "only legacy insertion types 1 through 9 are currently supported",
    ))
    geometry_random_draw = _axis_geometry_random_draw(
        axis,
        randomness_ratio,
        lateral,
        rng,
        insertion_mode == 7,
        primary_insertion=insertion_mode in (1, 6, 9),
    )
    young_multiplier = _axis_bending_random_multiplier(
        randomness_ratio,
        lateral,
        geometry_random_draw,
    )
    nature = get(MultiScaleTreeGraph.node_attributes(axis), :Nature, 0)
    nature isa Real && isfinite(nature) || throw(ArgumentError(
        "axis Nature must be a finite real number for bending",
    ))
    nature == trunc(nature) || throw(DomainError(
        nature,
        "axis Nature must be integer-valued for bending",
    ))

    return (
        single_internode=Int(nature) == 2 && length(internodes) == 1,
        internode_count=length(internodes),
        insertion_type=insertion_mode,
        randomness_ratio=Float64(randomness_ratio),
        geometry_random_draw,
        young_modulus=Float64(valueat(
            geometry.young_modulus,
            initial_reference_age,
        )),
        young_multiplier,
        conicity_ratio=Float64(valueat(
            geometry.conicity,
            first_reference_age,
        )),
        inflexion_ratio=Float64(valueat(
            geometry.bending_force_location_ratio,
            initial_reference_age + 1.0,
        )),
        straightening_angle=Float64(valueat(
            geometry.straightening_angle,
            final_reference_age,
        )),
        straightening_zone=Float64(valueat(
            geometry.straightening_zone,
            final_reference_age,
        )),
        organ_bending_angle=Float64(valueat(
            geometry.organ_bending_angle,
            first_reference_age,
        )),
    )
end

function _stored_gravity_bending_hook(node, _direction_z)
    angle = get(
        MultiScaleTreeGraph.node_attributes(node),
        :GravityBendingAngle,
        nothing,
    )
    angle === nothing && return nothing
    angle isa Real && isfinite(angle) || throw(ArgumentError(
        "GravityBendingAngle must be a finite real angle in radians",
    ))
    return Float64(angle)
end

"""
    synthesize_projection_metadata!(axis, parameters;
        growth_unit_test_count, growth_unit_end_time,
        growth_unit_duration, output_time, epsilon=1.0e-6)

Opt an imported or hand-built ended AMAPSim axis into the same theoretical
geometry-horizon projection used by a live simulation. The numerical
developmental horizon is read from the axis `DevelopmentSiteCount`; failed
tests and cycle tails therefore remain represented without public placeholder
nodes.
The other values must be supplied explicitly in one consistent internal
development-clock convention; this function does not define or infer a public
calendar, thermal-time, or botanical-stage meaning.

The function stores `TheoreticalGrowthUnitTestCount`,
`TheoreticalGrowthUnitEndTime`, `TheoreticalGrowthUnitDuration`, and
`ProjectedTheoreticalTestCount` on `axis`. It also refreshes realized internode
dimensions, `IndexFromTheoreticalEnd`, sympodial maturation, and lateral
insertion maturation without adding botanical nodes or events. Call
[`build_geometry!`](@ref) afterward to materialize geometry from the refreshed
attributes.
"""
function synthesize_projection_metadata!(
    axis::Node,
    parameters::AMAPSimParameters;
    growth_unit_test_count::Integer,
    growth_unit_end_time::Real,
    growth_unit_duration::Real,
    output_time::Real,
    epsilon::Real=1.0e-6,
)
    actual_test_count = _projection_axis_actual_test_count(axis)
    attributes = MultiScaleTreeGraph.node_attributes(axis)
    state = get(attributes, :State, nothing)
    state isa AbstractString && lowercase(strip(state)) in ("ended", "dead") ||
        throw(ArgumentError(
            "projection metadata requires an axis whose State is \"ended\" or \"dead\"",
        ))
    unit_test_count = _validate_development_count(
        growth_unit_test_count,
        "growth-unit test count for projection synthesis",
    )
    projected_test_count = projected_axis_test_count(
        actual_test_count,
        unit_test_count,
        growth_unit_end_time,
        output_time,
        growth_unit_duration;
        epsilon,
    )

    _update_axis_dimensions!(
        axis,
        actual_test_count,
        parameters;
        theoretical_test_count=projected_test_count,
    )
    axis[:TheoreticalGrowthUnitTestCount] = unit_test_count
    axis[:TheoreticalGrowthUnitEndTime] = Float64(growth_unit_end_time)
    axis[:TheoreticalGrowthUnitDuration] = Float64(growth_unit_duration)
    axis[:ProjectedTheoreticalTestCount] = projected_test_count
    return axis
end

mutable struct _BendingResultCell
    angle::Union{Nothing,Float64}
end

const _GEOMETRY_FRAME_ATTRIBUTE_COLUMNS = (
    (:GeometryDirectionX, :GeometryDirectionY, :GeometryDirectionZ),
    (:GeometrySecondaryX, :GeometrySecondaryY, :GeometrySecondaryZ),
    (:GeometryNormalX, :GeometryNormalY, :GeometryNormalZ),
)

const _GEOMETRY_LIGHT_DIRECTION_ATTRIBUTES = (
    :GeometryLightDirectionX,
    :GeometryLightDirectionY,
    :GeometryLightDirectionZ,
)

mutable struct _FrameResultCell
    frame::Union{Nothing,Matrix{Float64}}
    phyllotaxy::Union{Nothing,Float64}
end

_FrameResultCell(frame) = _FrameResultCell(frame, nothing)

function _clear_geometry_frame_attributes!(attributes)
    for column in _GEOMETRY_FRAME_ATTRIBUTE_COLUMNS
        for name in column
            pop!(attributes, name, nothing)
        end
    end
    return attributes
end

function _clear_geometry_light_direction_attributes!(attributes)
    for name in _GEOMETRY_LIGHT_DIRECTION_ATTRIBUTES
        pop!(attributes, name, nothing)
    end
    return attributes
end

@inline function _clear_geometry_attribute_value!(attributes, name::Symbol)
    if attributes isa MultiScaleTreeGraph.ColumnarAttrs
        value = get(attributes, name, nothing)
        (value === nothing || ismissing(value)) && return attributes
        attributes[name] = nothing
    else
        pop!(attributes, name, nothing)
    end
    return attributes
end

function _clear_geometry_frame_attribute_values!(attributes)
    for column in _GEOMETRY_FRAME_ATTRIBUTE_COLUMNS
        for name in column
            _clear_geometry_attribute_value!(attributes, name)
        end
    end
    return attributes
end

function _clear_geometry_light_direction_attribute_values!(attributes)
    for name in _GEOMETRY_LIGHT_DIRECTION_ATTRIBUTES
        _clear_geometry_attribute_value!(attributes, name)
    end
    return attributes
end

function _geometry_light_direction_from_attributes(attributes)
    present = [
        get(attributes, name, nothing) !== nothing for
        name in _GEOMETRY_LIGHT_DIRECTION_ATTRIBUTES
    ]
    any(present) || return nothing
    all(present) || throw(ArgumentError(
        "stored geometry light direction must provide all three components",
    ))
    return _geometry_direction3(
        [attributes[name] for name in _GEOMETRY_LIGHT_DIRECTION_ATTRIBUTES],
        "stored geometry light direction",
    )
end

function _geometry_frame_from_attributes(attributes)
    names = Iterators.flatten(_GEOMETRY_FRAME_ATTRIBUTE_COLUMNS)
    present = [get(attributes, name, nothing) !== nothing for name in names]
    any(present) || return nothing
    all(present) || throw(ArgumentError(
        "stored geometry frame attributes must provide all three frame axes",
    ))

    frame = Matrix{Float64}(undef, 3, 3)
    for (column_index, column) in enumerate(_GEOMETRY_FRAME_ATTRIBUTE_COLUMNS)
        for (row_index, name) in enumerate(column)
            value = attributes[name]
            value isa Real && isfinite(value) || throw(ArgumentError(
                "$name must be a finite real geometry-frame component",
            ))
            frame[row_index, column_index] = Float64(value)
        end
    end
    return frame
end

function _store_geometry_frame!(node, frame::AbstractMatrix)
    size(frame) == (3, 3) || throw(ArgumentError(
        "a realized geometry frame must be a 3 × 3 matrix",
    ))
    for (column_index, column) in enumerate(_GEOMETRY_FRAME_ATTRIBUTE_COLUMNS)
        for (row_index, name) in enumerate(column)
            node[name] = Float64(frame[row_index, column_index])
        end
    end
    return node
end

function _absolute_insertion_frame(insertion_angle::Real, phyllotaxy::Real)
    for (name, value) in (
        ("insertion angle", insertion_angle),
        ("phyllotaxy", phyllotaxy),
    )
        value isa Real && isfinite(value) || throw(ArgumentError(
            "$name must be finite and real for absolute insertion",
        ))
    end
    insertion = Float64(insertion_angle)
    azimuth = Float64(phyllotaxy)
    ci, si = cos(insertion), sin(insertion)
    ca, sa = cos(azimuth), sin(azimuth)
    gravity_frame = [
        0.0 0.0 -1.0
        0.0 1.0 0.0
        1.0 0.0 0.0
    ]
    around_length = [
        1.0 0.0 0.0
        0.0 ca -sa
        0.0 sa ca
    ]
    around_secondary = [
        ci 0.0 si
        0.0 1.0 0.0
        -si 0.0 ci
    ]
    return gravity_frame * around_length * around_secondary
end

function _stored_frame_orientation_hook(node, _rotation, length_axis)
    frame = _geometry_frame_from_attributes(
        MultiScaleTreeGraph.node_attributes(node),
    )
    frame === nothing && return nothing
    length_axis == :x || throw(ArgumentError(
        "AMAPSim persisted geometry frames require PlantGeom's local +X length axis",
    ))
    # The stored absolute insertion frame already includes source plagiotropy.
    # Reapplying PlantGeom's projection would round the frame a second time.
    MultiScaleTreeGraph.node_attributes(node)[:Plagiotropy] = false
    return frame
end

const _BEARER_FRAME_DRIFT_TOLERANCE = sqrt(eps(Float64))

function _condition_bearer_frame(frame)
    frame isa AbstractMatrix || throw(ArgumentError(
        "bearer frame must be a 3 × 3 matrix",
    ))
    size(frame) == (3, 3) || throw(ArgumentError(
        "bearer frame must be a 3 × 3 matrix",
    ))
    all(value -> value isa Real && isfinite(value), frame) || throw(
        ArgumentError("bearer frame must contain only finite real components"),
    )
    realized = Matrix{Float64}(frame)
    identity3 = Matrix{Float64}(LinearAlgebra.I, 3, 3)
    gram_deviation = maximum(abs, realized' * realized - identity3)
    determinant = LinearAlgebra.det(realized)
    gram_deviation <= _BEARER_FRAME_DRIFT_TOLERANCE || throw(ArgumentError(
        "bearer frame drift exceeds the numerical conditioning tolerance",
    ))
    abs(determinant - 1.0) <= _BEARER_FRAME_DRIFT_TOLERANCE || throw(
        ArgumentError("bearer frame must be a proper right-handed frame"),
    )

    main = realized[:, 1]
    main /= LinearAlgebra.norm(main)
    secondary = realized[:, 2] - LinearAlgebra.dot(realized[:, 2], main) * main
    secondary_norm = LinearAlgebra.norm(secondary)
    secondary_norm > _BEARER_FRAME_DRIFT_TOLERANCE || throw(ArgumentError(
        "bearer frame has a degenerate secondary axis",
    ))
    secondary /= secondary_norm
    normal = LinearAlgebra.cross(main, secondary)
    normal /= LinearAlgebra.norm(normal)
    if LinearAlgebra.dot(normal, realized[:, 3]) < 0.0
        secondary .*= -1.0
        normal .*= -1.0
    end
    return _geometry_frame3(hcat(main, secondary, normal), "bearer frame")
end

function _legacy_bending_secondary(main, vertical_target::Float32)
    x, y, z = main
    # projection_plan checks the unnormalized projection before normalization.
    # The native default light has magnitude 100; final gravity has magnitude 1.
    secondary = Float32[-x * z * vertical_target, -y * z * vertical_target,
        (1.0f0 - z * z) * vertical_target]
    magnitude2 = secondary[1]^2 + secondary[2]^2 + secondary[3]^2
    magnitude2 < 1.0e-4 && return Float32[1, 0, 0]
    return secondary / sqrt(magnitude2)
end

function _legacy_bending_rotate(vector, axis, angle::Float32; vector_order=false)
    # Native Matrix4/Vector3 rotations do not normalize the rotation axis.
    # Their two multiplication orders differ in Float32 rounding.
    x, y, z = axis
    c, s = Float32(cos(Float64(angle))), Float32(sin(Float64(angle)))
    t = 1.0f0 - c
    xx, xy, xz, yy, yz, zz = if vector_order
        (x*x*t, x*y*t, x*z*t, y*y*t, y*z*t, z*z*t)
    else
        (t*x*x, t*x*y, t*x*z, t*y*y, t*y*z, t*z*z)
    end
    sx, sy, sz = s*x, s*y, s*z
    a, b, d = vector
    return Float32[(xx+c)*a + (xy-sz)*b + (xz+sy)*d,
        (xy+sz)*a + (yy+c)*b + (yz-sx)*d,
        (xz-sy)*a + (yz+sx)*b + (zz+c)*d]
end

function _legacy_gravity_bending_frame(frame, angle::Real)
    isfinite(angle) || throw(ArgumentError(
        "gravity bending angle must be finite",
    ))
    realized = _geometry_frame3(frame, "pre-bending frame")
    main = Float32.(realized[:, 1])
    # axeInsertionOn aliases current/reference only in this bending stage.
    # Even zero bending invokes the guard and the final determine_plagio.
    if abs(main[1]) < 1.0e-4 && abs(main[2]) < 1.0e-4
        main[1] = Float32(1.0e-4)
    end
    secondary = _legacy_bending_secondary(main, 100.0f0)
    normal = _legacy_bending_rotate(secondary, main, Float32(π / 2);
        vector_order=true)
    bent = _legacy_bending_rotate(main, normal, Float32(angle))
    secondary = Float64.(_legacy_bending_secondary(bent, 1.0f0))
    return _proper_legacy_geometry_frame(bent, secondary)
end

function _proper_legacy_geometry_frame(direction, transverse)
    main = Float64.(direction)
    secondary = Float64.(transverse)
    main /= LinearAlgebra.norm(main)
    # Preserve the native main direction and transverse phase while satisfying
    # PlantGeom's proper-frame contract. Native fallback frames can be skewed.
    secondary -= LinearAlgebra.dot(secondary, main) * main
    secondary /= LinearAlgebra.norm(secondary)
    normal = LinearAlgebra.cross(main, secondary)
    return _geometry_frame3(hcat(main, secondary, normal), "legacy geometry frame")
end

function _legacy_relative_insertion_frame(frame, insertion::Real, phyllotaxy::Real,
    mode::Integer)
    mode in (1, 6, 9) || throw(ArgumentError("legacy relative insertion requires mode 1, 6, or 9"))
    all(isfinite, (insertion, phyllotaxy)) || throw(ArgumentError(
        "legacy relative insertion angles must be finite",
    ))
    current = Float32.(_geometry_frame3(frame, "insertion reference frame"))
    reference_main = copy(current[:, 1])
    if abs(reference_main[1]) < 1.0e-4 && abs(reference_main[2]) < 1.0e-4
        reference_main[1] = Float32(1.0e-4)
    end
    # Primary and lateral insertions use separate current/reference matrices:
    # the guard changes rotation axes, not the initial current main itself.
    reference_normal = current[:, 3]
    inserted = hcat((_legacy_bending_rotate(
        _legacy_bending_rotate(current[:, column], reference_normal, -Float32(insertion)),
        reference_main, Float32(phyllotaxy),
    ) for column in 1:3)...)
    secondary = mode == 6 ? _legacy_bending_secondary(inserted[:, 1], 1.0f0) :
                inserted[:, 2]
    return _proper_legacy_geometry_frame(inserted[:, 1], secondary)
end

function _bearer_deviation_random_draw(rng::AbstractRNG)
    dedicated_rng = deepcopy(rng)
    draw = 0.0
    for _ in 1:4
        draw = rand(dedicated_rng)
    end
    draw isa Real && isfinite(draw) || throw(ArgumentError(
        "the dedicated bearer-deviation geometry draw must be finite and real",
    ))
    0 <= draw <= 1 || throw(DomainError(
        draw,
        "the dedicated bearer-deviation geometry draw must lie between zero and one",
    ))
    return Float64(draw)
end

function _resolve_bearer_deviation_random_draw!(scope, rng::AbstractRNG)
    records_by_node = Tuple{Any,Vector{_BearerDeviationRecord}}[]
    records = _BearerDeviationRecord[]
    for node in traverse(scope, identity)
        node_records = _bearer_deviation_records(node)
        isempty(node_records) && continue
        push!(records_by_node, (node, node_records))
        append!(records, node_records)
    end
    isempty(records) && return nothing

    stored_draws = unique(record.random_draw for record in records if
                          record.random_draw !== nothing)
    length(stored_draws) <= 1 || throw(ArgumentError(
        "bearer-deviation records must share one dedicated geometry draw",
    ))
    draw = isempty(stored_draws) ? _bearer_deviation_random_draw(rng) :
           only(stored_draws)
    draw isa Real && isfinite(draw) || throw(ArgumentError(
        "stored bearer-deviation geometry draw must be finite and real",
    ))
    0 <= draw <= 1 || throw(DomainError(
        draw,
        "stored bearer-deviation geometry draw must lie between zero and one",
    ))
    for record in records
        record.random_draw = Float64(draw)
    end
    for (node, node_records) in records_by_node
        _sync_bearer_deviation_records!(node, node_records)
    end
    return Float64(draw)
end

function _bearer_deviation_runtime_scaffold_growth_unit(
    growth_unit,
    bearer_axis,
)
    for node in traverse(growth_unit, identity)
        symbol(node) == AMAPSIM_MTG_SYMBOLS.internode || continue
        _mtg_owner_axis(node) === bearer_axis || continue
        _mtg_scope(
            node,
            AMAPSIM_MTG_SYMBOLS.growth_unit,
        ) === growth_unit || continue
        _is_runtime_scaffold(node) && return true
    end
    return false
end

function _bearer_deviation_growth_unit_count(bearer_axis)
    growth_units = traverse(
        bearer_axis,
        identity;
        type=typeof(bearer_axis),
        filter_fun=node -> begin
            symbol(node) == AMAPSIM_MTG_SYMBOLS.growth_unit || return false
            _ancestor_with_symbol(node, AMAPSIM_MTG_SYMBOLS.axis) ===
                bearer_axis || return false
            return !_bearer_deviation_runtime_scaffold_growth_unit(
                node,
                bearer_axis,
            )
        end,
    )
    realized_count = length(growth_units)
    realized_count > 0 || throw(ArgumentError(
        "a bearer-deviation successor must belong to an axis with a growth unit",
    ))

    attributes = MultiScaleTreeGraph.node_attributes(bearer_axis)
    actual_test_count = get(attributes, :DevelopmentSiteCount, nothing)
    projected_test_count = get(
        attributes,
        :ProjectedTheoreticalTestCount,
        nothing,
    )
    growth_unit_test_count = get(
        attributes,
        :TheoreticalGrowthUnitTestCount,
        nothing,
    )
    any(value -> value === nothing || ismissing(value), (
        actual_test_count,
        projected_test_count,
        growth_unit_test_count,
    )) && return realized_count

    actual_count = _validate_development_count(
        actual_test_count,
        "actual bearer test count for deviation",
    )
    projected_count = _validate_development_count(
        projected_test_count,
        "projected bearer test count for deviation",
    )
    projected_count >= actual_count || throw(DomainError(
        projected_count,
        "projected bearer test count cannot be smaller than the actual count",
    ))
    additional_tests = projected_count - actual_count
    iszero(additional_tests) && return realized_count

    unit_test_count = _validate_development_count(
        growth_unit_test_count,
        "theoretical growth-unit test count for deviation",
    )
    unit_test_count > 0 || throw(DomainError(
        unit_test_count,
        "a projected bearer growth unit must contain at least one test",
    ))
    additional_units, remainder = divrem(additional_tests, unit_test_count)
    iszero(remainder) || throw(ArgumentError(
        "projected bearer tests must contain a whole number of growth units",
    ))
    return Base.Checked.checked_add(realized_count, additional_units)
end

function _bearer_deviation_position_from_tip(bearer_axis, successor_source)
    growth_unit = _mtg_scope(
        successor_source,
        AMAPSIM_MTG_SYMBOLS.growth_unit,
    )
    symbol(growth_unit) == AMAPSIM_MTG_SYMBOLS.growth_unit || throw(
        ArgumentError(
            "a bearer-deviation successor must belong to a GrowthUnit",
        ),
    )
    growth_unit_index = _validate_development_count(
        growth_unit[:GrowthUnitIndex],
        "successor growth-unit index for bearer deviation",
    )
    growth_unit_index > 0 || throw(DomainError(
        growth_unit_index,
        "successor growth-unit index must be one-based",
    ))
    total_growth_units = _bearer_deviation_growth_unit_count(bearer_axis)
    growth_unit_index <= total_growth_units || throw(DomainError(
        growth_unit_index,
        "successor growth-unit index cannot exceed the projected bearer count",
    ))
    return total_growth_units - (growth_unit_index - 1) - 2
end

function _bearer_deviation_virtual_phyllotaxy(
    parameters,
    bearer_axis,
    successor_source,
    record::_BearerDeviationRecord,
)
    successor_phytomer = parent(successor_source)
    successor_phytomer !== nothing &&
        symbol(successor_phytomer) == AMAPSIM_MTG_SYMBOLS.phytomer || throw(
        ArgumentError(
            "a bearer-deviation successor must be owned by a Phytomer",
        ),
    )
    # The C++ virtual branch is always assigned lpIndex=0. Julia's matching
    # lateral production is therefore index 1, independently of which real
    # lateral production emitted the (possibly self-pruned) branch.
    return _branch_phyllotaxy(
        parameters,
        bearer_axis,
        successor_phytomer,
        1,
        record.whorl_slot,
        record.whorl_size,
    )
end

function _resolve_bearer_deviation_angle!(
    record::_BearerDeviationRecord,
    parameters::AMAPSimParameters,
)
    record.angle === nothing || return record.angle
    reference_age = Float64(
        Int(trunc(record.child_initial_physiological_age)) - 1,
    )
    angle = valueat(
        parameters.axis.geometry.bearing_axis_deviation_angle,
        reference_age,
    )
    angle isa Real && isfinite(angle) || throw(ArgumentError(
        "bearing-axis deviation angle must be finite at geometry reconstruction",
    ))
    record.angle = Float64(angle)
    return record.angle
end

function _bearing_deviation_child_frame(
    bearer_frame,
    record::_BearerDeviationRecord,
    parameters::AMAPSimParameters,
    virtual_phyllotaxy::Real,
    position_from_tip::Int,
    light_direction,
)
    geometry = parameters.axis.geometry
    reference_age = Float64(
        Int(trunc(record.child_initial_physiological_age)) - 1,
    )
    insertion_type = valueat(geometry.insertion_type, reference_age)
    insertion_type isa Real && isfinite(insertion_type) || throw(ArgumentError(
        "insertion type must be finite for bearer-deviation reconstruction",
    ))
    insertion_type == trunc(insertion_type) || throw(DomainError(
        insertion_type,
        "insertion type must be integer-valued for bearer-deviation reconstruction",
    ))
    mode = Int(insertion_type)
    mode in 1:9 || throw(ArgumentError(
        "only legacy insertion types 1 through 9 support bearer deviation",
    ))
    randomness_ratio = valueat(
        geometry.geometric_randomness_ratio,
        reference_age,
    )
    randomness_ratio isa Real && isfinite(randomness_ratio) || throw(
        ArgumentError(
            "geometric randomness ratio must be finite for bearer deviation",
        ),
    )
    insertion_angle = branch_insertion_angle(
        geometry,
        reference_age,
        position_from_tip,
    )
    insertion_angle isa Real && isfinite(insertion_angle) || throw(
        ArgumentError(
            "matured insertion angle must be finite for bearer deviation",
        ),
    )
    virtual_phyllotaxy isa Real && isfinite(virtual_phyllotaxy) || throw(
        ArgumentError(
            "LP-1 virtual phyllotaxy must be finite for bearer deviation",
        ),
    )
    draw = record.random_draw
    draw isa Real && isfinite(draw) || throw(ArgumentError(
        "bearer-deviation record is missing its dedicated geometry draw",
    ))
    0 <= draw <= 1 || throw(DomainError(
        draw,
        "bearer-deviation geometry draw must lie between zero and one",
    ))

    bearer = _condition_bearer_frame(bearer_frame)
    realized = if mode == 3
        (insertion_angle=0.0, phyllotaxy=0.0)
    elseif mode == 7
        random_absolute_insertion_angles(draw)
    elseif mode == 8
        (
            insertion_angle=Float64(insertion_angle),
            phyllotaxy=0.0,
        )
    else
        randomized_insertion_angles(
            insertion_angle,
            virtual_phyllotaxy,
            randomness_ratio,
            draw,
        )
    end
    if mode == 5
        realized = (
            insertion_angle=realized.insertion_angle,
            phyllotaxy=pseudo_plagiotropic_phyllotaxy(
                realized.phyllotaxy,
                clamp(Float64(bearer[3, 1]), -1.0, 1.0),
            ),
        )
    end

    if mode in (1, 9)
        return normal_axis_insertion_frame(
            bearer,
            realized.insertion_angle,
            realized.phyllotaxy,
        )
    elseif mode == 2
        return plagiotropic_insertion_frame(
            bearer,
            realized.insertion_angle,
            realized.phyllotaxy,
        )
    elseif mode == 3
        return bearer
    elseif mode == 4 || mode == 7
        return _absolute_insertion_frame(
            realized.insertion_angle,
            realized.phyllotaxy,
        )
    elseif mode == 5
        return pseudo_plagiotropic_insertion_frame(
            bearer,
            realized.insertion_angle,
            realized.phyllotaxy,
        )
    elseif mode == 6
        return _legacy_relative_insertion_frame(
            bearer,
            realized.insertion_angle,
            realized.phyllotaxy,
            6,
        )
    end
    light_direction === nothing && throw(ArgumentError(
        "insertion mode 8 bearer deviation requires build_geometry!'s light_direction keyword",
    ))
    return light_directed_insertion_frame(
        bearer[:, 1],
        realized.insertion_angle,
        light_direction,
    )
end

function _bearing_deviation_rotation_axis(child_frame, bearer_frame)
    child = _geometry_frame3(child_frame, "virtual borne-axis frame")
    bearer = _geometry_frame3(bearer_frame, "pre-deviation bearer frame")
    axis = LinearAlgebra.cross(child[:, 1], bearer[:, 1])
    magnitude = LinearAlgebra.norm(axis)
    if iszero(magnitude)
        return (0.0, 1.0, 0.0)
    end
    axis ./= magnitude
    return Tuple(axis)
end

function _apply_bearer_deviation_records(frame, records, axes)
    length(records) == length(axes) || throw(ArgumentError(
        "bearer-deviation records and rotation axes must have equal lengths",
    ))
    realized = _geometry_frame3(frame, "pre-deviation bearer frame")
    for (record, axis) in zip(records, axes)
        angle = record.angle
        angle isa Real && isfinite(angle) || throw(ArgumentError(
            "bearer deviation has no persisted angle; rebuild once with parameters",
        ))
        realized = _rotate_geometry_frame(realized, collect(axis), angle)
    end
    return _geometry_frame3(realized, "borne-axis-deviated bearer frame")
end

function _dynamic_bearer_deviation_hook(
    parameters,
    contexts,
    light_direction,
)
    return function (node, frame, realized_frames)
        context = get(contexts, node, nothing)
        context === nothing && return nothing
        haskey(realized_frames, context.previous_view) || throw(ArgumentError(
            "the previous bearer frame was not reconstructed before its deviation successor",
        ))
        previous_frame = realized_frames[context.previous_view]
        position_from_tip = _bearer_deviation_position_from_tip(
            context.bearer_axis,
            context.successor_source,
        )
        axes = NTuple{3,Float64}[]
        sizehint!(axes, length(context.records))
        for record in context.records
            _resolve_bearer_deviation_angle!(record, parameters)
            virtual_phyllotaxy = _bearer_deviation_virtual_phyllotaxy(
                parameters,
                context.bearer_axis,
                context.successor_source,
                record,
            )
            child_frame = _bearing_deviation_child_frame(
                previous_frame,
                record,
                parameters,
                virtual_phyllotaxy,
                position_from_tip,
                light_direction,
            )
            axis = _bearing_deviation_rotation_axis(child_frame, frame)
            record.rotation_axis = axis
            push!(axes, axis)
        end
        _sync_bearer_deviation_records!(
            context.record_source,
            context.records,
        )
        return _apply_bearer_deviation_records(frame, context.records, axes)
    end
end

function _stored_bearer_deviation_hook(contexts)
    return function (node, frame, _realized_frames)
        context = get(contexts, node, nothing)
        context === nothing && return nothing
        axes = NTuple{3,Float64}[]
        sizehint!(axes, length(context.records))
        for record in context.records
            record.angle === nothing && throw(ArgumentError(
                "bearer deviation has no persisted angle; rebuild once with parameters",
            ))
            record.rotation_axis === nothing && throw(ArgumentError(
                "bearer deviation has no persisted rotation axis; rebuild once with parameters",
            ))
            push!(axes, record.rotation_axis)
        end
        return _apply_bearer_deviation_records(frame, context.records, axes)
    end
end

function _source_frame_orientation_hook(
    frame_hook,
    bending_hook,
    bearer_deviation_hook;
    realized_frames=IdDict{Any,Matrix{Float64}}(),
)
    return function (node, rotation, length_axis)
        attributes = MultiScaleTreeGraph.node_attributes(node)
        primary_initial_value = get(
            attributes,
            :GeometryPrimaryInitialFrame,
            false,
        )
        primary_initial = if primary_initial_value isa Bool
            primary_initial_value
        elseif primary_initial_value === nothing ||
               ismissing(primary_initial_value)
            false
        else
            throw(ArgumentError(
                "GeometryPrimaryInitialFrame must be a boolean",
            ))
        end
        # PlantGeom's root-alignment frame uses a different transverse phase
        # than the legacy default frame. Establish the source phase once; all
        # later bending steps use the source gravity releveling rules.
        replacement = if primary_initial
            source_frame = _plagiotropic_reference_frame(
                rotation[:, 1],
                (0.0, 0.0, 1.0),
            )
            inserted = frame_hook(node, source_frame, length_axis)
            inserted === nothing ? source_frame : inserted
        else
            frame_hook(node, rotation, length_axis)
        end
        frame = replacement === nothing ? rotation : replacement
        length_axis == :x || throw(ArgumentError(
            "AMAPSim source bending requires PlantGeom's local +X length axis",
        ))
        direction = frame[:, 1]
        direction /= LinearAlgebra.norm(direction)
        angle = bending_hook(node, clamp(direction[3], -1.0, 1.0))
        bent_frame = angle === nothing ? frame :
                     _legacy_gravity_bending_frame(frame, angle)
        deviated_frame = bearer_deviation_hook(
            node,
            bent_frame,
            realized_frames,
        )
        realized = deviated_frame === nothing ? bent_frame : deviated_frame
        realized_frames[node] = realized
        if replacement === nothing && angle === nothing &&
           deviated_frame === nothing
            return nothing
        end
        return realized
    end
end

function _record_absolute_frame!(
    attributes,
    frame::AbstractMatrix;
    phyllotaxy=nothing,
)
    cell = get(attributes, :FrameResultCell, nothing)
    cell isa _FrameResultCell || throw(ArgumentError(
        "FrameResultCell is absent while recording an absolute insertion frame",
    ))
    cell.frame = Matrix{Float64}(frame)
    if phyllotaxy !== nothing
        phyllotaxy isa Real && isfinite(phyllotaxy) || throw(ArgumentError(
            "recorded frame phyllotaxy must be finite and real",
        ))
        cell.phyllotaxy = Float64(phyllotaxy)
    end
    return frame
end

function _dynamic_frame_orientation_hook(node, _rotation, length_axis)
    attributes = MultiScaleTreeGraph.node_attributes(node)
    cell = get(attributes, :FrameResultCell, nothing)
    cell === nothing && return nothing
    cell isa _FrameResultCell || throw(ArgumentError(
        "FrameResultCell must be an AMAPSim frame result cell",
    ))
    length_axis == :x || throw(ArgumentError(
        "AMAPSim dynamic insertion frames require PlantGeom's local +X length axis",
    ))
    mode = get(attributes, :GeometryInsertionMode, nothing)
    mode isa Integer && mode in (1, 2, 4, 5, 6, 7, 8, 9) || throw(ArgumentError(
        "a dynamic insertion frame requires legacy mode 1, 2, 4, 5, 6, 7, 8, or 9",
    ))
    insertion = get(attributes, :GeometryInsertionAngle, nothing)
    phyllotaxy = get(attributes, :GeometryPhyllotaxy, nothing)
    bearer_frame = if mode in (1, 2, 5, 6, 9)
        _condition_bearer_frame(_rotation)
    else
        _rotation
    end
    primary = get(attributes, :GeometryPrimaryInitialFrame, false) === true
    frame, realized_phyllotaxy = if primary && mode in (1, 6, 9)
        (_legacy_relative_insertion_frame(bearer_frame, insertion, phyllotaxy, mode), nothing)
    elseif mode in (1, 9)
        (
            normal_axis_insertion_frame(
                bearer_frame,
                insertion,
                phyllotaxy,
            ),
            nothing,
        )
    elseif mode == 2
        (
            plagiotropic_insertion_frame(
                bearer_frame,
                insertion,
                phyllotaxy,
            ),
            nothing,
        )
    elseif mode == 5
        ordinary_phyllotaxy = phyllotaxy
        realized = pseudo_plagiotropic_phyllotaxy(
                ordinary_phyllotaxy,
                clamp(Float64(bearer_frame[3, 1]), -1.0, 1.0),
        )
        (
            pseudo_plagiotropic_insertion_frame(
                bearer_frame,
                insertion,
                realized,
            ),
            realized,
        )
    elseif mode == 6
        (
            _legacy_relative_insertion_frame(
                bearer_frame,
                insertion,
                phyllotaxy,
                6,
            ),
            nothing,
        )
    elseif mode == 8
        light_direction = _geometry_light_direction_from_attributes(attributes)
        light_direction === nothing && throw(ArgumentError(
            "insertion mode 8 requires a light direction",
        ))
        (
            light_directed_insertion_frame(
                _rotation[:, 1],
                insertion,
                light_direction,
            ),
            nothing,
        )
    else
        (_absolute_insertion_frame(insertion, phyllotaxy), nothing)
    end
    return _record_absolute_frame!(
        attributes,
        frame;
        phyllotaxy=realized_phyllotaxy,
    )
end

function _record_bending_angle!(attributes, angle::Real)
    cell = get(attributes, :BendingResultCell, nothing)
    cell isa _BendingResultCell || throw(ArgumentError(
        "BendingResultCell is absent while recording bending",
    ))
    realized = Float64(angle)
    cell.angle = realized
    attributes[:GravityBendingAngle] = realized
    return realized
end

function _dynamic_gravity_bending_hook(specs)
    initialization = Dict{Int,AxisBendingInitialization{Float64}}()
    straightening = Dict{Int,TerminalStraighteningState{Float64}}()
    return function (node, direction_z)
        attributes = MultiScaleTreeGraph.node_attributes(node)
        axis_id = get(attributes, :BendingAxisID, nothing)
        axis_id === nothing && return nothing
        axis_id isa Integer || throw(ArgumentError(
            "BendingAxisID must be an integer",
        ))
        id = Int(axis_id)
        haskey(specs, id) || throw(ArgumentError(
            "bending parameters are absent for axis $id",
        ))
        spec = specs[id]
        position = get(attributes, :BendingInternodePosition, nothing)
        position isa Integer || throw(ArgumentError(
            "BendingInternodePosition must be an integer",
        ))

        if spec.single_internode
            position == 0 || throw(ArgumentError(
                "a single-internode bending axis has an invalid position",
            ))
            angle = single_internode_bending_angle(
                spec.organ_bending_angle,
                direction_z,
            )
            return _record_bending_angle!(attributes, angle)
        end

        if position == 0
            profile = initialize_axis_bending(
                spec.young_modulus,
                direction_z,
                spec.internode_count,
                spec.conicity_ratio;
                young_multiplier=spec.young_multiplier,
            )
            remaining = get(
                attributes,
                :BendingTheoreticalTestsRemaining,
                nothing,
            )
            remaining isa Integer || throw(ArgumentError(
                "BendingTheoreticalTestsRemaining must be an integer",
            ))
            initialization[id] = profile
            straightening[id] = initialize_terminal_straightening(
                direction_z,
                remaining,
                spec.straightening_angle,
                spec.straightening_zone,
            )
            return nothing
        end

        haskey(initialization, id) || throw(ArgumentError(
            "axis $id bending was not initialized at its first internode",
        ))
        growth_unit_count = get(
            attributes,
            :BendingGrowthUnitInternodeCount,
            nothing,
        )
        growth_unit_count isa Integer || throw(ArgumentError(
            "BendingGrowthUnitInternodeCount must be an integer",
        ))
        actual_from_end = get(
            attributes,
            :BendingActualTestsFromEnd,
            nothing,
        )
        actual_from_end isa Integer || throw(ArgumentError(
            "BendingActualTestsFromEnd must be an integer",
        ))
        ordinary = axis_bending_increment(
            initialization[id],
            direction_z,
            spec.young_modulus,
            position,
            growth_unit_count,
            spec.internode_count,
            spec.inflexion_ratio,
        )
        step = apply_terminal_straightening(
            straightening[id],
            ordinary,
            direction_z,
            actual_from_end,
            spec.straightening_angle,
            spec.straightening_zone,
        )
        straightening[id] = step.state
        angle = -step.bending_increment
        return _record_bending_angle!(attributes, angle)
    end
end

function _validated_axis_bearer_phytomer(axis)
    phytomer = parent(axis)
    !isnothing(phytomer) && symbol(phytomer) == AMAPSIM_MTG_SYMBOLS.phytomer ||
        throw(ArgumentError(
            "lateral axis $(node_id(axis)) must be a direct child of a Phytomer",
        ))
    attributes = MultiScaleTreeGraph.node_attributes(axis)
    bearer_phytomer_id = get(attributes, :BearerPhytomerID, nothing)
    bearer_phytomer_id isa Integer || throw(ArgumentError(
        "lateral axis $(node_id(axis)) requires an integer BearerPhytomerID",
    ))
    bearer_phytomer_id == node_id(phytomer) || throw(ArgumentError(
        "lateral axis $(node_id(axis)) BearerPhytomerID disagrees with its MTG parent",
    ))
    bearer_axis = _mtg_owner_axis(phytomer)
    bearer_axis_id = get(attributes, :BearerAxisID, nothing)
    bearer_axis_id isa Integer || throw(ArgumentError(
        "lateral axis $(node_id(axis)) requires an integer BearerAxisID",
    ))
    bearer_axis_id == node_id(bearer_axis) || throw(ArgumentError(
        "lateral axis $(node_id(axis)) BearerAxisID disagrees with its bearer Phytomer owner",
    ))
    bearer_phytomer_index = get(
        attributes,
        :BearerAxisPhytomerIndex,
        nothing,
    )
    bearer_phytomer_index isa Integer || throw(ArgumentError(
        "lateral axis $(node_id(axis)) requires an integer BearerAxisPhytomerIndex",
    ))
    bearer_phytomer_index > 0 || throw(DomainError(
        bearer_phytomer_index,
        "BearerAxisPhytomerIndex must be positive",
    ))
    bearer_phytomer_index == get(
        MultiScaleTreeGraph.node_attributes(phytomer),
        :AxisPhytomerIndex,
        nothing,
    ) || throw(ArgumentError(
        "lateral axis $(node_id(axis)) bearer phytomer rank disagrees with its MTG parent",
    ))
    bearer_internode_id = get(attributes, :BearerInternodeID, nothing)
    bearer_internode_id isa Integer || throw(ArgumentError(
        "lateral axis $(node_id(axis)) requires an integer BearerInternodeID",
    ))
    any(MultiScaleTreeGraph.children(phytomer)) do child
        symbol(child) == AMAPSIM_MTG_SYMBOLS.internode &&
            node_id(child) == bearer_internode_id
    end || throw(ArgumentError(
        "lateral axis $(node_id(axis)) bearer Internode is not a child of its Phytomer",
    ))
    return phytomer
end

function _axis_bearer_id(axis)
    bearer_id = get(
        MultiScaleTreeGraph.node_attributes(axis),
        :BearerAxisID,
        nothing,
    )
    if bearer_id === nothing
        axis_parent = parent(axis)
        !isnothing(axis_parent) &&
            symbol(axis_parent) == AMAPSIM_MTG_SYMBOLS.phytomer &&
            _validated_axis_bearer_phytomer(axis)
        return nothing
    end
    _validated_axis_bearer_phytomer(axis)
    bearer_id isa Integer || throw(ArgumentError(
        "BearerAxisID must be an integer MTG node identifier",
    ))
    return Int(bearer_id)
end

function _axis_bearer_internode_index(axis)
    phytomer = _validated_axis_bearer_phytomer(axis)
    bearer_index = get(
        MultiScaleTreeGraph.node_attributes(axis),
        :BearerAxisInternodeIndex,
        nothing,
    )
    bearer_index isa Integer || throw(ArgumentError(
        "a lateral axis must have an integer BearerAxisInternodeIndex",
    ))
    bearer_index > 0 || throw(DomainError(
        bearer_index,
        "BearerAxisInternodeIndex must be positive",
    ))
    bearer_index == get(
        MultiScaleTreeGraph.node_attributes(phytomer),
        :AxisInternodeIndex,
        nothing,
    ) || throw(ArgumentError(
        "lateral axis $(node_id(axis)) bearer rank disagrees with its Phytomer",
    ))
    return Int(bearer_index)
end

function _axis_internode_index(node, fallback::Int)
    value = _internode_axis_index_value(node)
    value === nothing && return fallback
    value isa Integer || throw(ArgumentError(
        "AxisInternodeIndex must be an integer",
    ))
    value >= 0 || throw(DomainError(value, "AxisInternodeIndex cannot be negative"))
    return Int(value)
end

function _axis_plant_position(axis)
    plant = _ancestor_with_symbol(axis, AMAPSIM_MTG_SYMBOLS.plant)
    attributes = MultiScaleTreeGraph.node_attributes(plant)
    position = ntuple(3) do coordinate
        name = (:X, :Y, :Z)[coordinate]
        value = get(attributes, name, 0.0)
        value isa Real && isfinite(value) || throw(ArgumentError(
            "plant coordinate $name must be a finite real number",
        ))
        Float64(value)
    end
    return position
end

function _geometry_width(node)
    width = get(
        _leaf_geometry_scar(node) ? _abscised_leaf_geometry_attributes(node) :
            MultiScaleTreeGraph.node_attributes(node),
        :Width,
        nothing,
    )
    width isa Real && isfinite(width) || throw(ArgumentError(
        "internode Width must be a finite real number before geometry reconstruction",
    ))
    width >= 0 || throw(DomainError(width, "internode Width cannot be negative"))
    return Float64(width)
end

const _HORIZONTAL_SYMPODIAL_WORLD_AXIS = (0.05, 0.05, 0.9)

function _sympodial_orientation!(attributes, rng, policy)
    get(attributes, :SympodialTransition, false) === true || return nothing

    angle = get(attributes, :SympodialAngle, nothing)
    angle isa Real && isfinite(angle) || throw(ArgumentError(
        "a sympodial boundary must have a finite real SympodialAngle",
    ))
    direction_sign = get(attributes, :SympodialDirectionSign, nothing)
    if direction_sign === nothing
        direction_sign = sample_sympodial_direction_sign(rng; policy)
    end
    direction_sign isa Real && isfinite(direction_sign) || throw(ArgumentError(
        "SympodialDirectionSign must be either -1 or 1",
    ))
    direction_sign in (-1, 1) || throw(DomainError(
        direction_sign,
        "SympodialDirectionSign must be either -1 or 1",
    ))

    existing_z = get(attributes, :ZEuler, 0.0)
    existing_z isa Real && isfinite(existing_z) || throw(ArgumentError(
        "internode ZEuler must be a finite real number",
    ))
    attributes[:SympodialDirectionSign] = Int(direction_sign)
    planar = get(attributes, :SympodialPlanar, false)
    planar isa Bool || throw(ArgumentError("SympodialPlanar must be a boolean"))
    initial_angle = get(attributes, :SympodialInitialAngle, nothing)
    if initial_angle !== nothing
        initial_angle isa Real && isfinite(initial_angle) || throw(ArgumentError(
            "SympodialInitialAngle must be a finite real number",
        ))
    end
    horizontal_world_rotation = planar === false &&
                                initial_angle isa Real &&
                                initial_angle < 0
    if horizontal_world_rotation
        attributes[:WorldAxisAngle] = Int(direction_sign) * Float64(angle)
        attributes[:WorldAxisX] = _HORIZONTAL_SYMPODIAL_WORLD_AXIS[1]
        attributes[:WorldAxisY] = _HORIZONTAL_SYMPODIAL_WORLD_AXIS[2]
        attributes[:WorldAxisZ] = _HORIZONTAL_SYMPODIAL_WORLD_AXIS[3]
    else
        attributes[:ZEuler] = Float64(existing_z) + Int(direction_sign) * Float64(angle)
    end
    return nothing
end

function _legacy_radial_attachment_offset(bearer_direction, child_direction,
    top_diameter::Real)
    isfinite(top_diameter) && top_diameter >= 0 || throw(ArgumentError(
        "radial attachment requires a finite nonnegative bearer top diameter",
    ))
    bearer = Float32.(_geometry_direction3(bearer_direction, "bearer direction"))
    child = Float32.(_geometry_direction3(child_direction, "child direction"))
    # Native projection_mat uses the raw normal despite normalizing an unused
    # copy. Its result is normalized before applying 0.4 * bearer top diameter.
    projection = child[1]*bearer[1] + child[2]*bearer[2] + child[3]*bearer[3]
    radial = child - bearer * projection
    magnitude = sqrt(radial[1]^2 + radial[2]^2 + radial[3]^2)
    magnitude > 1.0e-10 && (radial /= magnitude)
    return Float64.(radial * (0.4f0 * Float32(top_diameter)))
end

function _apply_radial_attachments!(view, frames)
    translations = IdDict{Any,NTuple{3,Float64}}()
    zero_translation = (0.0, 0.0, 0.0)
    for node in traverse(view, identity)
        bearer = parent(node)
        inherited = get(translations, bearer, zero_translation)
        enabled = get(MultiScaleTreeGraph.node_attributes(node), :GeometryRadialAttachment, false)
        enabled === nothing || ismissing(enabled) || enabled isa Bool ||
            throw(ArgumentError("GeometryRadialAttachment must be a boolean"))
        addition = zero_translation
        if enabled === true
            bearer !== nothing && haskey(frames, bearer) && haskey(frames, node) ||
                throw(ArgumentError("radial attachment requires realized bearer and child frames"))
            addition = Tuple(_legacy_radial_attachment_offset(
                _radial_bearer_direction(bearer, frames[bearer]),
                frames[node][:, 1], _geometry_width(bearer),
            ))
        end
        total = ntuple(i -> inherited[i] + addition[i], 3)
        translations[node] = total
        all(iszero, total) || PlantGeom.transform_mesh!(
            node, PlantGeom.Translation(total...),
        )
    end
    return view
end

function _radial_bearer_direction(node, source_frame)
    # The source child attaches before its own sympodial/Euler rotation, but
    # its bearer's geometry is already final. Recover that final main even
    # from a zero-length tube using the two transverse transformed directions.
    transform = node[:geometry].transformation
    origin = transform([0.0, 0.0, 0.0])
    main = collect(transform([1.0, 0.0, 0.0]) - origin)
    if iszero(LinearAlgebra.norm(main))
        secondary = collect(transform([0.0, 1.0, 0.0]) - origin)
        normal = collect(transform([0.0, 0.0, 1.0]) - origin)
        main = LinearAlgebra.cross(secondary, normal)
    end
    magnitude = LinearAlgebra.norm(main)
    return iszero(magnitude) ? source_frame[:, 1] : main / magnitude
end

function _build_geometry_view(
    scope,
    internode_sides::Int,
    cap_ends::Bool,
    rng::AbstractRNG,
    policy::AbstractSamplingPolicy,
    parameters::Union{Nothing,AMAPSimParameters},
    light_direction,
    organ_prototypes::Union{Nothing,AbstractDict},
)
    parameters === nothing || _resolve_bearer_deviation_random_draw!(scope, rng)
    view = Node(
        NodeMTG(:/, :AMAPSimGeometry, 1, 0),
        (Schema="AMAPSim.jl geometry view",),
    )
    source_nodes = traverse(scope, identity)
    prototypes = _geometry_prototypes(internode_sides, cap_ends, organ_prototypes)
    axes = filter(source_nodes) do node
        symbol(node) == AMAPSIM_MTG_SYMBOLS.axis
    end
    sort!(axes; by=node_id)

    # PlantGeom 0.20 converts an absent Euler rotation through an identity
    # derivative (`I`) whose unsized Matrix conversion throws before falling
    # back to basis vectors. An explicit zero rotation avoids that exception.
    # Apply it only to this disposable view, with default prototypes and no
    # Euler attributes anywhere in scope: introducing a column otherwise could
    # shadow an existing lowercase alias on another view node.
    neutral_euler = organ_prototypes === nothing && all(source_nodes) do node
        attributes = MultiScaleTreeGraph.node_attributes(node)
        all((:XEuler, :x_euler, :xeuler, :YEuler, :y_euler, :yeuler,
             :ZEuler, :z_euler, :zeuler)) do name
            !haskey(attributes, name)
        end
    end

    pending = copy(axes)
    processed_axes = Set{Int}()
    branching_order_by_axis = Dict{Int,Int}()
    view_by_bearer_position = Dict{Tuple{Int,Int},Node}()
    source_by_view = IdDict{Node,Node}()
    bending_results = Tuple{Node,_BendingResultCell}[]
    frame_results = Tuple{Node,_FrameResultCell}[]
    realized_insertion_results =
        Tuple{Node,Float64,Float64,Int,Bool}[]
    light_direction_results = Tuple{Node,NTuple{3,Float64}}[]
    bending_specs = Dict{Int,Any}()
    bearer_deviation_contexts = IdDict{Node,Any}()

    while !isempty(pending)
        progressed = false
        for axis in copy(pending)
            axis_id = node_id(axis)
            bearer_id = _axis_bearer_id(axis)
            bearer_id === nothing || bearer_id in processed_axes || continue
            branching_order = if bearer_id === nothing
                0
            else
                Base.Checked.checked_add(branching_order_by_axis[bearer_id], 1)
            end
            branching_order_by_axis[axis_id] = branching_order

            source_products = _axis_geometry_products(axis)
            if isempty(source_products)
                push!(processed_axes, axis_id)
                filter!(candidate -> candidate !== axis, pending)
                progressed = true
                continue
            end
            actual_last_test_index = _axis_actual_last_test_index(
                axis,
                source_products,
            )
            growth_unit_owner, growth_unit_counts =
                _growth_unit_internode_counts(source_products)
            if parameters !== nothing
                bending_specs[axis_id] = _axis_bending_spec(
                    axis,
                    source_products,
                    parameters,
                    bearer_id,
                    rng,
                )
            end
            previous_view = nothing
            previous_width = nothing
            for (position, source_organ) in enumerate(source_products)
                owner_contract = _geometry_owner_contract(
                    source_organ,
                    organ_prototypes,
                    prototypes,
                    parameters,
                    growth_unit_owner[source_organ],
                )
                organ_kind = owner_contract.organ_kind
                geometry_symbol = owner_contract.geometry_symbol
                attributes = _geometry_attribute_copy(source_organ)
                neutral_euler && (attributes[:ZEuler] = 0.0)
                if position == 1 && bearer_id === nothing
                    attributes[:GeometryPrimaryInitialFrame] = true
                end
                parameters === nothing || pop!(
                    attributes,
                    :GravityBendingAngle,
                    nothing,
                )
                if parameters !== nothing
                    pop!(attributes, :GeometryRadialAttachment, nothing)
                    pop!(attributes, :GeometryInsertionAngle, nothing)
                    pop!(attributes, :GeometryPhyllotaxy, nothing)
                    pop!(attributes, :GeometryInsertionMode, nothing)
                    pop!(attributes, :GeometryPlagiotropy, nothing)
                    _clear_geometry_frame_attributes!(attributes)
                    _clear_geometry_light_direction_attributes!(attributes)
                end
                if position == 1 && bearer_id === nothing &&
                   parameters !== nothing &&
                   bending_specs[axis_id].insertion_type in (1, 6, 9)
                    # GeomBrancAMAP::initGeomtry applies insertion to the
                    # primary axis as well as laterals. computeBranc
                    # counts empty and projected GUs (source lines 617-629),
                    # then computeInsertAngle subtracts the first organ's
                    # current GU index (line 541), not its realized rank.
                    # A hierarchy omitting GU containers keeps the existing
                    # single-scope fallback. Nominal primary phyllotaxy is zero;
                    # source modes 1, 6 and 9 still randomize its realized value.
                    insertion_position = if symbol(growth_unit_owner[source_organ]) ==
                                            AMAPSIM_MTG_SYMBOLS.growth_unit
                        _bearer_deviation_position_from_tip(axis, source_organ)
                    else
                        length(growth_unit_counts) - 2
                    end
                    insertion_angle = branch_insertion_angle(
                        parameters,
                        _bending_axis_initial_reference_age(axis),
                        insertion_position,
                    )
                    spec = bending_specs[axis_id]
                    realized = spec.geometry_random_draw === nothing ?
                        (insertion_angle=Float64(insertion_angle), phyllotaxy=0.0) :
                        randomized_insertion_angles(insertion_angle, 0.0,
                            spec.randomness_ratio, spec.geometry_random_draw)
                    attributes[:Phyllotaxy] = 0.0
                    attributes[:GeometryInsertionAngle] = realized.insertion_angle
                    attributes[:GeometryPhyllotaxy] = realized.phyllotaxy
                    attributes[:GeometryInsertionMode] = spec.insertion_type
                    attributes[:GeometryPlagiotropy] = spec.insertion_type == 6
                    frame_result = _FrameResultCell(nothing)
                    attributes[:FrameResultCell] = frame_result
                    push!(frame_results, (source_organ, frame_result))
                    push!(
                        realized_insertion_results,
                        (source_organ, realized.insertion_angle, realized.phyllotaxy,
                            spec.insertion_type, spec.insertion_type == 6),
                    )
                end
                if position == 1 && bearer_id !== nothing
                    if parameters === nothing
                        stored_insertion = get(
                            attributes,
                            :GeometryInsertionAngle,
                            nothing,
                        )
                        stored_phyllotaxy = get(
                            attributes,
                            :GeometryPhyllotaxy,
                            nothing,
                        )
                        stored_plagiotropy = get(
                            attributes,
                            :GeometryPlagiotropy,
                            nothing,
                        )
                        stored_mode = get(
                            attributes,
                            :GeometryInsertionMode,
                            nothing,
                        )
                        stored_insertion === nothing ||
                            (attributes[:YInsertionAngle] = stored_insertion)
                        stored_phyllotaxy === nothing ||
                            (attributes[:Phyllotaxy] = stored_phyllotaxy)
                        if stored_plagiotropy !== nothing
                            stored_plagiotropy isa Bool || throw(ArgumentError(
                                "GeometryPlagiotropy must be a boolean",
                            ))
                            attributes[:Plagiotropy] =
                                stored_plagiotropy && stored_mode == 6
                        end
                    else
                        spec = bending_specs[axis_id]
                        nominal_angle = get(attributes, :YInsertionAngle, 0.0)
                        nominal_angle isa Real && isfinite(nominal_angle) ||
                            throw(ArgumentError("nominal insertion angle must be finite and real"))
                        attributes[:GeometryRadialAttachment] =
                            spec.insertion_type != 1 && !iszero(Float32(nominal_angle))
                        if spec.insertion_type == 3
                            attributes[:YInsertionAngle] = 0.0
                            attributes[:Phyllotaxy] = 0.0
                            attributes[:GeometryInsertionAngle] = 0.0
                            attributes[:GeometryPhyllotaxy] = 0.0
                            attributes[:GeometryInsertionMode] = 3
                            attributes[:GeometryPlagiotropy] = false
                            push!(
                                realized_insertion_results,
                                (source_organ, 0.0, 0.0, 3, false),
                            )
                        else
                            insertion_angle = get(
                                attributes,
                                :YInsertionAngle,
                                nothing,
                            )
                            phyllotaxy = get(attributes, :Phyllotaxy, nothing)
                            insertion_angle isa Real &&
                                isfinite(insertion_angle) || throw(ArgumentError(
                                    "YInsertionAngle must be finite and real for insertion reconstruction",
                                ))
                            phyllotaxy isa Real &&
                                isfinite(phyllotaxy) || throw(ArgumentError(
                                    "Phyllotaxy must be finite and real for insertion reconstruction",
                                ))
                            realized = if spec.insertion_type == 8
                                (
                                    insertion_angle=Float64(insertion_angle),
                                    phyllotaxy=0.0,
                                )
                            elseif spec.insertion_type == 7
                                draw = spec.geometry_random_draw
                                draw === nothing && throw(ArgumentError(
                                    "insertion mode 7 requires a geometry random draw",
                                ))
                                random_absolute_insertion_angles(draw)
                            elseif spec.geometry_random_draw === nothing
                                (
                                    insertion_angle=Float64(insertion_angle),
                                    phyllotaxy=Float64(phyllotaxy),
                                )
                            else
                                randomized_insertion_angles(
                                    insertion_angle,
                                    phyllotaxy,
                                    spec.randomness_ratio,
                                    spec.geometry_random_draw,
                                )
                            end
                            if spec.insertion_type == 2
                                draw = something(spec.geometry_random_draw, 0.5)
                                realized = (
                                    insertion_angle=realized.insertion_angle,
                                    phyllotaxy=plagiotropic_phyllotaxy(
                                        phyllotaxy,
                                        branching_order,
                                        _axis_bearer_internode_index(axis) - 1,
                                        spec.randomness_ratio,
                                        draw,
                                    ),
                                )
                            end
                            plagiotropy = spec.insertion_type in (2, 6)
                            absolute_angles = spec.insertion_type in (4, 7)
                            attributes[:YInsertionAngle] = absolute_angles ? realized.insertion_angle : 0.0
                            attributes[:Phyllotaxy] = absolute_angles ? realized.phyllotaxy : 0.0
                            attributes[:GeometryInsertionAngle] =
                                realized.insertion_angle
                            attributes[:GeometryPhyllotaxy] = realized.phyllotaxy
                            attributes[:GeometryInsertionMode] = spec.insertion_type
                            attributes[:GeometryPlagiotropy] = plagiotropy
                            # Modes 2 and 6 perform their source-specific final leveling
                            # inside AMAPSim's frame hook before bending.
                            attributes[:Plagiotropy] = false
                            frame_result = _FrameResultCell(nothing)
                            attributes[:FrameResultCell] = frame_result
                            push!(frame_results, (source_organ, frame_result))
                            if spec.insertion_type == 8
                                light_direction === nothing && throw(ArgumentError(
                                    "insertion mode 8 requires build_geometry!'s light_direction keyword",
                                ))
                                for (name, component) in zip(
                                    _GEOMETRY_LIGHT_DIRECTION_ATTRIBUTES,
                                    light_direction,
                                )
                                    attributes[name] = component
                                end
                                push!(
                                    light_direction_results,
                                    (source_organ, Tuple(light_direction)),
                                )
                            end
                            push!(
                                realized_insertion_results,
                                (
                                    source_organ,
                                    realized.insertion_angle,
                                    realized.phyllotaxy,
                                    spec.insertion_type,
                                    plagiotropy,
                                ),
                            )
                        end
                    end
                end
                _sympodial_orientation!(
                    attributes,
                    rng,
                    policy,
                )
                current_width = _geometry_width(source_organ)
                base_width = isnothing(previous_width) ? current_width : previous_width
                base_ratio = iszero(current_width) ? 1.0 : base_width / current_width
                isfinite(base_ratio) || throw(ArgumentError(
                    "computed internode base-diameter ratio must be finite",
                ))
                attributes[:BaseDiameterRatio] = base_ratio
                # Both transverse axes of a LineTree drawing are expressed
                # in local diameters, even when a tissue thickness is known.
                if haskey(_DRAWING_NAMES, geometry_symbol)
                    attributes[:Thickness] = current_width
                end
                attributes[:OrganKind] = organ_kind
                # A removed Leaf contributes only a frame/length anchor. An
                # unmatched view symbol lets PlantGeom propagate that frame
                # without constructing even a temporary mesh.
                if _leaf_geometry_scar(source_organ)
                    for name in (:GeometryPrototype, :geometry_prototype, :prototype)
                        pop!(attributes, name, nothing)
                    end
                else
                    attributes[:GeometryPrototype] = geometry_symbol
                end
                attributes[:SourceNodeID] = node_id(source_organ)
                test_position = _axis_test_position(
                    source_organ,
                    position - 1,
                )
                actual_from_end = actual_last_test_index - test_position
                actual_from_end >= 0 || throw(DomainError(
                    actual_from_end,
                    "computed bending test distance cannot be negative",
                ))
                growth_unit = growth_unit_owner[source_organ]
                attributes[:BendingAxisID] = axis_id
                attributes[:BendingInternodePosition] = position - 1
                bending_result = _BendingResultCell(nothing)
                attributes[:BendingResultCell] = bending_result
                push!(bending_results, (source_organ, bending_result))
                attributes[:BendingGrowthUnitInternodeCount] =
                    growth_unit_counts[growth_unit]
                attributes[:BendingActualTestsFromEnd] = actual_from_end
                if position == 1
                    projected_test_count = get(
                        MultiScaleTreeGraph.node_attributes(axis),
                        :ProjectedTheoreticalTestCount,
                        actual_last_test_index,
                    )
                    if projected_test_count === nothing || ismissing(projected_test_count)
                        projected_test_count = actual_last_test_index
                    end
                    projected_test_count isa Integer || throw(ArgumentError(
                        "ProjectedTheoreticalTestCount must be an integer for bending",
                    ))
                    projected_test_count >= 0 || throw(DomainError(
                        projected_test_count,
                        "ProjectedTheoreticalTestCount cannot be negative for bending",
                    ))
                    initial_test_remainder = max(
                        Int(projected_test_count) - 1,
                        0,
                    )
                    theoretical_remaining = get(
                        attributes,
                        :IndexFromTheoreticalEnd,
                        initial_test_remainder,
                    )
                    theoretical_remaining isa Integer || throw(ArgumentError(
                        "IndexFromTheoreticalEnd must be an integer for bending",
                    ))
                    theoretical_remaining >= 0 || throw(DomainError(
                        theoretical_remaining,
                        "IndexFromTheoreticalEnd cannot be negative for bending",
                    ))
                    attributes[:BendingTheoreticalTestsRemaining] =
                        Int(theoretical_remaining)
                end

                first_on_axis = isnothing(previous_view)
                view_parent, view_link = if !first_on_axis
                    (previous_view, :<)
                elseif bearer_id === nothing
                    x, y, z = _axis_plant_position(axis)
                    attributes[:XX] = x
                    attributes[:YY] = y
                    attributes[:ZZ] = z
                    attributes[:OrientationReset] = true
                    (view, :/)
                else
                    bearer_index = _axis_bearer_internode_index(axis)
                    bearer_key = (bearer_id, bearer_index)
                    haskey(view_by_bearer_position, bearer_key) || throw(ArgumentError(
                        "bearer internode $(bearer_key) is absent from the geometry view",
                    ))
                    phyllotaxy = get(attributes, :Phyllotaxy, nothing)
                    if phyllotaxy isa Real
                        isfinite(phyllotaxy) || throw(ArgumentError(
                            "internode Phyllotaxy must be finite",
                        ))
                        attributes[:XInsertionAngle] = Float64(phyllotaxy)
                    end
                    attributes[:InsertionMode] = "CENTER"
                    (view_by_bearer_position[bearer_key], :+)
                end

                if !first_on_axis
                    for name in (
                        :Phyllotaxy,
                        :XInsertionAngle,
                        :YInsertionAngle,
                        :ZInsertionAngle,
                        :InsertionMode,
                    )
                        pop!(attributes, name, nothing)
                    end
                end

                axis_index = _axis_internode_index(source_organ, position - 1)
                view_internode = Node(
                    MultiScaleTreeGraph.new_id(view),
                    view_parent,
                    NodeMTG(view_link, geometry_symbol, axis_index, 1),
                    attributes,
                )
                source_by_view[view_internode] = source_organ
                if !first_on_axis
                    previous_source = source_by_view[previous_view]
                    deviation_records = _bearer_deviation_records(previous_source)
                    if !isempty(deviation_records)
                        bearer_deviation_contexts[view_internode] = (
                            previous_view=previous_view,
                            records=deviation_records,
                            record_source=previous_source,
                            bearer_axis=axis,
                            successor_source=source_organ,
                        )
                    end
                end
                axis_key = (axis_id, axis_index)
                haskey(view_by_bearer_position, axis_key) && throw(ArgumentError(
                    "axis $(axis_id) has duplicate internode index $(axis_index)",
                ))
                view_by_bearer_position[axis_key] = view_internode
                previous_view = view_internode
                previous_width = current_width
            end

            push!(processed_axes, axis_id)
            filter!(candidate -> candidate !== axis, pending)
            progressed = true
        end
        progressed || throw(ArgumentError(
            "axis bearer relationships are cyclic or refer outside the geometry scope",
        ))
    end

    source_bending_hook = if parameters === nothing
        _stored_gravity_bending_hook
    else
        _dynamic_gravity_bending_hook(bending_specs)
    end
    source_frame_hook = if parameters === nothing
        _stored_frame_orientation_hook
    else
        _dynamic_frame_orientation_hook
    end
    bearer_deviation_hook = if parameters === nothing
        _stored_bearer_deviation_hook(bearer_deviation_contexts)
    else
        _dynamic_bearer_deviation_hook(
            parameters,
            bearer_deviation_contexts,
            light_direction,
        )
    end
    realized_frames = IdDict{Any,Matrix{Float64}}()
    frame_hook = _source_frame_orientation_hook(
        source_frame_hook,
        source_bending_hook,
        bearer_deviation_hook,
        realized_frames=realized_frames,
    )
    # The composed hook applies the native bending sequence once, including
    # its zero-angle guard. Disable PlantGeom's additional bending stage.
    PlantGeom.rebuild_geometry!(
        view,
        prototypes;
        convention=PlantGeom.default_amap_geometry_convention(angle_unit=:rad),
        verticil_mode=:none,
        amap_options=PlantGeom.AmapReconstructionOptions(
            verticil_mode=:none,
            world_axis_angle_unit=:rad,
            frame_orientation_hook=frame_hook,
            gravity_bending_hook=nothing,
            allometry_enabled=false,
            auto_compute_branching_order=false,
        ),
        warn_missing=false,
        root_align=true,
        bump_scene=false,
    )
    # BORDER runs before the source frame/bending hooks in PlantGeom. Apply
    # native radial placement afterwards, translating each view node once and
    # inheriting offsets through successors and nested lateral axes.
    _apply_radial_attachments!(view, realized_frames)
    return (
        view,
        source_by_view,
        bending_results,
        frame_results,
        realized_insertion_results,
        light_direction_results,
    )
end

"""
    build_geometry!(plant; internode_sides=8, cap_ends=false,
                    rng=Xoshiro(0), policy=StandardSampling(), parameters=nothing,
                    light_direction=nothing, organ_prototypes=nothing)

Build PlantGeom geometry for the active internodes, leaves, flowers,
inflorescences and fruits below `plant`. The botanical hierarchy is left
unchanged. AMAPSim creates a temporary organ-only MTG view, delegates placement
and mesh construction to PlantGeom, then copies each resulting geometry object
to its botanical owner. A native `Leaf` owns its dimensions, lifecycle state,
provenance, `OrganKind`, and geometry. Its owning developmental axis supplies
the ordinary bearer, insertion, frame, and bending provenance used for
placement. Parameter-derived
initialization internodes marked `RuntimeScaffold=true` retain their topology
and truncated-node attributes but are excluded because the legacy AMAPSim seed
contains no developed internode geometry.

PlantGeom supplies a tube for wood, a broadleaf for a Leaf, a blossom for a
Flower and a berry for a Fruit. An Inflorescence uses a single schematic
blossom by default. Recognized Rauh, cherry, beech, coconut and pine files
select the original drawing for each growth unit. Their botanical owners
and PlantSimEngine scales stay unchanged.

Pass `organ_prototypes` to replace individual shapes by role (`:Internode`,
`:Leaf`, `:Flower`, `:Inflorescence`, `:Fruit`, or a drawing of a `:Bud`).
For example, use `Dict(:Leaf => PlantGeom.organ_prototype(:broadleaf; bend=15))` to give
each leaf a blade that bends 15 degrees along its midrib. The other
organs keep their defaults. Developmental buds remain structural nodes.

The current validated slice applies length, top and basal diameter, branch
insertion angle, phyllotaxy, and sympodial deviation in radians. Negative
transition probabilities keep successive deviations in the inherited plane;
positive probabilities use the current local transverse frame and therefore
compose spatially with insertion and later orientation transforms. Pass a
dedicated `rng` to control the equiprobable sympodial direction signs; sampled
signs are persisted as `SympodialDirectionSign` and reused on reconstruction.
For nonplanar transitions whose initial sympodial angle is negative, the
source's fixed near-vertical world-axis rotation is applied through
PlantGeom's generic world-axis-angle reconstruction stage. Bending and all
legacy insertion modes 1 through 9 have live computation paths in this slice.

Pass the parsed `parameters` to compute source mechanical bending sequentially
from each inherited frame. The multi-internode target, local flexion and
reversal, terminal straightening, and the nature-2 one-internode shortcut are
applied before sympodial orientation. The primary axis starts from the source's
world-up phase; each realized bending call, including a zero angle, applies the
native near-vertical direction guard and gravity releveling for child insertion.
The native Float32 bending arithmetic precedes a proper-frame projection at
the PlantGeom boundary: direction and transverse phase are preserved, while
historical skew is not propagated. The radian angle is
persisted as `GravityBendingAngle`, so a later call without
`parameters` reconstructs the same bent frames from MTG attributes alone. For
insertion modes 1 through 9,
the source's shared geometry-and-bending draw is persisted as
`GeometryRandomDraw`
on each randomized axis. Primary modes 1, 6 and 9 use that persisted input too;
when absent, it is drawn once from a dedicated RNG copy so the caller's lateral
draw sequence stays unchanged. The realized `GeometryInsertionAngle` and
`GeometryPhyllotaxy`, the mode, and the post-insertion plagiotropy flag are
stored on its first internode. Mode 9 uses the same rotation as mode 1 and applies the
legacy radial offset for a nonzero nominal lateral insertion angle. Both parameter-free and later parameter-aware
reconstructions reproduce the same frame. Mode 3 stores zero angles because the
source preserves the bearer direction. Mode 6 applies ordinary randomized
insertion and then directs the branch's secondary axis toward world `+Z`.
Mode 2 uses ordinary randomized phyllotaxy at global branching orders zero and
one, alternates higher-order branches from the zero-based bearer-internode
index, and levels both the bearer and final branch frames toward world `+Z`.
Mode 5 nonlinearly compresses ordinary randomized phyllotaxy toward the two
vertical planes according to the reconstructed bearer's vertical direction;
it starts from the same leveled bearer frame but retains the resulting branch
roll. Both modes persist their complete realized frames, and mode 5 persists
the compressed rather than pre-compression phyllotaxy.
Mode 4 applies randomized insertion relative to the absolute gravity frame.
Mode 7 replaces configured insertion and phyllotaxy with the source's random
absolute angles even when the geometric-randomness ratio is zero. Both absolute
modes persist their complete pre-bending frame for parameter-free rebuilding.
Mode 8 requires an explicit three-component `light_direction`, applies the
configured insertion angle in the plane selected by that vector, and then
directs the secondary axis toward world `+Z`. Its input vector and complete
realized frame are persisted, so parameter-free rebuilding does not require an
environment model. The untouched legacy runtime defaults this vector to
`(0, 0, 100)`; AMAPSim requires the caller to make that choice explicit.

Nonzero bearer-axis deviation is retained as a versioned scalar record on the
internode that emitted the borne branch, including when that child later
self-prunes. The first parameter-aware reconstruction resolves and persists
both the deviation angle and the virtual-child rotation axis in that record.
Parameter-free replay is then deterministic; calling without `parameters`
before those values have been resolved raises an error instead of silently
omitting the deviation.
"""
function build_geometry!(
    plant::Union{AMAPSimTopology,Node};
    internode_sides::Integer=8,
    cap_ends::Bool=false,
    rng::AbstractRNG=Xoshiro(0),
    policy::AbstractSamplingPolicy=StandardSampling(),
    parameters::Union{Nothing,AMAPSimParameters}=nothing,
    light_direction=nothing,
    organ_prototypes::Union{Nothing,AbstractDict}=nothing,
)
    internode_sides >= 3 || throw(DomainError(
        internode_sides,
        "internode_sides must be at least three",
    ))
    internode_sides <= typemax(Int) || throw(ArgumentError(
        "internode_sides does not fit in Int",
    ))
    resolved_light_direction = if light_direction === nothing
        nothing
    else
        _geometry_direction3(light_direction, "light direction")
    end
    scope = _geometry_scope(plant)
    cleared_scaffold_geometry = _clear_runtime_scaffold_geometry!(scope)
    cleared_inactive_geometry = _clear_inactive_geometry!(scope)
    (
        _,
        source_by_view,
        bending_results,
        frame_results,
        realized_insertion_results,
        light_direction_results,
    ) = _build_geometry_view(
        scope,
        Int(internode_sides),
        cap_ends,
        rng,
        policy,
        parameters,
        resolved_light_direction,
        organ_prototypes,
    )
    for (view_organ, source_organ) in source_by_view
        _leaf_geometry_scar(source_organ) && continue
        geometry = get(
            MultiScaleTreeGraph.node_attributes(view_organ),
            :geometry,
            nothing,
        )
        isnothing(geometry) && throw(ArgumentError(
            "PlantGeom did not reconstruct geometry owner $(node_id(source_organ))",
        ))
        source_organ[:geometry] = geometry
        source_organ[:BaseDiameterRatio] = view_organ[:BaseDiameterRatio]
        source_organ[:OrganKind] = view_organ[:OrganKind]
        source_organ[:GeometryPrototype] = view_organ[:GeometryPrototype]
        source_organ[:SourceNodeID] = view_organ[:SourceNodeID]
        direction_sign = get(
            MultiScaleTreeGraph.node_attributes(view_organ),
            :SympodialDirectionSign,
            nothing,
        )
        if !isnothing(direction_sign)
            source_organ[:SympodialDirectionSign] = direction_sign
        end
        if parameters !== nothing
            source_attributes = MultiScaleTreeGraph.node_attributes(source_organ)
            for name in (
                :GeometryInsertionAngle,
                :GeometryPhyllotaxy,
                :GeometryInsertionMode,
                :GeometryPlagiotropy,
                :GravityBendingAngle,
                :GeometryRadialAttachment,
            )
                _clear_geometry_attribute_value!(source_attributes, name)
            end
            _clear_geometry_frame_attribute_values!(source_attributes)
            _clear_geometry_light_direction_attribute_values!(source_attributes)
        end
        radial = get(MultiScaleTreeGraph.node_attributes(view_organ), :GeometryRadialAttachment, nothing)
        radial === nothing || ismissing(radial) || (source_organ[:GeometryRadialAttachment] = radial)
    end
    if parameters !== nothing
        for (source_organ, result) in bending_results
            _leaf_geometry_scar(source_organ) && continue
            result.angle === nothing && continue
            source_organ[:GravityBendingAngle] = result.angle
        end
        for (source_organ, insertion_angle, phyllotaxy, insertion_mode, plagiotropy) in
            realized_insertion_results
            _leaf_geometry_scar(source_organ) && continue
            source_organ[:GeometryInsertionAngle] = insertion_angle
            source_organ[:GeometryPhyllotaxy] = phyllotaxy
            source_organ[:GeometryInsertionMode] = insertion_mode
            source_organ[:GeometryPlagiotropy] = plagiotropy
        end
        for (source_organ, result) in frame_results
            _leaf_geometry_scar(source_organ) && continue
            result.frame === nothing && throw(ArgumentError(
                "PlantGeom did not realize the requested insertion frame",
            ))
            _store_geometry_frame!(source_organ, result.frame)
            if result.phyllotaxy !== nothing
                source_organ[:GeometryPhyllotaxy] = result.phyllotaxy
            end
        end
        for (source_organ, direction) in light_direction_results
            _leaf_geometry_scar(source_organ) && continue
            for (name, component) in zip(
                _GEOMETRY_LIGHT_DIRECTION_ATTRIBUTES,
                direction,
            )
                source_organ[name] = component
            end
        end
    end
    (
        !isempty(source_by_view) ||
        cleared_scaffold_geometry ||
        cleared_inactive_geometry
    ) &&
        PlantGeom.bump_scene_version!(scope)
    return plant
end
