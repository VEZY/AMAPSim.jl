@testitem "Pipe-model secondary growth uses demand on Internode products" begin
    using AMAPSim
    using MultiScaleTreeGraph

    scene = Node(NodeMTG(:/, :Scene, 1, 0), Dict{Symbol,Any}())
    plant = Node(scene, NodeMTG(:/, :Plant, 1, 1), Dict{Symbol,Any}())
    trunk = Node(
        plant,
        NodeMTG(:/, :Axis, 1, 2),
        Dict{Symbol,Any}(:InitialPhysiologicalAge => 1),
    )
    trunk_base = Node(
        trunk,
        NodeMTG(:<, :Internode, 1, 3),
        Dict{Symbol,Any}(
            :AxisInternodeIndex => 1,
            :Width => 1.0,
            :Thickness => 1.0,
        ),
    )
    trunk_tip = Node(
        trunk,
        NodeMTG(:<, :Internode, 2, 3),
        Dict{Symbol,Any}(
            :AxisInternodeIndex => 2,
            :Width => 1.0,
            :Thickness => 1.0,
        ),
    )
    branch = Node(
        trunk,
        NodeMTG(:+, :Axis, 2, 2),
        Dict{Symbol,Any}(
            :InitialPhysiologicalAge => 2,
            :BearerAxisID => node_id(trunk),
            :BearerAxisInternodeIndex => 2,
        ),
    )
    branch_internode = Node(
        branch,
        NodeMTG(:<, :Internode, 1, 3),
        Dict{Symbol,Any}(
            :AxisInternodeIndex => 1,
            :Width => 0.4,
            :Thickness => 0.4,
        ),
    )

    branch_leaf = Node(
        branch,
        NodeMTG(:+, :Axis, 3, 2),
        Dict{Symbol,Any}(
            :InitialPhysiologicalAge => 4,
            :BearerAxisID => node_id(branch),
            :BearerAxisInternodeIndex => 1,
        ),
    )
    branch_leaf_organ = Node(
        branch_leaf,
        NodeMTG(:<, :Internode, 1, 3),
        Dict{Symbol,Any}(
            :AxisInternodeIndex => 1,
            :EstimatedArea => 4.0,
        ),
    )
    trunk_leaf = Node(
        trunk,
        NodeMTG(:+, :Axis, 4, 2),
        Dict{Symbol,Any}(
            :InitialPhysiologicalAge => 4,
            :BearerAxisID => node_id(trunk),
            :BearerAxisInternodeIndex => 1,
        ),
    )
    trunk_leaf_organ = Node(
        trunk_leaf,
        NodeMTG(:<, :Internode, 1, 3),
        Dict{Symbol,Any}(
            :AxisInternodeIndex => 1,
            :EstimatedArea => 1.0,
        ),
    )

    @test AMAPSim.apply_pipe_model!(
        scene;
        demand_attribute=:EstimatedArea,
        woody_physiological_ages=(1, 2),
        area_coefficient=1.0,
    ) === scene

    diameter(primary, demand) = sqrt(4 * (pi * primary^2 / 4 + demand) / pi)
    @test trunk_base[:PipeModelSupportedDemand] == 5.0
    @test trunk_tip[:PipeModelSupportedDemand] == 4.0
    @test branch_internode[:PipeModelSupportedDemand] == 4.0
    @test trunk_base[:Width] ≈ diameter(1.0, 5.0)
    @test trunk_tip[:Width] ≈ diameter(1.0, 4.0)
    @test branch_internode[:Width] ≈ diameter(0.4, 4.0)
    @test trunk_base[:Width] > trunk_tip[:Width] > trunk_base[:PrimaryGrowthDiameter]
    @test branch_internode[:SecondaryGrowthApplied] === true
    @test trunk_base[:Thickness] == trunk_base[:Width]

    first_widths = (
        trunk_base[:Width],
        trunk_tip[:Width],
        branch_internode[:Width],
    )
    AMAPSim.apply_pipe_model!(
        scene;
        demand_attribute=:EstimatedArea,
        woody_physiological_ages=(1, 2),
        area_coefficient=1.0,
    )
    @test first_widths == (
        trunk_base[:Width],
        trunk_tip[:Width],
        branch_internode[:Width],
    )

    branch_leaf_organ[:EstimatedArea] = 0.0
    trunk_leaf_organ[:EstimatedArea] = 0.0
    AMAPSim.apply_pipe_model!(
        scene;
        demand_attribute=:EstimatedArea,
        woody_physiological_ages=(1, 2),
        area_coefficient=1.0,
    )
    @test first_widths == (
        trunk_base[:Width],
        trunk_tip[:Width],
        branch_internode[:Width],
    )

    # A custom law supplies a total section. Other ages still use the
    # ordinary model, including demand passed through the fitted branch.
    branch_leaf_organ[:EstimatedArea] = 4.0
    custom(pa, primary, demand) = pa == 2 ? max(primary, demand / 2) : nothing
    options = (demand_attribute=:EstimatedArea, woody_physiological_ages=(1, 2))
    AMAPSim.apply_pipe_model!(scene; options..., section_law=custom, irreversible=false)
    @test branch_internode[:PipeModelCrossSectionArea] == 2.0
    @test trunk_base[:Width] ≈ diameter(1.0, 4.0)
    branch_leaf_organ[:EstimatedArea] = 0.0
    AMAPSim.apply_pipe_model!(scene; options..., section_law=custom)
    @test branch_internode[:PipeModelCrossSectionArea] == 2.0
    for bad in (-1.0, 0.0, Inf, NaN, true)
        @test_throws DomainError AMAPSim.apply_pipe_model!(
            scene; options..., section_law=(pa, a, d) -> bad,
        )
    end
    @test branch_internode[:PipeModelCrossSectionArea] == 2.0

    # A missing initial age would silently reclassify this woody branch.
    branch[:InitialPhysiologicalAge] = missing
    @test_throws ArgumentError AMAPSim.apply_pipe_model!(
        scene;
        demand_attribute=:EstimatedArea,
        woody_physiological_ages=(1, 2),
    )
    branch[:InitialPhysiologicalAge] = 2
    branch_leaf_organ[:EstimatedArea] = -1.0
    @test_throws DomainError AMAPSim.apply_pipe_model!(
        scene;
        demand_attribute=:EstimatedArea,
        woody_physiological_ages=(1, 2),
        area_coefficient=1.0,
    )
end

@testitem "Development refreshes the stored pipe-model primary diameter" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters,
        seed=2026,
    )
    run!(model; outputs=:none)
    developed = filter(traverse(topology.axis, identity)) do node
        symbol(node) == :Internode || return false
        get(node_attributes(node), :RuntimeScaffold, false) === true && return false
        owner = parent(node)
        while owner !== nothing && symbol(owner) != :Axis
            owner = parent(owner)
        end
        return owner === topology.axis
    end
    @test length(developed) == 1
    internode = only(developed)
    internode[:PrimaryGrowthDiameter] = -1.0
    internode[:PipeModelCrossSectionArea] = 123.0

    AMAPSim._update_axis_dimensions!(
        topology.axis,
        Int(topology.axis[:DevelopmentSiteCount]),
        parameters,
    )

    @test internode[:PrimaryGrowthDiameter] == internode[:Width]
    @test internode[:PrimaryGrowthDiameter] >= 0.0
    @test internode[:PipeModelCrossSectionArea] == 123.0
end

@testitem "Pipe-model counts direct developmental Leaf demand through its bearer axis" begin
    using AMAPSim
    using MultiScaleTreeGraph

    scene = Node(NodeMTG(:/, :Scene, 1, 0), Dict{Symbol,Any}())
    plant = Node(scene, NodeMTG(:/, :Plant, 1, 1), Dict{Symbol,Any}())
    trunk = Node(
        plant,
        NodeMTG(:/, :Axis, 1, 2),
        Dict{Symbol,Any}(:InitialPhysiologicalAge => 1),
    )

    function add_phytomer_internode!(axis, position, width)
        phytomer = Node(
            axis,
            NodeMTG(:/, :Phytomer, position, 7),
            Dict{Symbol,Any}(:AxisInternodeIndex => position),
        )
        internode = Node(
            phytomer,
            NodeMTG(:/, :Internode, 1, 8),
            Dict{Symbol,Any}(
                :OrganIndex => 1,
                :AxisInternodeIndex => position,
                :Width => width,
                :Thickness => width,
            ),
        )
        return (; phytomer, internode)
    end

    function add_direct_leaf_axis!(
        bearer,
        bearer_axis,
        bearer_position,
        demand,
        axis_index,
    )
        axis = Node(
            bearer,
            NodeMTG(:+, :Axis, axis_index, 2),
            Dict{Symbol,Any}(
                :Nature => 0,
                :InitialPhysiologicalAge => 4,
                :BearerAxisID => node_id(bearer_axis),
                :BearerAxisInternodeIndex => bearer_position,
            ),
        )
        phytomer = Node(
            axis,
            NodeMTG(:/, :Phytomer, 1, 7),
            Dict{Symbol,Any}(:AxisInternodeIndex => 1),
        )
        leaf = Node(
            phytomer,
            NodeMTG(:/, :Leaf, 1, 8),
            Dict{Symbol,Any}(
                :OrganIndex => 1,
                :OrganState => :active,
                :EstimatedArea => demand,
            ),
        )
        return (; axis, leaf)
    end

    trunk_base = add_phytomer_internode!(trunk, 1, 1.0)
    trunk_tip = add_phytomer_internode!(trunk, 2, 1.0)
    branch = Node(
        trunk_tip.phytomer,
        NodeMTG(:+, :Axis, 2, 2),
        Dict{Symbol,Any}(
            :InitialPhysiologicalAge => 2,
            :BearerAxisID => node_id(trunk),
            :BearerAxisInternodeIndex => 2,
        ),
    )
    branch_organ = add_phytomer_internode!(branch, 1, 0.4)
    trunk_leaf = add_direct_leaf_axis!(
        trunk_base.phytomer,
        trunk,
        1,
        1.0,
        3,
    )
    branch_leaf = add_direct_leaf_axis!(
        branch_organ.phytomer,
        branch,
        1,
        4.0,
        3,
    )
    branch_compatible = add_phytomer_internode!(branch_leaf.axis, 2, 0.2)
    branch_compatible.internode[:EstimatedArea] = 2.0

    @test get(node_attributes(trunk_leaf.leaf), :PlacementAxisID, nothing) ===
          nothing
    @test get(
        node_attributes(branch_leaf.leaf),
        :PlacementInternodeID,
        nothing,
    ) === nothing
    @test AMAPSim.apply_pipe_model!(
        scene;
        demand_attribute=:EstimatedArea,
        woody_physiological_ages=(1, 2),
        area_coefficient=1.0,
    ) === scene
    @test trunk_base.internode[:PipeModelSupportedDemand] == 7.0
    @test trunk_tip.internode[:PipeModelSupportedDemand] == 6.0
    @test branch_organ.internode[:PipeModelSupportedDemand] == 6.0

    branch_leaf.leaf[:OrganState] = :abscised
    AMAPSim.apply_pipe_model!(
        scene;
        demand_attribute=:EstimatedArea,
        woody_physiological_ages=(1, 2),
        area_coefficient=1.0,
        include_inactive_demand=false,
        irreversible=false,
    )
    @test trunk_base.internode[:PipeModelSupportedDemand] == 3.0
    @test trunk_tip.internode[:PipeModelSupportedDemand] == 2.0
    @test branch_organ.internode[:PipeModelSupportedDemand] == 2.0

    branch_compatible.internode[:OrganState] = :abscised
    branch_compatible.internode[:EstimatedArea] = -2.0
    AMAPSim.apply_pipe_model!(
        scene;
        demand_attribute=:EstimatedArea,
        woody_physiological_ages=(1, 2),
        area_coefficient=1.0,
        include_inactive_demand=false,
        irreversible=false,
    )
    @test trunk_base.internode[:PipeModelSupportedDemand] == 1.0
    @test trunk_tip.internode[:PipeModelSupportedDemand] == 0.0
    @test branch_organ.internode[:PipeModelSupportedDemand] == 0.0
    inactive_widths = (
        trunk_base.internode[:Width],
        trunk_tip.internode[:Width],
        branch_organ.internode[:Width],
    )
    @test_throws DomainError AMAPSim.apply_pipe_model!(
        scene;
        demand_attribute=:EstimatedArea,
        woody_physiological_ages=(1, 2),
        area_coefficient=1.0,
        include_inactive_demand=true,
        irreversible=false,
    )
    @test inactive_widths == (
        trunk_base.internode[:Width],
        trunk_tip.internode[:Width],
        branch_organ.internode[:Width],
    )
    branch_compatible.internode[:OrganState] = :active
    branch_compatible.internode[:EstimatedArea] = 2.0

    branch_leaf.leaf[:OrganState] = :active
    widths_before = (
        trunk_base.internode[:Width],
        trunk_tip.internode[:Width],
        branch_organ.internode[:Width],
    )
    branch_leaf.leaf[:EstimatedArea] = -1.0
    @test_throws DomainError AMAPSim.apply_pipe_model!(
        scene;
        demand_attribute=:EstimatedArea,
        woody_physiological_ages=(1, 2),
        area_coefficient=1.0,
    )
    @test widths_before == (
        trunk_base.internode[:Width],
        trunk_tip.internode[:Width],
        branch_organ.internode[:Width],
    )

    branch_leaf.leaf[:EstimatedArea] = 4.0
    nested_leaf = add_direct_leaf_axis!(
        parent(branch_leaf.leaf),
        branch_leaf.axis,
        1,
        -2.0,
        4,
    )
    nested_leaf.leaf[:OrganState] = :abscised
    @test AMAPSim._pipe_model_axis_direct_product_demand(
        branch_leaf.axis,
        :EstimatedArea,
        1.0,
        true,
    ) == 6.0
    @test AMAPSim._pipe_model_axis_direct_product_demand(
        branch_leaf.axis,
        :EstimatedArea,
        0.5,
        true,
    ) == 3.0
    @test AMAPSim._pipe_model_axis_direct_product_demand(
        nested_leaf.axis,
        :EstimatedArea,
        1.0,
        false,
    ) == 0.0
    @test_throws DomainError AMAPSim._pipe_model_axis_direct_product_demand(
        nested_leaf.axis,
        :EstimatedArea,
        1.0,
        true,
    )
end
