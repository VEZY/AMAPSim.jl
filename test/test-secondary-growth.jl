@testitem "Pipe-model secondary growth accumulates distal demand" begin
    using AMAPSim
    using MultiScaleTreeGraph

    scene = Node(NodeMTG(:/, :Scene, 1, 0), Dict{Symbol,Any}())
    plant = Node(scene, NodeMTG(:/, :Plant, 1, 1), Dict{Symbol,Any}())
    trunk = Node(
        plant,
        NodeMTG(:/, :Axis, 1, 2),
        Dict{Symbol,Any}(:PhysiologicalAge => 1),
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
            :PhysiologicalAge => 2,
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
            :PhysiologicalAge => 4,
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
            :PhysiologicalAge => 4,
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

    branch_leaf_organ[:EstimatedArea] = -1.0
    @test_throws DomainError AMAPSim.apply_pipe_model!(
        scene;
        demand_attribute=:EstimatedArea,
        woody_physiological_ages=(1, 2),
        area_coefficient=1.0,
    )
end
