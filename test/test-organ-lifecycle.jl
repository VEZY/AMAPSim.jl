@testitem "Organ lifespans produce explicit, validated lifecycle states" begin
    targets = [
        Dict{Symbol,Any}(:BirthTime => 1.0),
        Dict{Symbol,Any}(:BirthTime => 2.0),
    ]
    lifespan_rule = AMAPSim.AttributeDistribution(:Lifespan, [2.0])
    AMAPSim.realize_attributes!(
        targets,
        [lifespan_rule];
        seed=41,
        stream=:lifespans,
    )

    AMAPSim.update_organ_states!(targets, 0.0)
    @test getindex.(targets, :OrganState) == [:not_emerged, :not_emerged]
    @test !any(AMAPSim.organ_is_active, targets)

    AMAPSim.update_organ_states!(targets, 2.0)
    @test getindex.(targets, :OrganState) == [:active, :active]
    @test all(AMAPSim.organ_is_active, targets)

    AMAPSim.update_organ_states!(targets, 3.0)
    @test getindex.(targets, :OrganState) == [:abscised, :active]
    @test AMAPSim.organ_is_active(targets[1]) === false
    @test AMAPSim.organ_is_active(targets[2]) === true
    @test AMAPSim.organ_is_active(Dict{Symbol,Any}()) === true

    invalid = [
        Dict{Symbol,Any}(
            :BirthTime => 0.0,
            :Lifespan => 1.0,
            :OrganState => :unchanged,
        ),
        Dict{Symbol,Any}(
            :BirthTime => 0.0,
            :Lifespan => -1.0,
            :OrganState => :unchanged,
        ),
    ]
    @test_throws DomainError AMAPSim.update_organ_states!(invalid, 2.0)
    @test getindex.(invalid, :OrganState) == [:unchanged, :unchanged]
    @test_throws ArgumentError AMAPSim.update_organ_states!(
        [Dict{Symbol,Any}(:BirthTime => 0.0)],
        1.0,
    )
    @test_throws ArgumentError AMAPSim.update_organ_states!(
        targets,
        1.0;
        active_state=:same,
        expired_state=:same,
    )
end

@testitem "Geometry excludes abscised organs while snapshots preserve them" setup=[
    BotanicalArchitectureFixtures,
] begin
    using MultiScaleTreeGraph

    topology = build_initial_topology(
        internode_length=2.0,
        internode_width=0.4,
    )
    topology.axis[:BirthTime] = 0.0
    topology.axis[:Lifespan] = 1.0

    AMAPSim.update_organ_states!([topology.axis], 0.5)
    build_geometry!(topology)
    @test haskey(node_attributes(topology.internode), :geometry)
    @test length(geometry_table(topology)) == 1

    AMAPSim.update_organ_states!([topology.axis], 1.0)
    @test topology.axis[:OrganState] == :abscised
    build_geometry!(topology)
    @test !haskey(node_attributes(topology.internode), :geometry)
    @test isempty(geometry_table(topology))

    retained = geometry_table(
        topology;
        include_inactive=true,
        require_geometry=false,
    )
    @test length(retained) == 1
    @test ismissing(only(retained).base_x)
    axis_row = only(filter(
        row -> row.node_id == node_id(topology.axis),
        snapshot_table(topology),
    ))
    @test axis_row.attr_OrganState == :abscised

    AMAPSim.update_organ_states!([topology.axis], 0.5)
    build_geometry!(topology)
    @test haskey(node_attributes(topology.internode), :geometry)
    @test length(geometry_table(topology)) == 1
end
