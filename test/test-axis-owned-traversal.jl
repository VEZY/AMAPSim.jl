@testmodule AxisOwnedTraversalFixtures begin
    using AMAPSim
    using MultiScaleTreeGraph

    same_nodes(actual, expected) = length(actual) == length(expected) &&
        all(actual[index] === expected[index] for index in eachindex(expected))

    function fixture()
        scene = Node(NodeMTG(:/, :Scene, 1, 0), Dict{Symbol,Any}())
        child(parent, symbol, index, scale) =
            Node(parent, NodeMTG(:/, symbol, index, scale), Dict{Symbol,Any}())
        axis = child(scene, :Axis, 1, 2)
        annual_shoot = child(axis, :AnnualShoot, 1, 3)
        first_growth_unit = child(annual_shoot, :GrowthUnit, 9, 4)
        first_phytomer = child(first_growth_unit, :Phytomer, 9, 7)
        first_internode = child(first_phytomer, :Internode, 1, 8)
        nested_axis = child(first_phytomer, :Axis, 2, 2)
        nested_growth_unit = child(nested_axis, :GrowthUnit, 1, 4)
        nested_phytomer = child(nested_growth_unit, :Phytomer, 1, 7)
        child(nested_phytomer, :Internode, 1, 8)
        grandchild_axis = child(nested_phytomer, :Axis, 3, 2)
        grandchild_phytomer = child(grandchild_axis, :Phytomer, 1, 7)
        child(grandchild_phytomer, :Leaf, 1, 8)
        # An own sibling follows the nested subtree; pruning must resume here.
        first_leaf = child(first_phytomer, :Leaf, 2, 8)
        # Compressed topology omits all intervening modular containers.
        direct_phytomer = child(axis, :Phytomer, 2, 7)
        direct_internode = child(direct_phytomer, :Internode, 1, 8)
        last_growth_unit = child(axis, :GrowthUnit, 1, 4)
        last_phytomer = child(last_growth_unit, :Phytomer, 1, 7)
        last_internode = child(last_phytomer, :Internode, 1, 8)
        last_leaf = child(last_phytomer, :Leaf, 2, 8)
        return (; scene, axis, first_growth_unit, first_phytomer,
            first_internode, first_leaf, nested_axis, nested_phytomer,
            direct_phytomer, direct_internode, last_growth_unit,
            last_phytomer, last_internode, last_leaf)
    end

    # Independent former selection: visit the whole subtree, then resolve
    # each candidate's nearest Axis through its actual parent chain.
    function full_traversal_oracle(axis, target)
        return filter(traverse(axis, identity)) do node
            symbol(node) == target || return false
            current = node
            while current !== nothing && symbol(current) != :Axis
                current = parent(current)
            end
            return current === axis
        end
    end
end

@testitem "Lateral-axis selection follows owned topology and live mutations" setup=[AxisOwnedTraversalFixtures] begin
    using AMAPSim
    using MultiScaleTreeGraph
    using .AxisOwnedTraversalFixtures: fixture, same_nodes

    f = fixture()
    f.nested_axis[:BearerAxisID] = node_id(f.axis)
    grandchild_axis = only(filter(node -> symbol(node) == :Axis,
        children(f.nested_phytomer)))
    grandchild_axis[:BearerAxisID] = node_id(f.nested_axis)
    lateral(parent, bearer, index) = Node(parent,
        NodeMTG(:+, :Axis, index, 2),
        Dict{Symbol,Any}(:BearerAxisID => node_id(bearer)))
    direct_lateral = lateral(f.direct_phytomer, f.axis, 4)
    # An owned continuation can itself contain another bearer Phytomer.
    continuation = Node(f.last_phytomer, NodeMTG(:<, :Phytomer, 2, 7),
        Dict{Symbol,Any}())
    continued_lateral = lateral(continuation, f.axis, 5)
    # Boundary detection also handles compressed botanical containers.
    compressed_lateral = lateral(f.axis, f.axis, 6)

    former_selection(axis) = filter(traverse(axis, identity)) do node
        symbol(node) == :Axis && node !== axis &&
            get(node_attributes(node), :BearerAxisID, nothing) == node_id(axis)
    end
    function check_selection(axis)
        actual = AMAPSim._axis_lateral_axes(axis)
        @test actual isa Vector{typeof(axis)}
        @test same_nodes(actual, former_selection(axis))
        return actual
    end
    @test same_nodes(check_selection(f.axis),
        [f.nested_axis, direct_lateral, continued_lateral, compressed_lateral])
    @test same_nodes(check_selection(f.nested_axis), [grandchild_axis])

    cache_nodes!(f.axis)
    inserted = lateral(f.first_phytomer, f.axis, 7)
    @test inserted in check_selection(f.axis)
    cache_nodes!(f.axis; overwrite=true)
    reparent!(direct_lateral, f.nested_phytomer)
    direct_lateral[:BearerAxisID] = node_id(f.nested_axis)
    @test !(direct_lateral in check_selection(f.axis))
    @test same_nodes(check_selection(f.nested_axis),
        [grandchild_axis, direct_lateral])
    reparent!(direct_lateral, continuation)
    direct_lateral[:BearerAxisID] = node_id(f.axis)
    @test direct_lateral in check_selection(f.axis)
    # Detachment preserves attributes; pruning removes their columnar rows.
    reparent!(f.nested_axis, nothing)
    @test same_nodes(check_selection(f.nested_axis), [grandchild_axis])
    @test !(f.nested_axis in check_selection(f.axis))
    reparent!(f.nested_axis, f.first_phytomer)
    prune!(f.nested_axis)
    @test !(f.nested_axis in check_selection(f.axis))
    reparent!(f.axis, nothing)
    @test same_nodes(check_selection(f.axis),
        [inserted, continued_lateral, direct_lateral, compressed_lateral])
end

@testitem "Axis-owned selection preserves preorder across nested and compressed topology" setup=[AxisOwnedTraversalFixtures] begin
    using AMAPSim
    using .AxisOwnedTraversalFixtures: fixture, same_nodes, full_traversal_oracle

    f = fixture()
    expectations = (
        :Axis => [f.axis],
        :GrowthUnit => [f.first_growth_unit, f.last_growth_unit],
        :Phytomer => [f.first_phytomer, f.direct_phytomer, f.last_phytomer],
        :Internode => [f.first_internode, f.direct_internode, f.last_internode],
        :Leaf => [f.first_leaf, f.last_leaf],
        :Flower => typeof(f.axis)[],
    )
    for (target, expected) in expectations
        actual = AMAPSim._axis_owned_nodes(f.axis, target)
        @test actual isa Vector{typeof(f.axis)}
        @test same_nodes(actual, expected)
        @test same_nodes(actual, full_traversal_oracle(f.axis, target))
    end
end

@testitem "Axis-owned selections retain live node references with independent result storage" setup=[AxisOwnedTraversalFixtures] begin
    using AMAPSim
    using MultiScaleTreeGraph
    using .AxisOwnedTraversalFixtures: fixture, same_nodes

    f = fixture()
    original_children = copy(children(f.axis))
    selected = AMAPSim._axis_owned_nodes(f.axis, :Phytomer)
    selected[1][:SelectionProbe] = :changed
    @test f.first_phytomer[:SelectionProbe] === :changed
    empty!(selected)
    push!(selected, f.nested_phytomer)
    @test same_nodes(children(f.axis), original_children)
    @test same_nodes(AMAPSim._axis_owned_nodes(f.axis, :Phytomer),
        [f.first_phytomer, f.direct_phytomer, f.last_phytomer])
end

@testitem "Axis-owned selections follow cached topology mutations and detached axes" setup=[AxisOwnedTraversalFixtures] begin
    using AMAPSim
    using MultiScaleTreeGraph
    using .AxisOwnedTraversalFixtures: fixture, same_nodes, full_traversal_oracle

    f = fixture()
    cache_nodes!(f.axis)
    @test same_nodes(AMAPSim._axis_owned_nodes(f.axis, :Phytomer),
        [f.first_phytomer, f.direct_phytomer, f.last_phytomer])
    @test same_nodes(AMAPSim._axis_owned_nodes(f.axis, :Phytomer),
        full_traversal_oracle(f.axis, :Phytomer))

    inserted = Node(f.last_growth_unit, NodeMTG(:/, :Phytomer, 3, 7),
        Dict{Symbol,Any}())
    @test same_nodes(AMAPSim._axis_owned_nodes(f.axis, :Phytomer),
        [f.first_phytomer, f.direct_phytomer, f.last_phytomer, inserted])
    @test same_nodes(AMAPSim._axis_owned_nodes(f.axis, :Phytomer),
        full_traversal_oracle(f.axis, :Phytomer))

    cache_nodes!(f.axis; overwrite=true)
    reparent!(f.direct_phytomer, f.nested_axis)
    @test same_nodes(AMAPSim._axis_owned_nodes(f.axis, :Phytomer),
        [f.first_phytomer, f.last_phytomer, inserted])
    @test same_nodes(AMAPSim._axis_owned_nodes(f.axis, :Phytomer),
        full_traversal_oracle(f.axis, :Phytomer))

    reparent!(f.direct_phytomer, f.axis)
    expected = [f.first_phytomer, f.last_phytomer, inserted, f.direct_phytomer]
    @test same_nodes(AMAPSim._axis_owned_nodes(f.axis, :Phytomer), expected)
    @test same_nodes(AMAPSim._axis_owned_nodes(f.axis, :Phytomer),
        full_traversal_oracle(f.axis, :Phytomer))

    cache_nodes!(f.axis; overwrite=true)
    reparent!(f.axis, nothing)
    @test parent(f.axis) === nothing
    @test isempty(children(f.scene))
    @test same_nodes(AMAPSim._axis_owned_nodes(f.axis, :Phytomer), expected)
    @test same_nodes(AMAPSim._axis_owned_nodes(f.axis, :Phytomer),
        full_traversal_oracle(f.axis, :Phytomer))
end

@testitem "Physical neighbors preserve direction, ownership and first-preorder ties" setup=[AxisOwnedTraversalFixtures] begin
    using AMAPSim
    using MultiScaleTreeGraph
    using .AxisOwnedTraversalFixtures: fixture

    f = fixture()
    f.first_phytomer[:AxisInternodeIndex] = 2
    f.direct_phytomer[:AxisInternodeIndex] = 1
    f.last_phytomer[:AxisInternodeIndex] = 3
    f.nested_phytomer[:AxisInternodeIndex] = 1
    Node(f.nested_axis, NodeMTG(:/, :Phytomer, 3, 7),
        Dict{Symbol,Any}(:AxisInternodeIndex => 3))
    duplicate = Node(f.last_growth_unit, NodeMTG(:/, :Phytomer, 8, 7),
        Dict{Symbol,Any}(:AxisInternodeIndex => 1))
    outside_axis = Node(f.scene, NodeMTG(:+, :Axis, 99, 2), Dict{Symbol,Any}())
    Node(outside_axis, NodeMTG(:/, :Phytomer, 4, 7),
        Dict{Symbol,Any}(:AxisInternodeIndex => 4))

    @test AMAPSim._adjacent_axis_phytomer(f.axis, f.first_phytomer, 0) ===
        f.direct_phytomer
    @test AMAPSim._adjacent_axis_phytomer(f.axis, f.first_phytomer, 1) ===
        f.last_phytomer
    @test AMAPSim._adjacent_axis_phytomer(f.axis, f.first_phytomer, -7) ===
        f.last_phytomer
    @test AMAPSim._adjacent_axis_phytomer(f.axis, f.direct_phytomer, 0) === nothing
    @test AMAPSim._adjacent_axis_phytomer(f.axis, f.last_phytomer, 1) === nothing

    # Moving the first duplicate changes preorder, independently of node IDs.
    reparent!(f.direct_phytomer, f.last_growth_unit)
    @test AMAPSim._adjacent_axis_phytomer(f.axis, f.first_phytomer, 0) === duplicate
    f.first_phytomer[:AxisInternodeIndex] = -1
    @test_throws DomainError AMAPSim._adjacent_axis_phytomer(f.axis, f.first_phytomer, 0)
end
