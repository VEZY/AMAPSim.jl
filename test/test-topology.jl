@testitem "Initial AMAPSim topology fixes symbols, scales, links, and IDs" begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    topology = build_initial_topology(
        plant_index=2,
        stage=4,
        physiological_age=3,
        position=(1, 2.5, -3),
        internode_length=0.12,
        internode_width=0.01,
    )

    signature = topology_signature(topology.scene)
    @test getfield.(signature, :id) == collect(1:10)
    @test getfield.(signature, :symbol) == [
        :Scene,
        :Plant,
        :Axis,
        :AnnualShoot,
        :GrowthUnit,
        :GrowthCycle,
        :Zone,
        :TestSite,
        :Internode,
        :Bud,
    ]
    @test getfield.(signature, :scale) == [0, 1, 2, 3, 4, 5, 6, 7, 8, 8]
    @test getfield.(signature, :link) == [:/, :+, :/, :/, :/, :/, :/, :/, :/, :/]

    @test topology.plant[:Stage] == 4
    @test topology.plant[:X] == 1.0
    @test topology.axis[:PhysiologicalAge] == 3
    @test topology.axis[:InitialPhysiologicalAge] == 3
    @test topology.test_site[:RealizedInternode] === true
    @test topology.internode[:Length] == 0.12
    @test topology.internode[:Width] == 0.01
    @test topology.bud[:State] == "active"
    @test topology.bud[:CurrentPhysiologicalAge] == 3
    @test topology.bud[:PhysiologicalAge] == 3
    @test parent(topology.axis) === topology.plant
    @test parent(topology.internode) === topology.test_site
    @test parent(topology.bud) === topology.test_site
end

@testitem "Several initial plants share one scene and monotonic IDs" begin
    using AMAPSim.Modeling
    first_plant = build_initial_topology(plant_index=1)
    second_plant = add_initial_plant!(
        first_plant.scene;
        plant_index=2,
        position=(1.0, 0.0, 0.0),
    )

    signature = topology_signature(first_plant.scene)
    @test length(signature) == 19
    @test getfield.(signature, :id) == collect(1:19)
    @test second_plant.scene === first_plant.scene
    @test second_plant.plant[:X] == 1.0
    @test_throws ArgumentError add_initial_plant!(first_plant.scene; plant_index=2)
end

@testitem "Initial AMAPSim topology round-trips through MTG" begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    topology = build_initial_topology(internode_length=0.2, internode_width=0.02)
    mktemp() do path, io
        close(io)
        write_mtg(path, topology.scene)
        round_tripped = read_mtg(path)

        @test topology_signature(round_tripped) == topology_signature(topology.scene)
        round_trip_nodes = Dict(
            symbol(node) => node for node in traverse(round_tripped, identity)
        )
        @test round_trip_nodes[:Plant][:Stage] == 0
    @test round_trip_nodes[:Axis][:PhysiologicalAge] == 1
    @test round_trip_nodes[:Axis][:InitialPhysiologicalAge] == 1
        @test round_trip_nodes[:TestSite][:RealizedInternode] === true
        @test round_trip_nodes[:Internode][:Length] == 0.2
    @test round_trip_nodes[:Bud][:State] == "active"
    @test round_trip_nodes[:Bud][:CurrentPhysiologicalAge] == 1
    end
end

@testitem "Initial AMAPSim topology rejects invalid construction inputs" begin
    using AMAPSim.Modeling
    @test_throws DomainError build_initial_topology(plant_index=0)
    @test_throws DomainError build_initial_topology(stage=-1)
    @test_throws DomainError build_initial_topology(physiological_age=0)
    @test_throws ArgumentError build_initial_topology(position=(0, 1))
    @test_throws ArgumentError build_initial_topology(position=(0, 1, Inf))
    @test_throws DomainError build_initial_topology(internode_length=-0.1)
    @test_throws ArgumentError build_initial_topology(internode_width=NaN)
end


@testitem "Parameter-aware topology construction uses initialization values" begin
    using AMAPSim.Modeling
    initialization = PlantInitialization(10, 3, 0.2, 0.25, 0, 0.04)
    source = ParameterSource("", "", :programmatic, 2, "Synthetic")
    axis = AxisParameters(
        ParameterGroup((;)),
        ParameterGroup((;)),
        ParameterGroup((;)),
        ParameterGroup((;)),
    )
    parameters = AMAPSimParameters(
        source,
        initialization,
        axis,
        LateralProductionParameters[],
        LegacyParameterIndex(Dict{Int,AMAPSim.AbstractAMAPParameter}()),
    )

    topology = build_initial_topology(parameters)
    @test topology.axis[:PhysiologicalAge] == 3
    @test topology.axis[:InitialPhysiologicalAge] == 3
    @test topology.bud[:CurrentPhysiologicalAge] == 3
    @test topology.internode[:Length] == 0.25
    @test topology.internode[:Width] == 0.04
    @test topology.internode[:RuntimeScaffold] === true

    second = add_initial_plant!(
        topology.scene,
        parameters;
        plant_index=2,
        physiological_age=4,
    )
    @test second.axis[:PhysiologicalAge] == 4
    @test second.axis[:InitialPhysiologicalAge] == 4
    @test second.bud[:CurrentPhysiologicalAge] == 4
    @test second.internode[:Length] == 0.25
    @test second.internode[:RuntimeScaffold] === true
end
