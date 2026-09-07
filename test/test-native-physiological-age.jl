@testitem "Native axis and meristem ages have explicit scale-specific state" begin
    using MultiScaleTreeGraph

    category = AxisCategory(:short_shoot; initial_physiological_age=4)
    topology = build_initial_topology(axis_category=category)

    @test topology.axis[:AxisCategory] === :short_shoot
    @test topology.axis[:InitialPhysiologicalAge] == 4
    @test get(node_attributes(topology.axis), :PhysiologicalAge, nothing) === nothing
    @test topology.bud[:CurrentPhysiologicalAge] == 4
    @test get(node_attributes(topology.bud), :PhysiologicalAge, nothing) === nothing
    @test AMAPSim._validate_physiological_age_state(
        topology.scene;
        categories=(category,),
        allow_legacy=false,
    )

    AMAPSim._set_meristem_current_physiological_age!(topology.bud, 6)
    topology.growth_unit[:PhysiologicalAge] = 4
    topology.internode[:PhysiologicalAge] = 4
    @test topology.bud[:CurrentPhysiologicalAge] == 6
    @test get(node_attributes(topology.bud), :PhysiologicalAge, nothing) === nothing
    @test topology.axis[:AxisCategory] === :short_shoot
    @test topology.axis[:InitialPhysiologicalAge] == 4
    @test get(node_attributes(topology.axis), :PhysiologicalAge, nothing) === nothing
    @test topology.growth_unit[:PhysiologicalAge] == 4
    @test AMAPSim._validate_physiological_age_state(
        topology.scene;
        categories=(category,),
        allow_legacy=false,
    )

    mktempdir() do directory
        path = joinpath(directory, "native-category.mtg")
        write_plant(path, topology)
        restored = read_plant(path)
        restored_axis = only(
            node for node in traverse(restored, identity) if symbol(node) == :Axis
        )
        restored_bud = only(
            node for node in traverse(restored, identity) if symbol(node) == :Bud
        )
        restored_growth_unit = only(
            node for node in traverse(restored, identity)
            if symbol(node) == :GrowthUnit
        )
        restored_internode = only(
            node for node in traverse(restored, identity)
            if symbol(node) == :Internode
        )
        @test Symbol(restored_axis[:AxisCategory]) === :short_shoot
        @test restored_axis[:InitialPhysiologicalAge] == 4
        @test restored_bud[:CurrentPhysiologicalAge] == 6
        @test get(node_attributes(restored_axis), :PhysiologicalAge, nothing) === nothing
        @test get(node_attributes(restored_bud), :PhysiologicalAge, nothing) === nothing
        @test restored_growth_unit[:PhysiologicalAge] == 4
        @test restored_internode[:PhysiologicalAge] == 4
        @test AMAPSim._validate_physiological_age_state(
            restored;
            categories=(category,),
            allow_legacy=false,
        )
    end

    @test_throws ArgumentError build_initial_topology(
        axis_category=category,
        physiological_age=3,
    )
end

@testitem "Legacy physiological-age aliases remain readable but explicit" begin
    using MultiScaleTreeGraph

    topology = build_initial_topology(physiological_age=3)
    axis_attributes = node_attributes(topology.axis)
    bud_attributes = node_attributes(topology.bud)
    axis_attributes[:PhysiologicalAge] = 3
    bud_attributes[:PhysiologicalAge] = 3
    pop!(axis_attributes, :InitialPhysiologicalAge)
    pop!(bud_attributes, :CurrentPhysiologicalAge)

    @test AMAPSim._axis_initial_physiological_age(topology.axis) == 3
    @test AMAPSim._meristem_current_physiological_age(topology.bud) == 3
    @test AMAPSim._validate_physiological_age_state(topology.scene)
    @test_throws ArgumentError AMAPSim._axis_initial_physiological_age(
        topology.axis;
        allow_legacy=false,
    )
    @test_throws ArgumentError AMAPSim._meristem_current_physiological_age(
        topology.bud;
        allow_legacy=false,
    )

    axis_attributes[:InitialPhysiologicalAge] = 4
    @test_throws ArgumentError AMAPSim._axis_initial_physiological_age(topology.axis)
end
