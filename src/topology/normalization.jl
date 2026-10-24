const _AMAPSIM_MTG_SCHEMA_NAME = "AMAPSim.jl"
const _AMAPSIM_IMPORT_PHYTOMER_ALIAS = :Metamer

const _AMAPSIM_PHYTOMER_CONTAINER_SYMBOLS = (
    AMAPSIM_MTG_SYMBOLS.axis,
    AMAPSIM_MTG_SYMBOLS.annual_shoot,
    AMAPSIM_MTG_SYMBOLS.growth_unit,
    AMAPSIM_MTG_SYMBOLS.growth_cycle,
    AMAPSIM_MTG_SYMBOLS.zone,
)

const _AMAPSIM_MODULAR_CONTAINER_SCALES = (
    AMAPSIM_MTG_SYMBOLS.axis => AMAPSIM_MTG_SCALES.axis,
    AMAPSIM_MTG_SYMBOLS.annual_shoot => AMAPSIM_MTG_SCALES.annual_shoot,
    AMAPSIM_MTG_SYMBOLS.growth_unit => AMAPSIM_MTG_SCALES.growth_unit,
    AMAPSIM_MTG_SYMBOLS.growth_cycle => AMAPSIM_MTG_SCALES.growth_cycle,
    AMAPSIM_MTG_SYMBOLS.zone => AMAPSIM_MTG_SCALES.zone,
)

const _LEGACY_PHYTOMER_ATTRIBUTE_MAP = (
    LegacyZoneTestIndex=:TestSiteIndex,
    LegacyGrowthUnitTestIndex=:GrowthUnitTestIndex,
    LegacyCycleTestIndex=:CycleTestIndex,
    LegacyAxisTestIndex=:AxisTestIndex,
)

const _LEGACY_TEST_SITE_ATTRIBUTES = (
    :TestSiteIndex,
    :GrowthUnitTestIndex,
    :CycleTestIndex,
    :AxisTestIndex,
    :RealizedInternode,
    :CycleTail,
)

const _NORMALIZATION_SCOPE_SPECIFICATIONS = (
    (
        scope_symbol=AMAPSIM_MTG_SYMBOLS.axis,
        record_scope=:axis,
        record_rank=:axis_test,
        legacy_rank=:LegacyAxisTestIndex,
        source_rank=:AxisTestIndex,
        phytomer_rank=:AxisPhytomerIndex,
    ),
    (
        scope_symbol=AMAPSIM_MTG_SYMBOLS.growth_unit,
        record_scope=:growth_unit,
        record_rank=:growth_unit_test,
        legacy_rank=:LegacyGrowthUnitTestIndex,
        source_rank=:GrowthUnitTestIndex,
        phytomer_rank=:GrowthUnitPhytomerIndex,
    ),
    (
        scope_symbol=AMAPSIM_MTG_SYMBOLS.growth_cycle,
        record_scope=:cycle,
        record_rank=:cycle_test,
        legacy_rank=:LegacyCycleTestIndex,
        source_rank=:CycleTestIndex,
        phytomer_rank=:CyclePhytomerIndex,
    ),
    (
        scope_symbol=AMAPSIM_MTG_SYMBOLS.zone,
        record_scope=:zone,
        record_rank=:zone_test,
        legacy_rank=:LegacyZoneTestIndex,
        source_rank=:TestSiteIndex,
        phytomer_rank=:ZonePhytomerIndex,
    ),
)

struct _CanonicalValidationContext{N<:Node}
    nodes::Vector{N}
    node_by_id::Dict{Int,N}
    plants::Vector{N}
    axes::Vector{N}
    scopes::Vector{N}
    phytomers::Vector{N}
    buds::Vector{N}
    internodes::Vector{N}
    leaves::Vector{N}
    test_site_ids::Vector{Int}
    metamers::Vector{N}
end

function _normalization_preorder(root::N) where {N<:Node}
    nodes = N[]
    stack = N[root]
    while !isempty(stack)
        node = pop!(stack)
        push!(nodes, node)
        node_children = MultiScaleTreeGraph.children(node)
        @inbounds for child_index in lastindex(node_children):-1:firstindex(node_children)
            push!(stack, node_children[child_index])
        end
    end
    return nodes
end

function _canonical_node_identifier(value, context::AbstractString)
    value isa Integer && !(value isa Bool) || throw(ArgumentError(
        "$context MTG node identifiers must be integers; got $(repr(value))",
    ))
    identifier = try
        Int(value)
    catch
        throw(ArgumentError(
            "$context MTG node identifier $(repr(value)) does not fit in Int",
        ))
    end
    identifier > 0 || throw(DomainError(
        identifier,
        "$context MTG node identifiers must be positive",
    ))
    return identifier
end

function _canonical_validation_context(
    root::N;
    context::AbstractString,
) where {N<:Node}
    nodes = _normalization_preorder(root)
    node_identifiers = Vector{Int}(undef, length(nodes))
    seen_identifiers = Set{Int}()
    sizehint!(seen_identifiers, length(nodes))
    for position in eachindex(nodes)
        identifier = _canonical_node_identifier(node_id(nodes[position]), context)
        identifier in seen_identifiers && throw(ArgumentError(
            "$context requires unique MTG node IDs; node ID $identifier occurs more than once",
        ))
        node_identifiers[position] = identifier
        push!(seen_identifiers, identifier)
    end

    node_by_id = Dict{Int,N}()
    sizehint!(node_by_id, length(nodes))
    plants = N[]
    axes = N[]
    scopes = N[]
    phytomers = N[]
    buds = N[]
    internodes = N[]
    leaves = N[]
    test_site_ids = Int[]
    metamers = N[]
    for (identifier, node) in zip(node_identifiers, nodes)
        node_by_id[identifier] = node
        node_symbol = symbol(node)
        if node_symbol == AMAPSIM_MTG_SYMBOLS.plant
            push!(plants, node)
        elseif node_symbol == AMAPSIM_MTG_SYMBOLS.axis
            push!(axes, node)
            push!(scopes, node)
        elseif node_symbol == AMAPSIM_MTG_SYMBOLS.growth_unit ||
               node_symbol == AMAPSIM_MTG_SYMBOLS.growth_cycle ||
               node_symbol == AMAPSIM_MTG_SYMBOLS.zone
            push!(scopes, node)
        elseif node_symbol == AMAPSIM_MTG_SYMBOLS.phytomer
            push!(phytomers, node)
        elseif node_symbol == AMAPSIM_MTG_SYMBOLS.bud
            push!(buds, node)
        elseif node_symbol == AMAPSIM_MTG_SYMBOLS.internode
            push!(internodes, node)
        elseif node_symbol == AMAPSIM_MTG_SYMBOLS.leaf
            push!(leaves, node)
        elseif node_symbol == AMAPSIM_MTG_SYMBOLS.test_site
            push!(test_site_ids, identifier)
        elseif node_symbol == _AMAPSIM_IMPORT_PHYTOMER_ALIAS
            push!(metamers, node)
        end
    end
    return _CanonicalValidationContext(
        nodes,
        node_by_id,
        plants,
        axes,
        scopes,
        phytomers,
        buds,
        internodes,
        leaves,
        test_site_ids,
        metamers,
    )
end

function _validate_canonical_bending_axis_references(
    validation::_CanonicalValidationContext,
    context::AbstractString,
)
    for node in validation.nodes
        value = get(
            MultiScaleTreeGraph.node_attributes(node),
            :BendingAxisID,
            nothing,
        )
        (value === nothing || ismissing(value)) && continue
        value isa Integer && !(value isa Bool) || throw(ArgumentError(
            "$context node $(node_id(node)) attribute BendingAxisID must be an integer MTG node identifier",
        ))
        bending_axis_id = try
            Int(value)
        catch
            throw(ArgumentError(
                "$context node $(node_id(node)) attribute BendingAxisID does not fit in Int",
            ))
        end
        bending_axis_id > 0 || throw(DomainError(
            bending_axis_id,
            "$context node $(node_id(node)) attribute BendingAxisID must be positive",
        ))
        bending_axis = get(validation.node_by_id, bending_axis_id, nothing)
        isnothing(bending_axis) && throw(ArgumentError(
            "$context node $(node_id(node)) BendingAxisID references absent MTG node $bending_axis_id",
        ))
        symbol(bending_axis) == AMAPSIM_MTG_SYMBOLS.axis || throw(ArgumentError(
            "$context node $(node_id(node)) BendingAxisID $bending_axis_id does not reference an Axis",
        ))
    end
    return nothing
end

function _validate_canonical_leaves(
    validation::_CanonicalValidationContext,
    context::AbstractString,
)
    for leaf in validation.leaves
        leaf_parent = parent(leaf)
        (!isnothing(leaf_parent) &&
         symbol(leaf_parent) == AMAPSIM_MTG_SYMBOLS.phytomer) ||
            throw(ArgumentError(
                "$context Leaf $(node_id(leaf)) must be a direct child of a Phytomer",
            ))
        scale(leaf) == AMAPSIM_MTG_SCALES.organ || throw(ArgumentError(
            "$context Leaf $(node_id(leaf)) must be at MTG scale $(AMAPSIM_MTG_SCALES.organ)",
        ))
        link(leaf) == :/ || throw(ArgumentError(
            "$context Leaf $(node_id(leaf)) must use the / link from its Phytomer",
        ))
        attributes = MultiScaleTreeGraph.node_attributes(leaf)
        organ_kind = get(attributes, :OrganKind, nothing)
        (organ_kind === nothing || ismissing(organ_kind) || organ_kind === :leaf) ||
            throw(ArgumentError(
                "$context Leaf $(node_id(leaf)) OrganKind must be :leaf when present",
            ))
        organ_state = get(attributes, :OrganState, nothing)
        (
            organ_state === nothing ||
            ismissing(organ_state) ||
            organ_state isa Symbol
        ) || throw(ArgumentError(
            "$context Leaf $(node_id(leaf)) OrganState must be a Symbol when present",
        ))
        geometry_prototype = get(attributes, :GeometryPrototype, nothing)
        (
            geometry_prototype === nothing ||
            ismissing(geometry_prototype) ||
            geometry_prototype isa Symbol
        ) || throw(ArgumentError(
            "$context Leaf $(node_id(leaf)) GeometryPrototype must be a Symbol when present",
        ))
    end
    return nothing
end

function _normalization_ancestor(node, target_symbol::Symbol)
    current = node
    while !isnothing(current)
        symbol(current) == target_symbol && return current
        current = parent(current)
    end
    return nothing
end

function _normalization_direct_children(node, target_symbol::Symbol)
    return Any[
        child for child in MultiScaleTreeGraph.children(node)
        if symbol(child) == target_symbol
    ]
end

function _normalization_unique_direct_child(node, target_symbol::Symbol)
    match = nothing
    count = 0
    for child in MultiScaleTreeGraph.children(node)
        symbol(child) == target_symbol || continue
        count += 1
        match = child
    end
    return (; match, count)
end

function _normalization_index(value, label::AbstractString; allow_nothing=false)
    if (value === nothing || ismissing(value)) && allow_nothing
        return nothing
    end
    normalized = if value isa Integer && !(value isa Bool)
        Int(value)
    elseif value isa Real && isfinite(value) && isinteger(value)
        Int(value)
    else
        throw(ArgumentError("$label must be an integer"))
    end
    normalized > 0 || throw(DomainError(normalized, "$label must be positive"))
    return normalized
end

function _canonical_index(value, label::AbstractString)
    value isa Integer && !(value isa Bool) || throw(ArgumentError(
        "$label must be stored as an integer in canonical schema v$(_AMAPSIM_MTG_SCHEMA_VERSION)",
    ))
    normalized = Int(value)
    normalized > 0 || throw(DomainError(normalized, "$label must be positive"))
    return normalized
end

@noinline function _throw_canonical_index_type(label_parts::Tuple)
    throw(ArgumentError(
        string(
            label_parts...,
            " must be stored as an integer in canonical schema v",
            _AMAPSIM_MTG_SCHEMA_VERSION,
        ),
    ))
end

@noinline function _throw_canonical_index_domain(
    normalized::Int,
    label_parts::Tuple,
)
    throw(DomainError(normalized, string(label_parts..., " must be positive")))
end

@inline function _canonical_index(value, label_parts::Tuple)
    value isa Integer && !(value isa Bool) ||
        _throw_canonical_index_type(label_parts)
    normalized = Int(value)
    normalized > 0 || _throw_canonical_index_domain(normalized, label_parts)
    return normalized
end

function _normalization_nonnegative_count(value, label::AbstractString)
    if value === nothing || ismissing(value)
        return 0
    end
    normalized = if value isa Integer && !(value isa Bool)
        Int(value)
    elseif value isa Real && isfinite(value) && isinteger(value)
        Int(value)
    else
        throw(ArgumentError("$label must be an integer"))
    end
    normalized >= 0 || throw(DomainError(normalized, "$label cannot be negative"))
    return normalized
end

function _canonical_nonnegative_count(value, label::AbstractString)
    value isa Integer && !(value isa Bool) || throw(ArgumentError(
        "$label must be stored as an integer in canonical schema v$(_AMAPSIM_MTG_SCHEMA_VERSION)",
    ))
    normalized = Int(value)
    normalized >= 0 || throw(DomainError(normalized, "$label cannot be negative"))
    return normalized
end

@noinline function _throw_canonical_count_type(label_parts::Tuple)
    throw(ArgumentError(
        string(
            label_parts...,
            " must be stored as an integer in canonical schema v",
            _AMAPSIM_MTG_SCHEMA_VERSION,
        ),
    ))
end

@noinline function _throw_canonical_count_domain(
    normalized::Int,
    label_parts::Tuple,
)
    throw(DomainError(normalized, string(label_parts..., " cannot be negative")))
end

@inline function _canonical_nonnegative_count(value, label_parts::Tuple)
    value isa Integer && !(value isa Bool) ||
        _throw_canonical_count_type(label_parts)
    normalized = Int(value)
    normalized >= 0 || _throw_canonical_count_domain(normalized, label_parts)
    return normalized
end

function _normalization_boolean(value, label::AbstractString)
    value isa Bool && return value
    value isa Integer && value in (0, 1) && return !iszero(value)
    if value isa AbstractString
        normalized = lowercase(strip(value))
        normalized == "true" && return true
        normalized == "false" && return false
    end
    throw(ArgumentError("$label must be boolean"))
end

function _normalization_optional_index(node, names::Tuple)
    attributes = MultiScaleTreeGraph.node_attributes(node)
    for name in names
        value = get(attributes, name, nothing)
        (value === nothing || ismissing(value)) && continue
        return _normalization_index(
            value,
            "node $(node_id(node)) attribute $name";
            allow_nothing=true,
        )
    end
    return nothing
end

function _normalization_legacy_rank(node, specification)
    attributes = MultiScaleTreeGraph.node_attributes(node)
    legacy_value = get(attributes, specification.legacy_rank, nothing)
    source_value = get(attributes, specification.source_rank, nothing)
    legacy_rank = if legacy_value === nothing || ismissing(legacy_value)
        nothing
    else
        _normalization_index(
            legacy_value,
            "node $(node_id(node)) attribute $(specification.legacy_rank)",
        )
    end
    source_rank = if source_value === nothing || ismissing(source_value)
        nothing
    else
        _normalization_index(
            source_value,
            "node $(node_id(node)) attribute $(specification.source_rank)",
        )
    end
    if !isnothing(legacy_rank) && !isnothing(source_rank) && legacy_rank != source_rank
        throw(ArgumentError(
            "node $(node_id(node)) has conflicting $(specification.legacy_rank)=$legacy_rank and $(specification.source_rank)=$source_rank",
        ))
    end
    return isnothing(legacy_rank) ? source_rank : legacy_rank
end

function _validate_unique_legacy_ranks(nodes)
    seen = Dict{Tuple{Symbol,Int,Int},Int}()
    for specification in _NORMALIZATION_SCOPE_SPECIFICATIONS
        for node in nodes
            rank = _normalization_legacy_rank(node, specification)
            isnothing(rank) && continue
            scope = _normalization_scope(node, specification.scope_symbol)
            key = (specification.scope_symbol, node_id(scope), rank)
            previous = get(seen, key, nothing)
            isnothing(previous) || throw(ArgumentError(
                "nodes $previous and $(node_id(node)) duplicate legacy rank $rank in $(specification.scope_symbol) $(node_id(scope))",
            ))
            seen[key] = node_id(node)
        end
    end
    return nothing
end

function _normalization_owner_axis(node)
    axis = _normalization_ancestor(node, AMAPSIM_MTG_SYMBOLS.axis)
    isnothing(axis) && throw(ArgumentError(
        "node $(node_id(node)) is not contained in an AMAPSim Axis",
    ))
    return axis
end

function _normalization_scope(node, scope_symbol::Symbol)
    current = node
    while !isnothing(current)
        symbol(current) == scope_symbol && return current
        symbol(current) == AMAPSIM_MTG_SYMBOLS.axis && return current
        current = parent(current)
    end
    throw(ArgumentError(
        "node $(node_id(node)) is not contained in an AMAPSim Axis",
    ))
end

function _modular_container_position(node_symbol::Symbol)
    for (position, specification) in enumerate(_AMAPSIM_MODULAR_CONTAINER_SCALES)
        first(specification) == node_symbol && return position
    end
    return nothing
end

function _validate_optional_modular_hierarchy(
    root;
    context::AbstractString,
    canonical::Bool=false,
    nodes=nothing,
)
    validation_nodes = isnothing(nodes) ? traverse(root, identity) : nodes
    for node in validation_nodes
        node_symbol = symbol(node)
        position = _modular_container_position(node_symbol)
        (isnothing(position) || position == 1) && continue
        specification = _AMAPSIM_MODULAR_CONTAINER_SCALES[position]
        scale(node) == last(specification) || throw(ArgumentError(
            "$context $(node_symbol) $(node_id(node)) must be at MTG scale $(last(specification))",
        ))
        node_parent = parent(node)
        isnothing(node_parent) && throw(ArgumentError(
            "$context $(node_symbol) $(node_id(node)) has no modular parent",
        ))
        parent_position = _modular_container_position(symbol(node_parent))
        (!isnothing(parent_position) && parent_position < position) ||
            throw(ArgumentError(
                "$context $(node_symbol) $(node_id(node)) must follow an earlier optional modular level under its Axis",
            ))
        link(node) == :/ || throw(ArgumentError(
            "$context $(node_symbol) $(node_id(node)) must use the / link from its modular parent",
        ))
        if canonical
            _canonical_index(
                index(node),
                (context, " ", node_symbol, " ", node_id(node), " MTG index"),
            )
        else
            _normalization_index(
                index(node),
                "$context $(node_symbol) $(node_id(node)) MTG index",
            )
        end
        _normalization_owner_axis(node)
    end
    return nothing
end

function _normalization_is_runtime_scaffold(internode)
    attributes = MultiScaleTreeGraph.node_attributes(internode)
    value = get(attributes, :RuntimeScaffold, false)
    (value === nothing || ismissing(value)) && return false
    return _normalization_boolean(
        value,
        "internode $(node_id(internode)) RuntimeScaffold",
    )
end

function _canonical_is_runtime_scaffold(internode)
    attributes = MultiScaleTreeGraph.node_attributes(internode)
    value = get(attributes, :RuntimeScaffold, false)
    (value === nothing || ismissing(value)) && return false
    value isa Bool || throw(ArgumentError(
        "canonical Internode $(node_id(internode)) RuntimeScaffold must be Bool",
    ))
    return value
end

function _validate_import_phytomer_structure(node, label::AbstractString)
    node_parent = parent(node)
    (!isnothing(node_parent) &&
     symbol(node_parent) in _AMAPSIM_PHYTOMER_CONTAINER_SYMBOLS) ||
        throw(ArgumentError(
            "$label $(node_id(node)) must be a direct child of an Axis or an available modular container",
        ))
    _normalization_owner_axis(node)
    scale(node) == AMAPSIM_MTG_SCALES.phytomer || throw(ArgumentError(
        "$label $(node_id(node)) must be at MTG scale $(AMAPSIM_MTG_SCALES.phytomer)",
    ))
    internode_match = _normalization_unique_direct_child(
        node,
        AMAPSIM_MTG_SYMBOLS.internode,
    )
    internode_match.count == 1 || throw(ArgumentError(
        "$label $(node_id(node)) must contain exactly one direct Internode",
    ))
    internode = something(internode_match.match)
    scale(internode) == AMAPSIM_MTG_SCALES.organ || throw(ArgumentError(
        "$label $(node_id(node)) Internode must be at MTG scale $(AMAPSIM_MTG_SCALES.organ)",
    ))
    return internode
end

"""Recognize an explicitly removed Leaf while retaining its developmental Phytomer.

This marker records a past removal, not an inactive product: a marked
Phytomer must contain no botanical product. Buds and lateral axes are retained
independently. Other organ kinds are deliberately unsupported.
"""
function _has_abscised_leaf_product(node)
    marker = get(MultiScaleTreeGraph.node_attributes(node), :AbscisedOrganSymbol, nothing)
    (marker === nothing || ismissing(marker)) && return false
    marker === AMAPSIM_MTG_SYMBOLS.leaf || throw(ArgumentError(
        "Phytomer $(node_id(node)) AbscisedOrganSymbol must be :Leaf",
    ))
    for child in MultiScaleTreeGraph.children(node)
        symbol(child) in (AMAPSIM_MTG_SYMBOLS.bud, AMAPSIM_MTG_SYMBOLS.axis) && continue
        throw(ArgumentError(
            "Phytomer $(node_id(node)) marked with an abscised Leaf cannot retain a botanical product",
        ))
    end
    return true
end

function _validate_canonical_phytomer_product(node, label::AbstractString)
    node_parent = parent(node)
    (!isnothing(node_parent) &&
     symbol(node_parent) in _AMAPSIM_PHYTOMER_CONTAINER_SYMBOLS) ||
        throw(ArgumentError(
            "$label $(node_id(node)) must be a direct child of an Axis or an available modular container",
        ))
    _normalization_owner_axis(node)
    scale(node) == AMAPSIM_MTG_SCALES.phytomer || throw(ArgumentError(
        "$label $(node_id(node)) must be at MTG scale $(AMAPSIM_MTG_SCALES.phytomer)",
    ))
    _has_abscised_leaf_product(node) && return nothing

    product = nothing
    product_count = 0
    for child in MultiScaleTreeGraph.children(node)
        child_symbol = symbol(child)
        child_symbol in (AMAPSIM_MTG_SYMBOLS.bud, AMAPSIM_MTG_SYMBOLS.axis) &&
            continue
        product = child
        product_count += 1
    end
    product_count == 1 || throw(ArgumentError(
        "$label $(node_id(node)) must contain exactly one direct botanical product",
    ))
    product = something(product)
    product_symbol = symbol(product)
    scale(product) == AMAPSIM_MTG_SCALES.organ || throw(ArgumentError(
        "$label $(node_id(node)) $product_symbol product must be at MTG scale $(AMAPSIM_MTG_SCALES.organ)",
    ))
    link(product) == :/ || throw(ArgumentError(
        "$label $(node_id(node)) $product_symbol product must use the / link from its Phytomer",
    ))
    _canonical_index(
        index(product),
        (label, " ", product_symbol, " ", node_id(product), " MTG index"),
    ) == 1 || throw(ArgumentError(
        "$label $(node_id(node)) $product_symbol product index must equal one",
    ))
    product_attributes = MultiScaleTreeGraph.node_attributes(product)
    _canonical_index(
        get(product_attributes, :OrganIndex, nothing),
        (label, " ", product_symbol, " ", node_id(product), " OrganIndex"),
    ) == 1 || throw(ArgumentError(
        "$label $(node_id(node)) $product_symbol product OrganIndex must equal one",
    ))
    runtime_scaffold = get(product_attributes, :RuntimeScaffold, false)
    if !(runtime_scaffold === nothing || ismissing(runtime_scaffold))
        runtime_scaffold isa Bool || throw(ArgumentError(
            "$label $(node_id(node)) $product_symbol product RuntimeScaffold must be Bool",
        ))
        runtime_scaffold && throw(ArgumentError(
            "$label $(node_id(node)) $product_symbol product cannot be a runtime scaffold",
        ))
    end
    return product
end

function _legacy_test_site_plan(root)
    convert = Any[]
    remove = Any[]
    scaffold = Any[]
    sites = Any[
        node for node in traverse(root, identity)
        if symbol(node) == AMAPSIM_MTG_SYMBOLS.test_site
    ]
    for site in sites
        site_parent = parent(site)
        (!isnothing(site_parent) && symbol(site_parent) == AMAPSIM_MTG_SYMBOLS.zone) ||
            throw(ArgumentError(
                "legacy TestSite $(node_id(site)) must be a direct child of a Zone",
            ))
        scale(site) == AMAPSIM_MTG_SCALES.test_site || throw(ArgumentError(
            "legacy TestSite $(node_id(site)) must be at MTG scale $(AMAPSIM_MTG_SCALES.test_site)",
        ))
        attributes = MultiScaleTreeGraph.node_attributes(site)
        realized_value = get(attributes, :RealizedInternode, nothing)
        (realized_value === nothing || ismissing(realized_value)) && throw(ArgumentError(
            "legacy TestSite $(node_id(site)) has no RealizedInternode outcome",
        ))
        realized = _normalization_boolean(
            realized_value,
            "legacy TestSite $(node_id(site)) RealizedInternode",
        )
        internodes = _normalization_direct_children(
            site,
            AMAPSIM_MTG_SYMBOLS.internode,
        )
        axes = _normalization_direct_children(site, AMAPSIM_MTG_SYMBOLS.axis)
        buds = _normalization_direct_children(site, AMAPSIM_MTG_SYMBOLS.bud)
        known_children = length(internodes) + length(axes) + length(buds)
        known_children == length(MultiScaleTreeGraph.children(site)) || throw(ArgumentError(
            "legacy TestSite $(node_id(site)) contains an unsupported direct child",
        ))
        if realized
            length(internodes) == 1 || throw(ArgumentError(
                "realized legacy TestSite $(node_id(site)) must contain exactly one Internode",
            ))
            internode = only(internodes)
            if _normalization_is_runtime_scaffold(internode)
                isempty(axes) || throw(ArgumentError(
                    "runtime scaffold TestSite $(node_id(site)) cannot bear a lateral Axis",
                ))
                push!(scaffold, site)
                push!(remove, site)
            else
                push!(convert, site)
            end
        else
            isempty(internodes) || throw(ArgumentError(
                "unrealized legacy TestSite $(node_id(site)) cannot contain an Internode",
            ))
            isempty(axes) || throw(ArgumentError(
                "unrealized legacy TestSite $(node_id(site)) cannot bear a lateral Axis",
            ))
            push!(remove, site)
        end
    end
    scaffold_axes = Set{Int}()
    for site in scaffold
        axis_id = node_id(_normalization_owner_axis(site))
        axis_id in scaffold_axes && throw(ArgumentError(
            "legacy Axis $axis_id contains more than one runtime scaffold TestSite",
        ))
        push!(scaffold_axes, axis_id)
    end
    return (; sites, convert, remove, scaffold)
end

function _preflight_topology_normalization(
    root,
    plan,
    aliases;
    source_version::AbstractString,
    source_count_attribute::Symbol,
    source_count_required::Bool,
)
    _validate_optional_modular_hierarchy(
        root;
        context="legacy topology normalization",
    )
    legacy_index_names = (
        :TestSiteIndex,
        :GrowthUnitTestIndex,
        :CycleTestIndex,
        :AxisTestIndex,
        :LegacyZoneTestIndex,
        :LegacyGrowthUnitTestIndex,
        :LegacyCycleTestIndex,
        :LegacyAxisTestIndex,
    )
    for site in plan.sites
        _normalization_owner_axis(site)
        attributes = MultiScaleTreeGraph.node_attributes(site)
        for name in legacy_index_names
            value = get(attributes, name, nothing)
            (value === nothing || ismissing(value)) && continue
            _normalization_index(
                value,
                "legacy TestSite $(node_id(site)) attribute $name",
            )
        end
    end
    existing_phytomers = Any[
        node for node in traverse(root, identity)
        if symbol(node) == AMAPSIM_MTG_SYMBOLS.phytomer
    ]
    for candidate in (plan.convert..., aliases..., existing_phytomers...)
        _normalization_owner_axis(candidate)
        _validate_import_phytomer_structure(candidate, "import phytomer candidate")
        attributes = MultiScaleTreeGraph.node_attributes(candidate)
        for name in (
            :AxisPhytomerIndex,
            :GrowthUnitPhytomerIndex,
            :CyclePhytomerIndex,
            :ZonePhytomerIndex,
            :AxisInternodeIndex,
            :GrowthUnitInternodeIndex,
            :CycleInternodeIndex,
            legacy_index_names...,
        )
            value = get(attributes, name, nothing)
            (value === nothing || ismissing(value)) && continue
            _normalization_index(
                value,
                "node $(node_id(candidate)) attribute $name",
            )
        end
        branching_state = get(attributes, :BranchingState, nothing)
        if !(branching_state === nothing || ismissing(branching_state))
            branching_state isa AbstractString || throw(ArgumentError(
                "node $(node_id(candidate)) BranchingState must be a string",
            ))
        end
    end
    scaffold_ids = Set(node_id(site) for site in plan.scaffold)
    legacy_rank_nodes = (
        (site for site in plan.sites if !(node_id(site) in scaffold_ids))...,
        aliases...,
        existing_phytomers...,
    )
    _validate_unique_legacy_ranks(legacy_rank_nodes)
    for scope in traverse(root, identity)
        symbol(scope) in (
            AMAPSIM_MTG_SYMBOLS.axis,
            AMAPSIM_MTG_SYMBOLS.growth_unit,
            AMAPSIM_MTG_SYMBOLS.growth_cycle,
            AMAPSIM_MTG_SYMBOLS.zone,
        ) || continue
        attributes = MultiScaleTreeGraph.node_attributes(scope)
        value = get(attributes, source_count_attribute, nothing)
        missing_source = value === nothing || ismissing(value)
        source_count_required && missing_source && throw(ArgumentError(
            "$(symbol(scope)) $(node_id(scope)) requires $source_count_attribute " *
            "in source schema v$source_version",
        ))
        source_count = _normalization_nonnegative_count(
            value,
            "$(symbol(scope)) $(node_id(scope)) $source_count_attribute",
        )
        source_count_attribute == :DevelopmentSiteCount && continue
        canonical_value = get(attributes, :DevelopmentSiteCount, nothing)
        (canonical_value === nothing || ismissing(canonical_value)) && continue
        canonical_count = _normalization_nonnegative_count(
            canonical_value,
            "$(symbol(scope)) $(node_id(scope)) DevelopmentSiteCount",
        )
        missing_source || source_count == canonical_count || throw(ArgumentError(
            "$(symbol(scope)) $(node_id(scope)) has conflicting " *
            "$source_count_attribute=$source_count and " *
            "DevelopmentSiteCount=$canonical_count in source schema v$source_version",
        ))
    end
    return nothing
end

function _validate_metamer_aliases(aliases)
    for metamer in aliases
        _validate_import_phytomer_structure(metamer, "Metamer import alias")
    end
    return aliases
end

function _metamer_aliases(root)
    aliases = Any[
        node for node in traverse(root, identity)
        if symbol(node) == _AMAPSIM_IMPORT_PHYTOMER_ALIAS
    ]
    return _validate_metamer_aliases(aliases)
end

function _metamer_aliases(validation::_CanonicalValidationContext)
    return _validate_metamer_aliases(validation.metamers)
end

function _copy_legacy_test_ranks!(phytomer)
    attributes = MultiScaleTreeGraph.node_attributes(phytomer)
    for (canonical, legacy) in pairs(_LEGACY_PHYTOMER_ATTRIBUTE_MAP)
        canonical_value = get(attributes, canonical, nothing)
        !(canonical_value === nothing || ismissing(canonical_value)) && continue
        legacy_value = get(attributes, legacy, nothing)
        (legacy_value === nothing || ismissing(legacy_value)) && continue
        phytomer[canonical] = _normalization_index(
            legacy_value,
            "legacy TestSite $(node_id(phytomer)) attribute $legacy",
        )
    end
    return phytomer
end

function _phytomer_sort_key(node, rank_names::Tuple, legacy_names::Tuple)
    rank = _normalization_optional_index(node, rank_names)
    legacy = _normalization_optional_index(node, legacy_names)
    return (
        isnothing(rank) ? typemax(Int) : rank,
        isnothing(legacy) ? typemax(Int) : legacy,
        node_id(node),
    )
end

function _assign_phytomer_scope_ranks!(
    phytomers,
    scope_symbol::Symbol,
    rank_attribute::Symbol,
    internode_attribute::Union{Nothing,Symbol},
    old_rank_names::Tuple,
    legacy_names::Tuple,
)
    groups = Dict{Int,Vector{Any}}()
    for phytomer in phytomers
        scope = _normalization_scope(phytomer, scope_symbol)
        push!(get!(groups, node_id(scope), Any[]), phytomer)
    end
    for group in values(groups)
        sort!(group; by=node -> _phytomer_sort_key(
            node,
            old_rank_names,
            legacy_names,
        ))
        for (rank, phytomer) in enumerate(group)
            phytomer[rank_attribute] = rank
            isnothing(internode_attribute) || (phytomer[internode_attribute] = rank)
        end
    end
    return phytomers
end

function _assign_phytomer_ranks!(root)
    phytomers = Any[
        node for node in traverse(root, identity)
        if symbol(node) == AMAPSIM_MTG_SYMBOLS.phytomer
    ]
    _assign_phytomer_scope_ranks!(
        phytomers,
        AMAPSIM_MTG_SYMBOLS.axis,
        :AxisPhytomerIndex,
        :AxisInternodeIndex,
        (:AxisPhytomerIndex, :AxisInternodeIndex),
        (:LegacyAxisTestIndex, :AxisTestIndex),
    )
    _assign_phytomer_scope_ranks!(
        phytomers,
        AMAPSIM_MTG_SYMBOLS.growth_unit,
        :GrowthUnitPhytomerIndex,
        :GrowthUnitInternodeIndex,
        (:GrowthUnitPhytomerIndex, :GrowthUnitInternodeIndex),
        (:LegacyGrowthUnitTestIndex, :GrowthUnitTestIndex),
    )
    _assign_phytomer_scope_ranks!(
        phytomers,
        AMAPSIM_MTG_SYMBOLS.growth_cycle,
        :CyclePhytomerIndex,
        :CycleInternodeIndex,
        (:CyclePhytomerIndex, :CycleInternodeIndex),
        (:LegacyCycleTestIndex, :CycleTestIndex),
    )
    _assign_phytomer_scope_ranks!(
        phytomers,
        AMAPSIM_MTG_SYMBOLS.zone,
        :ZonePhytomerIndex,
        nothing,
        (:ZonePhytomerIndex,),
        (:LegacyZoneTestIndex, :TestSiteIndex),
    )
    for phytomer in phytomers
        attributes = MultiScaleTreeGraph.node_attributes(phytomer)
        for (legacy, canonical) in (
            :LegacyAxisTestIndex => :AxisPhytomerIndex,
            :LegacyGrowthUnitTestIndex => :GrowthUnitPhytomerIndex,
            :LegacyCycleTestIndex => :CyclePhytomerIndex,
            :LegacyZoneTestIndex => :ZonePhytomerIndex,
        )
            value = get(attributes, legacy, nothing)
            phytomer[legacy] = if value === nothing || ismissing(value)
                phytomer[canonical]
            else
                _normalization_index(
                    value,
                    "Phytomer $(node_id(phytomer)) $legacy",
                )
            end
        end
        branching_state = get(
            attributes,
            :BranchingState,
            "undifferentiated",
        )
        (branching_state === nothing || ismissing(branching_state)) &&
            (branching_state = "undifferentiated")
        branching_state isa AbstractString || throw(ArgumentError(
            "Phytomer $(node_id(phytomer)) BranchingState must be a string",
        ))
        phytomer[:BranchingState] = String(branching_state)
        MultiScaleTreeGraph.index!(phytomer, phytomer[:ZonePhytomerIndex])
        MultiScaleTreeGraph.scale!(phytomer, AMAPSIM_MTG_SCALES.phytomer)
        MultiScaleTreeGraph.link!(phytomer, :/)
        internode = _validate_import_phytomer_structure(phytomer, "Phytomer")
        MultiScaleTreeGraph.index!(internode, 1)
        MultiScaleTreeGraph.link!(internode, :/)
        internode[:OrganIndex] = 1
        internode[:RuntimeScaffold] = _normalization_is_runtime_scaffold(internode)
    end
    return phytomers
end

function _legacy_site_record(site, scaffold_ids::Set{Int})
    node_id(site) in scaffold_ids && return nothing
    axis = _normalization_owner_axis(site)
    growth_unit = _normalization_ancestor(site, AMAPSIM_MTG_SYMBOLS.growth_unit)
    cycle = _normalization_ancestor(site, AMAPSIM_MTG_SYMBOLS.growth_cycle)
    zone = _normalization_ancestor(site, AMAPSIM_MTG_SYMBOLS.zone)
    return (
        axis,
        growth_unit,
        cycle,
        zone,
        axis_test=_normalization_optional_index(
            site,
            (:LegacyAxisTestIndex, :AxisTestIndex),
        ),
        growth_unit_test=_normalization_optional_index(
            site,
            (:LegacyGrowthUnitTestIndex, :GrowthUnitTestIndex),
        ),
        cycle_test=_normalization_optional_index(
            site,
            (:LegacyCycleTestIndex, :CycleTestIndex),
        ),
        zone_test=_normalization_optional_index(
            site,
            (:LegacyZoneTestIndex, :TestSiteIndex),
        ),
    )
end

function _phytomer_scope_statistics(phytomers)
    counts = Dict{Tuple{Symbol,Int},Int}()
    legacy_rank_maxima = Dict{Tuple{Symbol,Int},Int}()
    for specification in _NORMALIZATION_SCOPE_SPECIFICATIONS
        for phytomer in phytomers
            scope = _normalization_scope(phytomer, specification.scope_symbol)
            key = (specification.scope_symbol, node_id(scope))
            counts[key] = get(counts, key, 0) + 1
            legacy_rank = _normalization_index(
                phytomer[specification.legacy_rank],
                "Phytomer $(node_id(phytomer)) $(specification.legacy_rank)",
            )
            legacy_rank_maxima[key] = max(
                get(legacy_rank_maxima, key, 0),
                legacy_rank,
            )
        end
    end
    return (; counts, legacy_rank_maxima)
end

function _legacy_record_scope_statistics(records)
    counts = Dict{Tuple{Symbol,Int},Int}()
    rank_maxima = Dict{Tuple{Symbol,Int},Int}()
    for specification in _NORMALIZATION_SCOPE_SPECIFICATIONS
        for record in records
            scope = getproperty(record, specification.record_scope)
            isnothing(scope) && continue
            key = (specification.scope_symbol, node_id(scope))
            counts[key] = get(counts, key, 0) + 1
            rank = getproperty(record, specification.record_rank)
            isnothing(rank) && continue
            rank_maxima[key] = max(get(rank_maxima, key, 0), rank)
        end
    end
    return (; counts, rank_maxima)
end

function _normalization_scope_specification(scope_symbol::Symbol)
    for specification in _NORMALIZATION_SCOPE_SPECIFICATIONS
        specification.scope_symbol == scope_symbol && return specification
    end
    return nothing
end

function _set_normalized_scope_counts!(
    root,
    phytomers,
    records;
    source_count_attribute::Symbol,
)
    phytomer_statistics = _phytomer_scope_statistics(phytomers)
    record_statistics = _legacy_record_scope_statistics(records)
    updates = NamedTuple[]
    for scope in traverse(root, identity)
        scope_symbol = symbol(scope)
        isnothing(_normalization_scope_specification(scope_symbol)) && continue
        key = (scope_symbol, node_id(scope))
        attributes = MultiScaleTreeGraph.node_attributes(scope)
        source_value = get(attributes, source_count_attribute, nothing)
        source_count = _normalization_nonnegative_count(
            source_value,
            "$(scope_symbol) $(node_id(scope)) $source_count_attribute",
        )
        canonical_count = _normalization_nonnegative_count(
            get(attributes, :DevelopmentSiteCount, nothing),
            "$(scope_symbol) $(node_id(scope)) DevelopmentSiteCount",
        )
        derived = max(
            get(record_statistics.counts, key, 0),
            get(record_statistics.rank_maxima, key, 0),
        )
        push!(updates, (
            scope=scope,
            development_site_count=max(
                source_count,
                canonical_count,
                derived,
                get(phytomer_statistics.legacy_rank_maxima, key, 0),
            ),
            phytomer_count=get(phytomer_statistics.counts, key, 0),
            remove_source_attribute=(
                source_count_attribute != :DevelopmentSiteCount &&
                !(source_value === nothing || ismissing(source_value))
            ),
        ))
    end
    for update in updates
        scope = update.scope
        scope[:DevelopmentSiteCount] = update.development_site_count
        scope[:PhytomerCount] = update.phytomer_count
        if update.remove_source_attribute
            delete!(
                MultiScaleTreeGraph.node_attributes(scope),
                source_count_attribute,
            )
        end
    end
    return root
end

function _set_initialization_bearers!(root)
    axes = Any[]
    annual_shoots = Dict{Int,Any}()
    for node in traverse(root, identity)
        if symbol(node) == AMAPSIM_MTG_SYMBOLS.axis
            push!(axes, node)
        elseif symbol(node) == AMAPSIM_MTG_SYMBOLS.annual_shoot
            axis = _normalization_owner_axis(node)
            axis_id = node_id(axis)
            current = get(annual_shoots, axis_id, nothing)
            if isnothing(current) ||
               (index(node), node_id(node)) < (index(current), node_id(current))
                annual_shoots[axis_id] = node
            end
        end
    end
    for axis in axes
        bearer = get(annual_shoots, node_id(axis), axis)
        axis[:InitializationBearerID] = node_id(bearer)
    end
    return root
end

function _latest_axis_phytomers(phytomers)
    latest = Dict{Int,Any}()
    for phytomer in phytomers
        axis_id = node_id(_normalization_owner_axis(phytomer))
        current = get(latest, axis_id, nothing)
        if isnothing(current) ||
           (phytomer[:AxisPhytomerIndex], node_id(phytomer)) >
           (current[:AxisPhytomerIndex], node_id(current))
            latest[axis_id] = phytomer
        end
    end
    return latest
end

function _fallback_bud_bearer(node_by_id, axis, scaffold_bearers)
    bearer = get(scaffold_bearers, node_id(axis), nothing)
    !isnothing(bearer) && return bearer
    attributes = MultiScaleTreeGraph.node_attributes(axis)
    bearer_id = get(attributes, :InitializationBearerID, nothing)
    bearer_id = _normalization_index(
        bearer_id,
        "Axis $(node_id(axis)) InitializationBearerID",
    )
    bearer = get(node_by_id, bearer_id, nothing)
    isnothing(bearer) && throw(ArgumentError(
        "Axis $(node_id(axis)) InitializationBearerID $bearer_id is absent",
    ))
    return bearer
end

function _reparent_removed_site_children!(root, plan, phytomers)
    scaffold_ids = Set(node_id(site) for site in plan.scaffold)
    scaffold_bearers = Dict{Int,Any}()
    latest_phytomers = _latest_axis_phytomers(phytomers)
    node_by_id = Dict(node_id(node) => node for node in traverse(root, identity))
    for site in plan.scaffold
        axis = _normalization_owner_axis(site)
        bearer = parent(site)
        isnothing(bearer) && throw(ArgumentError(
            "runtime scaffold TestSite $(node_id(site)) has no parent",
        ))
        scaffold_bearers[node_id(axis)] = bearer
        internode = only(_normalization_direct_children(
            site,
            AMAPSIM_MTG_SYMBOLS.internode,
        ))
        MultiScaleTreeGraph.reparent!(internode, bearer)
        MultiScaleTreeGraph.link!(internode, :/)
        MultiScaleTreeGraph.index!(internode, 1)
        internode[:OrganIndex] = 1
        internode[:RuntimeScaffold] = true
    end
    for site in plan.remove
        buds = _normalization_direct_children(site, AMAPSIM_MTG_SYMBOLS.bud)
        isempty(buds) && continue
        axis = _normalization_owner_axis(site)
        target = get(latest_phytomers, node_id(axis), nothing)
        isnothing(target) && (target = _fallback_bud_bearer(
            node_by_id,
            axis,
            scaffold_bearers,
        ))
        for bud in buds
            MultiScaleTreeGraph.reparent!(bud, target)
            MultiScaleTreeGraph.link!(bud, :/)
        end
        isempty(MultiScaleTreeGraph.children(site)) || throw(ArgumentError(
            "legacy TestSite $(node_id(site)) retains children after normalization",
        ))
    end
    return scaffold_ids
end

function _set_normalized_bearers!(root)
    axes = filter(traverse(root, identity)) do node
        symbol(node) == AMAPSIM_MTG_SYMBOLS.axis
    end
    for axis in axes
        phytomer = parent(axis)
        isnothing(phytomer) && continue
        symbol(phytomer) == AMAPSIM_MTG_SYMBOLS.phytomer || continue
        bearer_axis = _normalization_owner_axis(phytomer)
        internode = only(_normalization_direct_children(
            phytomer,
            AMAPSIM_MTG_SYMBOLS.internode,
        ))
        axis[:BearerPhytomerID] = node_id(phytomer)
        axis[:BearerAxisID] = node_id(bearer_axis)
        axis[:BearerAxisPhytomerIndex] = phytomer[:AxisPhytomerIndex]
        axis[:BearerAxisInternodeIndex] = phytomer[:AxisInternodeIndex]
        axis[:BearerInternodeID] = node_id(internode)
        MultiScaleTreeGraph.link!(axis, :+)
    end
    return root
end

function _drop_legacy_test_site_attributes!(phytomers)
    for phytomer in phytomers
        attributes = MultiScaleTreeGraph.node_attributes(phytomer)
        for name in _LEGACY_TEST_SITE_ATTRIBUTES
            haskey(attributes, name) && delete!(attributes, name)
        end
    end
    return phytomers
end

function _remove_normalized_test_sites!(sites)
    removals_by_parent = IdDict{Any,Set{Int}}()
    for site in sites
        isempty(MultiScaleTreeGraph.children(site)) || throw(ArgumentError(
            "legacy TestSite $(node_id(site)) must be empty before removal",
        ))
        site_parent = parent(site)
        isnothing(site_parent) && throw(ArgumentError(
            "legacy TestSite $(node_id(site)) has no parent before removal",
        ))
        push!(get!(removals_by_parent, site_parent, Set{Int}()), node_id(site))
    end
    for (site_parent, removed_ids) in removals_by_parent
        filter!(MultiScaleTreeGraph.children(site_parent)) do child
            !(node_id(child) in removed_ids)
        end
        # `columnarize!` below rebuilds the reachable attribute store. Mark the
        # topology revision once per parent rather than performing one linear
        # child lookup for every removed sibling.
        MultiScaleTreeGraph._mark_structure_mutation!(site_parent)
    end
    return nothing
end

function _apply_topology_normalization!(
    root,
    plan,
    aliases;
    source_version,
    source_count_attribute,
    source_count_required,
    allow_legacy_age,
)
    _preflight_topology_normalization(
        root,
        plan,
        aliases;
        source_version,
        source_count_attribute,
        source_count_required,
    )
    age_updates = _normalized_axis_meristem_ages(
        root;
        allow_legacy=allow_legacy_age,
    )
    for site in plan.convert
        _copy_legacy_test_ranks!(site)
        MultiScaleTreeGraph.symbol!(site, AMAPSIM_MTG_SYMBOLS.phytomer)
    end
    for metamer in aliases
        MultiScaleTreeGraph.symbol!(metamer, AMAPSIM_MTG_SYMBOLS.phytomer)
    end
    phytomers = _assign_phytomer_ranks!(root)
    _set_initialization_bearers!(root)
    scaffold_ids = _reparent_removed_site_children!(root, plan, phytomers)
    records = Any[]
    for site in plan.sites
        record = _legacy_site_record(site, scaffold_ids)
        isnothing(record) || push!(records, record)
    end
    _set_normalized_scope_counts!(
        root,
        phytomers,
        records;
        source_count_attribute,
    )
    _set_normalized_bearers!(root)
    _remove_normalized_test_sites!(plan.remove)
    _drop_legacy_test_site_attributes!(phytomers)
    _apply_normalized_axis_meristem_ages!(age_updates)
    MultiScaleTreeGraph.columnarize!(root)
    root[:NormalizedFromSchemaVersion] = source_version
    isempty(aliases) || (root[:NormalizedMetamerAlias] = true)
    root[:SchemaVersion] = _AMAPSIM_MTG_SCHEMA_VERSION
    return root
end

function _normalize_legacy_mtg!(root)
    plan = _legacy_test_site_plan(root)
    aliases = _metamer_aliases(root)
    return _apply_topology_normalization!(
        root,
        plan,
        aliases;
        source_version=_AMAPSIM_LEGACY_MTG_SCHEMA_VERSION,
        source_count_attribute=:LegacyTestCount,
        source_count_required=false,
        allow_legacy_age=true,
    )
end

function _normalize_previous_mtg!(root)
    plan = (; sites=Any[], convert=Any[], remove=Any[], scaffold=Any[])
    aliases = _metamer_aliases(root)
    return _apply_topology_normalization!(
        root,
        plan,
        aliases;
        source_version=_AMAPSIM_PREVIOUS_MTG_SCHEMA_VERSION,
        source_count_attribute=:LegacyTestCount,
        source_count_required=true,
        allow_legacy_age=true,
    )
end

function _normalize_metamer_aliases!(root, aliases=_metamer_aliases(root))
    isempty(aliases) && return root
    plan = (; sites=Any[], convert=Any[], remove=Any[], scaffold=Any[])
    return _apply_topology_normalization!(
        root,
        plan,
        aliases;
        source_version=_AMAPSIM_MTG_SCHEMA_VERSION,
        source_count_attribute=:DevelopmentSiteCount,
        source_count_required=true,
        allow_legacy_age=false,
    )
end

struct _CanonicalPhytomerRankEntry
    scope_id::Int
    botanical_rank::Int
    legacy_rank::Int
    phytomer_id::Int
end

struct _CanonicalPhytomerRankStatistics
    entries::Vector{_CanonicalPhytomerRankEntry}
    groups::Dict{Int,Vector{Int}}
end

_CanonicalPhytomerRankStatistics() = _CanonicalPhytomerRankStatistics(
    _CanonicalPhytomerRankEntry[],
    Dict{Int,Vector{Int}}(),
)

struct _CanonicalPhytomerStatistics
    ranks::NTuple{4,_CanonicalPhytomerRankStatistics}
    counts::Dict{Tuple{Symbol,Int},Int}
    legacy_rank_maxima::Dict{Tuple{Symbol,Int},Int}
end

function _CanonicalPhytomerStatistics()
    return _CanonicalPhytomerStatistics(
        (
            _CanonicalPhytomerRankStatistics(),
            _CanonicalPhytomerRankStatistics(),
            _CanonicalPhytomerRankStatistics(),
            _CanonicalPhytomerRankStatistics(),
        ),
        Dict{Tuple{Symbol,Int},Int}(),
        Dict{Tuple{Symbol,Int},Int}(),
    )
end

function _record_canonical_phytomer_rank!(
    statistics::_CanonicalPhytomerStatistics,
    specification_position::Int,
    scope,
    botanical_rank::Int,
    legacy_rank::Int,
    phytomer_id::Int,
)
    specification = _NORMALIZATION_SCOPE_SPECIFICATIONS[specification_position]
    rank_statistics = statistics.ranks[specification_position]
    entry = _CanonicalPhytomerRankEntry(
        node_id(scope),
        botanical_rank,
        legacy_rank,
        phytomer_id,
    )
    push!(rank_statistics.entries, entry)
    group_positions = get!(rank_statistics.groups, entry.scope_id) do
        Int[]
    end
    push!(group_positions, length(rank_statistics.entries))
    key = (specification.scope_symbol, entry.scope_id)
    statistics.counts[key] = get(statistics.counts, key, 0) + 1
    statistics.legacy_rank_maxima[key] = max(
        get(statistics.legacy_rank_maxima, key, 0),
        legacy_rank,
    )
    return nothing
end

function _validate_contiguous_phytomer_ranks(
    statistics::_CanonicalPhytomerStatistics,
)
    for specification_position in eachindex(_NORMALIZATION_SCOPE_SPECIFICATIONS)
        specification = _NORMALIZATION_SCOPE_SPECIFICATIONS[specification_position]
        rank_statistics = statistics.ranks[specification_position]
        for group_positions in values(rank_statistics.groups)
            sort!(group_positions; by=position ->
                rank_statistics.entries[position].botanical_rank)
            all(eachindex(group_positions)) do expected_rank
                entry_position = group_positions[expected_rank]
                rank_statistics.entries[entry_position].botanical_rank == expected_rank
            end || throw(ArgumentError(
                "$(specification.phytomer_rank) values must form a contiguous one-based sequence",
            ))
        end
    end
    return nothing
end

function _validate_unique_phytomer_ranks(
    rank_statistics::_CanonicalPhytomerRankStatistics,
    specification,
)
    seen = Dict{Tuple{Int,Int},Int}()
    for entry in rank_statistics.entries
        key = (entry.scope_id, entry.legacy_rank)
        previous = get(seen, key, nothing)
        isnothing(previous) || throw(ArgumentError(
            "Phytomers $previous and $(entry.phytomer_id) duplicate $(specification.legacy_rank)=$(entry.legacy_rank) in $(specification.scope_symbol) $(entry.scope_id)",
        ))
        seen[key] = entry.phytomer_id
    end
    return nothing
end

function _validate_monotonic_legacy_phytomer_ranks(
    rank_statistics::_CanonicalPhytomerRankStatistics,
    specification,
)
    for (scope_id, group_positions) in rank_statistics.groups
        for position in 2:length(group_positions)
            previous = rank_statistics.entries[group_positions[position - 1]]
            current = rank_statistics.entries[group_positions[position]]
            previous.legacy_rank < current.legacy_rank || throw(ArgumentError(
                "$(specification.legacy_rank) must increase with " *
                "$(specification.phytomer_rank) in " *
                "$(specification.scope_symbol) $scope_id; Phytomer " *
                "$(previous.phytomer_id) has historical rank $(previous.legacy_rank) before " *
                "Phytomer $(current.phytomer_id) with rank $(current.legacy_rank)",
            ))
        end
    end
    return nothing
end

function _canonical_phytomer_ranks(phytomer, attributes)
    phytomer_id = node_id(phytomer)
    return (
        AxisPhytomerIndex=_canonical_index(
            get(attributes, :AxisPhytomerIndex, nothing),
            ("canonical Phytomer ", phytomer_id, " AxisPhytomerIndex"),
        ),
        GrowthUnitPhytomerIndex=_canonical_index(
            get(attributes, :GrowthUnitPhytomerIndex, nothing),
            ("canonical Phytomer ", phytomer_id, " GrowthUnitPhytomerIndex"),
        ),
        CyclePhytomerIndex=_canonical_index(
            get(attributes, :CyclePhytomerIndex, nothing),
            ("canonical Phytomer ", phytomer_id, " CyclePhytomerIndex"),
        ),
        ZonePhytomerIndex=_canonical_index(
            get(attributes, :ZonePhytomerIndex, nothing),
            ("canonical Phytomer ", phytomer_id, " ZonePhytomerIndex"),
        ),
        LegacyAxisTestIndex=_canonical_index(
            get(attributes, :LegacyAxisTestIndex, nothing),
            ("canonical Phytomer ", phytomer_id, " LegacyAxisTestIndex"),
        ),
        LegacyGrowthUnitTestIndex=_canonical_index(
            get(attributes, :LegacyGrowthUnitTestIndex, nothing),
            (
                "canonical Phytomer ",
                phytomer_id,
                " LegacyGrowthUnitTestIndex",
            ),
        ),
        LegacyCycleTestIndex=_canonical_index(
            get(attributes, :LegacyCycleTestIndex, nothing),
            ("canonical Phytomer ", phytomer_id, " LegacyCycleTestIndex"),
        ),
        LegacyZoneTestIndex=_canonical_index(
            get(attributes, :LegacyZoneTestIndex, nothing),
            ("canonical Phytomer ", phytomer_id, " LegacyZoneTestIndex"),
        ),
        AxisInternodeIndex=_canonical_index(
            get(attributes, :AxisInternodeIndex, nothing),
            ("canonical Phytomer ", phytomer_id, " AxisInternodeIndex"),
        ),
        GrowthUnitInternodeIndex=_canonical_index(
            get(attributes, :GrowthUnitInternodeIndex, nothing),
            (
                "canonical Phytomer ",
                phytomer_id,
                " GrowthUnitInternodeIndex",
            ),
        ),
        CycleInternodeIndex=_canonical_index(
            get(attributes, :CycleInternodeIndex, nothing),
            ("canonical Phytomer ", phytomer_id, " CycleInternodeIndex"),
        ),
    )
end

function _record_canonical_phytomer_statistics!(statistics, phytomer, ranks)
    phytomer_id = node_id(phytomer)
    _record_canonical_phytomer_rank!(
        statistics,
        1,
        _normalization_scope(phytomer, AMAPSIM_MTG_SYMBOLS.axis),
        ranks.AxisPhytomerIndex,
        ranks.LegacyAxisTestIndex,
        phytomer_id,
    )
    _record_canonical_phytomer_rank!(
        statistics,
        2,
        _normalization_scope(phytomer, AMAPSIM_MTG_SYMBOLS.growth_unit),
        ranks.GrowthUnitPhytomerIndex,
        ranks.LegacyGrowthUnitTestIndex,
        phytomer_id,
    )
    _record_canonical_phytomer_rank!(
        statistics,
        3,
        _normalization_scope(phytomer, AMAPSIM_MTG_SYMBOLS.growth_cycle),
        ranks.CyclePhytomerIndex,
        ranks.LegacyCycleTestIndex,
        phytomer_id,
    )
    _record_canonical_phytomer_rank!(
        statistics,
        4,
        _normalization_scope(phytomer, AMAPSIM_MTG_SYMBOLS.zone),
        ranks.ZonePhytomerIndex,
        ranks.LegacyZoneTestIndex,
        phytomer_id,
    )
    return nothing
end

function _validate_canonical_mtg(
    root;
    context::AbstractString,
    validation_context=nothing,
)
    symbol(root) == AMAPSIM_MTG_SYMBOLS.scene || throw(ArgumentError(
        "$context root must be an AMAPSim Scene",
    ))
    parent(root) === nothing || throw(ArgumentError(
        "$context Scene root must not have a parent",
    ))
    scale(root) == AMAPSIM_MTG_SCALES.scene || throw(ArgumentError(
        "$context Scene must be at MTG scale $(AMAPSIM_MTG_SCALES.scene)",
    ))
    _canonical_index(index(root), (context, " Scene MTG index")) == 1 ||
        throw(ArgumentError("$context Scene MTG index must equal one"))
    link(root) == :/ || throw(ArgumentError(
        "$context Scene must use the / root link",
    ))
    validation = isnothing(validation_context) ?
                 _canonical_validation_context(root; context) : validation_context
    plants = validation.plants
    isempty(plants) && throw(ArgumentError("$context Scene contains no Plant"))
    plant_indices = Set{Int}()
    for plant in plants
        parent(plant) === root || throw(ArgumentError(
            "$context Plant $(node_id(plant)) must be a direct child of Scene",
        ))
        scale(plant) == AMAPSIM_MTG_SCALES.plant || throw(ArgumentError(
            "$context Plant $(node_id(plant)) must be at MTG scale $(AMAPSIM_MTG_SCALES.plant)",
        ))
        link(plant) == :+ || throw(ArgumentError(
            "$context Plant $(node_id(plant)) must use the + link from Scene",
        ))
        plant_index = _canonical_index(
            index(plant),
            (context, " Plant ", node_id(plant), " MTG index"),
        )
        plant_index in plant_indices && throw(ArgumentError(
            "$context Plant indices must be unique within Scene",
        ))
        push!(plant_indices, plant_index)
    end
    all(child -> symbol(child) == AMAPSIM_MTG_SYMBOLS.plant,
        MultiScaleTreeGraph.children(root)) || throw(ArgumentError(
        "$context Scene may contain only direct Plant children",
    ))
    node_by_id = validation.node_by_id
    _validate_canonical_bending_axis_references(validation, context)
    _validate_canonical_leaves(validation, context)
    _validate_optional_modular_hierarchy(
        root;
        context,
        canonical=true,
        nodes=validation.nodes,
    )
    test_sites = validation.test_site_ids
    isempty(test_sites) || throw(ArgumentError(
        "$context canonical schema v$(_AMAPSIM_MTG_SCHEMA_VERSION) cannot contain TestSite nodes $(Tuple(test_sites))",
    ))
    isempty(validation.metamers) || throw(ArgumentError(
        "$context cannot emit Metamer aliases; normalize them to Phytomer first",
    ))
    _validate_physiological_age_state(root; allow_legacy=false)
    phytomers = validation.phytomers
    for bud in validation.buds
        scale(bud) == AMAPSIM_MTG_SCALES.organ || throw(ArgumentError(
            "$context Bud $(node_id(bud)) must be at MTG scale $(AMAPSIM_MTG_SCALES.organ)",
        ))
        link(bud) == :/ || throw(ArgumentError(
            "$context Bud $(node_id(bud)) must use the / link from its container",
        ))
        bud_parent = parent(bud)
        (!isnothing(bud_parent) &&
         (symbol(bud_parent) == AMAPSIM_MTG_SYMBOLS.phytomer ||
          symbol(bud_parent) in _AMAPSIM_PHYTOMER_CONTAINER_SYMBOLS)) ||
            throw(ArgumentError(
                "$context Bud $(node_id(bud)) must be a direct child of a Phytomer, Axis, or available modular container",
            ))
        _normalization_owner_axis(bud)
    end
    scaffold_counts = Dict{Int,Int}()
    for internode in validation.internodes
        internode_parent = parent(internode)
        is_runtime_scaffold = _canonical_is_runtime_scaffold(internode)
        if !isnothing(internode_parent) &&
           symbol(internode_parent) == AMAPSIM_MTG_SYMBOLS.phytomer
            is_runtime_scaffold && throw(ArgumentError(
                "$context runtime scaffold Internode $(node_id(internode)) cannot be wrapped in a Phytomer",
            ))
            continue
        end
        is_runtime_scaffold || throw(ArgumentError(
            "$context Internode $(node_id(internode)) lies outside a Phytomer and is not a runtime scaffold",
        ))
        scaffold_axis_id = node_id(_normalization_owner_axis(internode))
        scaffold_count = get(scaffold_counts, scaffold_axis_id, 0) + 1
        scaffold_count <= 1 || throw(ArgumentError(
            "$context Axis $scaffold_axis_id contains more than one runtime scaffold Internode",
        ))
        scaffold_counts[scaffold_axis_id] = scaffold_count
        (!isnothing(internode_parent) &&
         symbol(internode_parent) in _AMAPSIM_PHYTOMER_CONTAINER_SYMBOLS) ||
            throw(ArgumentError(
                "$context runtime scaffold Internode $(node_id(internode)) must be a direct child of an Axis or an available modular container",
            ))
        _normalization_owner_axis(internode)
        scale(internode) == AMAPSIM_MTG_SCALES.organ || throw(ArgumentError(
            "$context runtime scaffold Internode $(node_id(internode)) must be at MTG scale $(AMAPSIM_MTG_SCALES.organ)",
        ))
        _canonical_index(
            index(internode),
            (
                context,
                " runtime scaffold Internode ",
                node_id(internode),
                " MTG index",
            ),
        ) == 1 || throw(ArgumentError(
            "$context runtime scaffold Internode $(node_id(internode)) index must equal one",
        ))
        link(internode) == :/ || throw(ArgumentError(
            "$context runtime scaffold Internode $(node_id(internode)) must use the / link from its container",
        ))
        _canonical_index(get(
            MultiScaleTreeGraph.node_attributes(internode),
            :OrganIndex,
            nothing,
        ), (
            context,
            " runtime scaffold Internode ",
            node_id(internode),
            " OrganIndex",
        )) == 1 || throw(ArgumentError(
            "$context runtime scaffold Internode $(node_id(internode)) OrganIndex must equal one",
        ))
    end
    phytomer_statistics = _CanonicalPhytomerStatistics()
    for phytomer in phytomers
        _validate_canonical_phytomer_product(
            phytomer,
            "canonical Phytomer",
        )
        attributes = MultiScaleTreeGraph.node_attributes(phytomer)
        ranks = _canonical_phytomer_ranks(phytomer, attributes)
        branching_state = get(attributes, :BranchingState, nothing)
        branching_state isa AbstractString || throw(ArgumentError(
            "canonical Phytomer $(node_id(phytomer)) BranchingState must be a string",
        ))
        for legacy_name in _LEGACY_TEST_SITE_ATTRIBUTES
            legacy_value = get(attributes, legacy_name, nothing)
            !(legacy_value === nothing || ismissing(legacy_value)) && throw(ArgumentError(
                "canonical Phytomer $(node_id(phytomer)) cannot retain legacy attribute $legacy_name",
            ))
        end
        for (internode_rank, phytomer_rank) in (
            :AxisInternodeIndex => :AxisPhytomerIndex,
            :GrowthUnitInternodeIndex => :GrowthUnitPhytomerIndex,
            :CycleInternodeIndex => :CyclePhytomerIndex,
        )
            getproperty(ranks, internode_rank) == getproperty(ranks, phytomer_rank) ||
                throw(ArgumentError(
                    "canonical Phytomer $(node_id(phytomer)) $internode_rank must equal $phytomer_rank",
                ))
        end
        _canonical_index(
            index(phytomer),
            ("canonical Phytomer ", node_id(phytomer), " MTG index"),
        ) == ranks.ZonePhytomerIndex || throw(ArgumentError(
            "canonical Phytomer $(node_id(phytomer)) index must equal ZonePhytomerIndex",
        ))
        link(phytomer) == :/ || throw(ArgumentError(
            "canonical Phytomer $(node_id(phytomer)) must use the / link from its modular container",
        ))
        _record_canonical_phytomer_statistics!(
            phytomer_statistics,
            phytomer,
            ranks,
        )
    end
    _validate_contiguous_phytomer_ranks(phytomer_statistics)
    for specification_position in eachindex(_NORMALIZATION_SCOPE_SPECIFICATIONS)
        specification = _NORMALIZATION_SCOPE_SPECIFICATIONS[specification_position]
        rank_statistics = phytomer_statistics.ranks[specification_position]
        _validate_unique_phytomer_ranks(
            rank_statistics,
            specification,
        )
        _validate_monotonic_legacy_phytomer_ranks(
            rank_statistics,
            specification,
        )
    end
    for scope in validation.scopes
        scope_symbol = symbol(scope)
        isnothing(_normalization_scope_specification(scope_symbol)) && continue
        key = (scope_symbol, node_id(scope))
        attributes = MultiScaleTreeGraph.node_attributes(scope)
        phytomer_count = get(attributes, :PhytomerCount, nothing)
        (phytomer_count === nothing || ismissing(phytomer_count)) &&
            throw(ArgumentError(
                "$(scope_symbol) $(node_id(scope)) requires PhytomerCount in canonical schema v$(_AMAPSIM_MTG_SCHEMA_VERSION)",
            ))
        _canonical_nonnegative_count(
            phytomer_count,
            (scope_symbol, " ", node_id(scope), " PhytomerCount"),
        ) == get(phytomer_statistics.counts, key, 0) || throw(ArgumentError(
            "$(scope_symbol) $(node_id(scope)) PhytomerCount disagrees with its topology",
        ))
        legacy_count = get(attributes, :LegacyTestCount, nothing)
        if !(legacy_count === nothing || ismissing(legacy_count))
            throw(ArgumentError(
                "$(scope_symbol) $(node_id(scope)) cannot retain LegacyTestCount " *
                "in canonical schema v$(_AMAPSIM_MTG_SCHEMA_VERSION)",
            ))
        end
        development_site_count = get(attributes, :DevelopmentSiteCount, nothing)
        if development_site_count === nothing || ismissing(development_site_count)
            throw(ArgumentError(
                "$(scope_symbol) $(node_id(scope)) requires DevelopmentSiteCount " *
                "in canonical schema v$(_AMAPSIM_MTG_SCHEMA_VERSION)",
            ))
        end
        _canonical_nonnegative_count(
            development_site_count,
            (scope_symbol, " ", node_id(scope), " DevelopmentSiteCount"),
        ) >= get(phytomer_statistics.legacy_rank_maxima, key, 0) ||
            throw(ArgumentError(
                "$(scope_symbol) $(node_id(scope)) DevelopmentSiteCount is " *
                "smaller than its phytomer legacy ranks",
            ))
    end
    bearer_attribute_names = (
        :BearerPhytomerID,
        :BearerAxisID,
        :BearerAxisPhytomerIndex,
        :BearerAxisInternodeIndex,
        :BearerInternodeID,
    )
    for axis in validation.axes
        scale(axis) == AMAPSIM_MTG_SCALES.axis || throw(ArgumentError(
            "canonical Axis $(node_id(axis)) must be at MTG scale $(AMAPSIM_MTG_SCALES.axis)",
        ))
        axis_parent = parent(axis)
        isnothing(axis_parent) && throw(ArgumentError(
            "canonical Axis $(node_id(axis)) has no bearer",
        ))
        attributes = MultiScaleTreeGraph.node_attributes(axis)
        _canonical_index(
            index(axis),
            ("canonical Axis ", node_id(axis), " MTG index"),
        )
        initialization_bearer_id = _canonical_index(
            get(attributes, :InitializationBearerID, nothing),
            ("canonical Axis ", node_id(axis), " InitializationBearerID"),
        )
        initialization_bearer = get(node_by_id, initialization_bearer_id, nothing)
        isnothing(initialization_bearer) && throw(ArgumentError(
            "canonical Axis $(node_id(axis)) InitializationBearerID is absent",
        ))
        _normalization_owner_axis(initialization_bearer) === axis ||
            throw(ArgumentError(
                "canonical Axis $(node_id(axis)) InitializationBearerID belongs to another Axis",
            ))
        if symbol(axis_parent) == AMAPSIM_MTG_SYMBOLS.plant
            link(axis) == :/ || throw(ArgumentError(
                "primary Axis $(node_id(axis)) must use the / link from its Plant",
            ))
            for name in bearer_attribute_names
                value = get(attributes, name, nothing)
                (value === nothing || ismissing(value)) || throw(ArgumentError(
                    "primary Axis $(node_id(axis)) cannot carry lateral bearer attribute $name",
                ))
            end
            continue
        end
        symbol(axis_parent) == AMAPSIM_MTG_SYMBOLS.phytomer || throw(ArgumentError(
            "canonical Axis $(node_id(axis)) must be a direct child of a Plant or bearer Phytomer",
        ))
        phytomer = axis_parent
        bearer_internode_match = _normalization_unique_direct_child(
            phytomer,
            AMAPSIM_MTG_SYMBOLS.internode,
        )
        bearer_internode_match.count == 1 || throw(ArgumentError(
            "lateral Axis $(node_id(axis)) bearer Phytomer $(node_id(phytomer)) must contain exactly one direct Internode",
        ))
        bearer_internode = something(bearer_internode_match.match)
        expected = (
            BearerPhytomerID=node_id(phytomer),
            BearerAxisID=node_id(_normalization_owner_axis(phytomer)),
            BearerAxisPhytomerIndex=phytomer[:AxisPhytomerIndex],
            BearerAxisInternodeIndex=phytomer[:AxisInternodeIndex],
            BearerInternodeID=node_id(bearer_internode),
        )
        for (name, value) in pairs(expected)
            actual = _canonical_index(
                get(attributes, name, nothing),
                ("lateral Axis ", node_id(axis), " ", name),
            )
            actual == value || throw(ArgumentError(
                "lateral Axis $(node_id(axis)) $name disagrees with its bearer Phytomer",
            ))
        end
        link(axis) == :+ || throw(ArgumentError(
            "lateral Axis $(node_id(axis)) must use the + link from its bearer Phytomer",
        ))
    end
    return root
end
