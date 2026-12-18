const _AMAPSIM_MTG_SCHEMA_NAME = "AMAPSim.jl"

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

const _LEGACY_TEST_SITE_ATTRIBUTES = (
    :TestSiteIndex,
    :GrowthUnitTestIndex,
    :CycleTestIndex,
    :AxisTestIndex,
    :RealizedInternode,
    :CycleTail,
)

const _PHYTOMER_RANK_SCOPES = (
    (
        scope_symbol=AMAPSIM_MTG_SYMBOLS.axis,
        legacy_rank=:LegacyAxisTestIndex,
        phytomer_rank=:AxisPhytomerIndex,
    ),
    (
        scope_symbol=AMAPSIM_MTG_SYMBOLS.growth_unit,
        legacy_rank=:LegacyGrowthUnitTestIndex,
        phytomer_rank=:GrowthUnitPhytomerIndex,
    ),
    (
        scope_symbol=AMAPSIM_MTG_SYMBOLS.growth_cycle,
        legacy_rank=:LegacyCycleTestIndex,
        phytomer_rank=:CyclePhytomerIndex,
    ),
    (
        scope_symbol=AMAPSIM_MTG_SYMBOLS.zone,
        legacy_rank=:LegacyZoneTestIndex,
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
end

function _mtg_preorder(root::N) where {N<:Node}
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
    nodes = _mtg_preorder(root)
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
        elseif node_symbol in (:TestSite, :Metamer)
            throw(ArgumentError(
                "$context cannot contain $node_symbol nodes. Use Phytomer for realized units.",
            ))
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

function _mtg_ancestor(node, target_symbol::Symbol)
    current = node
    while !isnothing(current)
        symbol(current) == target_symbol && return current
        current = parent(current)
    end
    return nothing
end

function _mtg_unique_direct_child(node, target_symbol::Symbol)
    match = nothing
    count = 0
    for child in MultiScaleTreeGraph.children(node)
        symbol(child) == target_symbol || continue
        count += 1
        match = child
    end
    return (; match, count)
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

function _mtg_owner_axis(node)
    axis = _mtg_ancestor(node, AMAPSIM_MTG_SYMBOLS.axis)
    isnothing(axis) && throw(ArgumentError(
        "node $(node_id(node)) is not contained in an AMAPSim Axis",
    ))
    return axis
end

function _mtg_scope(node, scope_symbol::Symbol)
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

function _validate_optional_modular_hierarchy(nodes, context::AbstractString)
    for node in nodes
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
        _canonical_index(
            index(node),
            (context, " ", node_symbol, " ", node_id(node), " MTG index"),
        )
        _mtg_owner_axis(node)
    end
    return nothing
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
    _mtg_owner_axis(node)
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
    specification = _PHYTOMER_RANK_SCOPES[specification_position]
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
    for specification_position in eachindex(_PHYTOMER_RANK_SCOPES)
        specification = _PHYTOMER_RANK_SCOPES[specification_position]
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
        _mtg_scope(phytomer, AMAPSIM_MTG_SYMBOLS.axis),
        ranks.AxisPhytomerIndex,
        ranks.LegacyAxisTestIndex,
        phytomer_id,
    )
    _record_canonical_phytomer_rank!(
        statistics,
        2,
        _mtg_scope(phytomer, AMAPSIM_MTG_SYMBOLS.growth_unit),
        ranks.GrowthUnitPhytomerIndex,
        ranks.LegacyGrowthUnitTestIndex,
        phytomer_id,
    )
    _record_canonical_phytomer_rank!(
        statistics,
        3,
        _mtg_scope(phytomer, AMAPSIM_MTG_SYMBOLS.growth_cycle),
        ranks.CyclePhytomerIndex,
        ranks.LegacyCycleTestIndex,
        phytomer_id,
    )
    _record_canonical_phytomer_rank!(
        statistics,
        4,
        _mtg_scope(phytomer, AMAPSIM_MTG_SYMBOLS.zone),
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
    _validate_optional_modular_hierarchy(validation.nodes, context)
    _validate_physiological_age_state(root)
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
        _mtg_owner_axis(bud)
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
        scaffold_axis_id = node_id(_mtg_owner_axis(internode))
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
        _mtg_owner_axis(internode)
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
    for specification_position in eachindex(_PHYTOMER_RANK_SCOPES)
        specification = _PHYTOMER_RANK_SCOPES[specification_position]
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
        _mtg_owner_axis(initialization_bearer) === axis ||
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
        bearer_internode_match = _mtg_unique_direct_child(
            phytomer,
            AMAPSIM_MTG_SYMBOLS.internode,
        )
        bearer_internode_match.count == 1 || throw(ArgumentError(
            "lateral Axis $(node_id(axis)) bearer Phytomer $(node_id(phytomer)) must contain exactly one direct Internode",
        ))
        bearer_internode = something(bearer_internode_match.match)
        expected = (
            BearerPhytomerID=node_id(phytomer),
            BearerAxisID=node_id(_mtg_owner_axis(phytomer)),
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
