@testmodule GeometryAxisOwnedFixtures begin
    using AMAPSim, MultiScaleTreeGraph
    using Random: default_rng
    using Serialization: serialize

    same_nodes(a, b) = length(a) == length(b) && all(a[i] === b[i] for i in eachindex(b))
    function child(parent, link, symbol, rank, scale; attributes=Dict{Symbol,Any}())
        Node(parent, NodeMTG(link, symbol, rank, scale), attributes)
    end
    function fixture()
        scene = Node(NodeMTG(:/, :Scene, 1, 0), Dict{Symbol,Any}())
        axis = child(scene, :+, :Axis, 1, 2)
        annual = child(axis, :/, :AnnualShoot, 1, 3)
        gu = child(annual, :/, :GrowthUnit, 1, 4)
        phytomer = child(gu, :/, :Phytomer, 1, 7)
        wood = child(phytomer, :/, :Internode, 1, 8;
            attributes=Dict{Symbol,Any}(:AxisInternodeIndex => 3))
        leaf = child(phytomer, :+, :Leaf, 1, 8;
            attributes=Dict{Symbol,Any}(:AxisInternodeIndex => 1))
        nested = child(phytomer, :+, :Axis, 2, 2)
        foreign = child(nested, :/, :Internode, 1, 8;
            attributes=Dict{Symbol,Any}(:AxisInternodeIndex => 1))
        other = child(phytomer, :/, :Axis, 3, 2)
        child(other, :+, :Leaf, 1, 8)
        direct = child(axis, :/, :Internode, 2, 8;
            attributes=Dict{Symbol,Any}(:AxisInternodeIndex => 2))
        inactive = child(axis, :+, :Leaf, 2, 8;
            attributes=Dict{Symbol,Any}(:OrganState => :dead))
        scaffold = child(axis, :/, :Internode, 3, 8;
            attributes=Dict{Symbol,Any}(:RuntimeScaffold => true))
        return (; scene, axis, gu, wood, leaf, nested, foreign, direct, inactive, scaffold)
    end
    # Independent former whole-subtree selection, followed by the documented
    # scaffold/index checks. Ownership follows actual parents, never link kind.
    function former(axis)
        AMAPSim.organ_is_active(axis) || return Node[]
        products = filter(traverse(axis, identity)) do node
            symbol(node) in (:Internode, :Leaf) || return false
            owner = parent(node)
            while owner !== nothing && symbol(owner) !== :Axis
                owner = parent(owner)
            end
            owner === nothing && throw(ArgumentError(
                "node $(node_id(node)) has no :Axis ancestor"))
            owner === axis && AMAPSim.organ_is_active(node)
        end
        function scaffold(node)
            symbol(node) === :Internode || return false
            value = get(node_attributes(node), :RuntimeScaffold, false)
            (value === nothing || ismissing(value)) && return false
            value isa Bool || throw(ArgumentError("RuntimeScaffold must be a boolean on node $(node_id(node))"))
            return value
        end
        count(scaffold, products) <= 1 || throw(ArgumentError(
            "an axis may have at most one runtime scaffold internode"))
        filter!(node -> !scaffold(node), products)
        function position(node)
            value = get(node_attributes(node), :AxisInternodeIndex, nothing)
            value !== nothing && return value
            parent(node) === nothing && return nothing
            return get(node_attributes(parent(node)), :AxisInternodeIndex, nothing)
        end
        sort!(products; by=node -> (position(node) isa Integer ? Int(position(node)) : 0, node_id(node)))
        count(node -> position(node) === nothing, products) <= 1 || throw(ArgumentError(
            "an axis may have at most one initial product without AxisInternodeIndex"))
        return products
    end
    function state(scene)
        [(node_id(node), parent(node) === nothing ? nothing : node_id(parent(node)),
          link(node), symbol(node), scale(node), deepcopy(Dict(pairs(node_attributes(node)))))
         for node in traverse(scene, identity)]
    end
    function rng_state()
        io = IOBuffer()
        serialize(io, copy(default_rng()))
        take!(io)
    end
    function error_result(query, axis)
        try
            query(axis)
            nothing
        catch exception
            (typeof(exception), sprint(showerror, exception))
        end
    end
end

@testitem "Geometry ownership preserves mixed selection, sorted products and RNG" setup=[GeometryAxisOwnedFixtures] begin
    using AMAPSim, MultiScaleTreeGraph
    using .GeometryAxisOwnedFixtures: fixture, former, same_nodes, state, rng_state
    f = fixture()
    before, rng_before = state(f.scene), rng_state()
    mixed = AMAPSim._axis_owned_nodes(f.axis, (:Internode, :Leaf))
    @test same_nodes(mixed, [f.wood, f.leaf, f.direct, f.inactive, f.scaffold])
    @test same_nodes(AMAPSim._axis_owned_nodes(f.axis, :Internode), [f.wood, f.direct, f.scaffold])
    @test same_nodes(AMAPSim._axis_owned_nodes(f.axis, :Leaf), [f.leaf, f.inactive])
    @test same_nodes(AMAPSim._axis_owned_nodes(f.axis, ()), typeof(f.axis)[])
    @test same_nodes(AMAPSim._axis_owned_nodes(f.axis, (:Axis,)), [f.axis])
    @test same_nodes(AMAPSim._axis_geometry_products(f.axis), [f.leaf, f.direct, f.wood])
    @test same_nodes(AMAPSim._axis_geometry_products(f.axis), former(f.axis))
    @test isempty(AMAPSim._axis_geometry_products(f.gu)) && isempty(former(f.gu))
    @test isempty(AMAPSim._axis_geometry_products(f.leaf)) && isempty(former(f.leaf))
    orphan = Node(NodeMTG(:/, :Internode, 1, 8), Dict{Symbol,Any}())
    @test_throws ArgumentError AMAPSim._axis_geometry_products(orphan)
    @test_throws ArgumentError former(orphan)
    @test isequal(state(f.scene), before)
    @test rng_state() == rng_before
    f.direct[:AxisInternodeIndex] = 1 # Existing equal indices use node ID as tie-breaker.
    @test same_nodes(AMAPSim._axis_geometry_products(f.axis), [f.leaf, f.direct, f.wood])
    @test same_nodes(AMAPSim._axis_geometry_products(f.axis), former(f.axis))
end

@testitem "Geometry ownership preserves inactive axes and validation errors" setup=[GeometryAxisOwnedFixtures] begin
    using AMAPSim, MultiScaleTreeGraph
    using .GeometryAxisOwnedFixtures: fixture, former, same_nodes, error_result, child
    f = fixture()
    pop!(f.wood, :AxisInternodeIndex)
    @test same_nodes(AMAPSim._axis_geometry_products(f.axis), [f.wood, f.leaf, f.direct])
    pop!(f.leaf, :AxisInternodeIndex)
    @test error_result(AMAPSim._axis_geometry_products, f.axis) == error_result(former, f.axis)
    @test first(error_result(AMAPSim._axis_geometry_products, f.axis)) === ArgumentError
    f.axis[:OrganState] = :dead
    @test isempty(AMAPSim._axis_geometry_products(f.axis))
    @test same_nodes(AMAPSim._axis_geometry_products(f.axis), former(f.axis))
    f = fixture()
    second = child(f.axis, :/, :Internode, 4, 8;
        attributes=Dict{Symbol,Any}(:RuntimeScaffold => true))
    @test error_result(AMAPSim._axis_geometry_products, f.axis) == error_result(former, f.axis)
    @test first(error_result(AMAPSim._axis_geometry_products, f.axis)) === ArgumentError
    second[:OrganState] = :dead
    @test same_nodes(AMAPSim._axis_geometry_products(f.axis), former(f.axis))
    f.scaffold[:RuntimeScaffold] = "invalid"
    @test error_result(AMAPSim._axis_geometry_products, f.axis) == error_result(former, f.axis)
end

@testitem "Geometry ownership follows cached insertion and reparenting" setup=[GeometryAxisOwnedFixtures] begin
    using AMAPSim, MultiScaleTreeGraph
    using .GeometryAxisOwnedFixtures: fixture, former, same_nodes, child, state, rng_state
    f = fixture()
    cache_nodes!(f.axis)
    @test same_nodes(AMAPSim._axis_geometry_products(f.axis), former(f.axis))
    added = child(f.axis, :+, :Leaf, 3, 8;
        attributes=Dict{Symbol,Any}(:AxisInternodeIndex => 4))
    @test same_nodes(AMAPSim._axis_geometry_products(f.axis), [f.leaf, f.direct, f.wood, added])
    cache_nodes!(f.axis; overwrite=true)
    reparent!(f.direct, f.nested)
    @test same_nodes(AMAPSim._axis_geometry_products(f.axis), [f.leaf, f.wood, added])
    @test same_nodes(AMAPSim._axis_geometry_products(f.axis), former(f.axis))
    reparent!(f.direct, f.axis)
    reparent!(f.axis, nothing)
    before, rng_before = state(f.axis), rng_state()
    @test same_nodes(AMAPSim._axis_geometry_products(f.axis), [f.leaf, f.direct, f.wood, added])
    @test same_nodes(AMAPSim._axis_geometry_products(f.axis), former(f.axis))
    @test isequal(state(f.axis), before)
    @test rng_state() == rng_before
end
