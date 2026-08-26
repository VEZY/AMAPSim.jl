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
        :Phytomer,
        :Internode,
        :Bud,
    ]
    @test getfield.(signature, :scale) == [0, 1, 2, 3, 4, 5, 6, 7, 8, 8]
    @test getfield.(signature, :link) == [:/, :+, :/, :/, :/, :/, :/, :/, :/, :/]

    @test topology.plant[:Stage] == 4
    @test topology.plant[:X] == 1.0
    @test topology.axis[:InitialPhysiologicalAge] == 3
    @test get(node_attributes(topology.axis), :PhysiologicalAge, nothing) === nothing
    @test topology.scene[:SchemaVersion] == "0.3"
    @test topology.phytomer[:AxisPhytomerIndex] == 1
    @test topology.phytomer[:GrowthUnitPhytomerIndex] == 1
    @test topology.phytomer[:CyclePhytomerIndex] == 1
    @test topology.phytomer[:ZonePhytomerIndex] == 1
    @test topology.phytomer[:LegacyAxisTestIndex] == 1
    @test topology.phytomer[:LegacyGrowthUnitTestIndex] == 1
    @test topology.phytomer[:LegacyCycleTestIndex] == 1
    @test topology.phytomer[:LegacyZoneTestIndex] == 1
    @test topology.axis[:DevelopmentSiteCount] == topology.axis[:PhytomerCount] == 1
    @test topology.growth_unit[:DevelopmentSiteCount] ==
          topology.growth_unit[:PhytomerCount] == 1
    @test topology.growth_cycle[:DevelopmentSiteCount] ==
          topology.growth_cycle[:PhytomerCount] == 1
    @test topology.zone[:DevelopmentSiteCount] == topology.zone[:PhytomerCount] == 1
    @test topology.internode[:Length] == 0.12
    @test topology.internode[:Width] == 0.01
    @test topology.bud[:State] == "active"
    @test topology.bud[:CurrentPhysiologicalAge] == 3
    @test get(node_attributes(topology.bud), :PhysiologicalAge, nothing) === nothing
    @test parent(topology.axis) === topology.plant
    @test parent(topology.internode) === topology.phytomer
    @test parent(topology.bud) === topology.phytomer
    @test !any(node -> symbol(node) == :TestSite, traverse(topology.scene, identity))
end

@testitem "Canonical Phytomers accept exactly one declared botanical product" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    function topology_with_product(organ_symbol)
        topology = build_initial_topology()
        symbol!(topology.internode, organ_symbol)
        return topology
    end

    for organ_symbol in (:Internode, :Leaf, :Flower)
        topology = topology_with_product(organ_symbol)
        @test AMAPSim._validate_canonical_mtg(
            topology.scene;
            context="test $organ_symbol product",
        ) === topology.scene
        @test symbol(topology.internode) == organ_symbol
        @test parent(topology.internode) === topology.phytomer
        @test scale(topology.internode) == AMAPSIM_MTG_SCALES.organ
        @test link(topology.internode) == :/
        @test index(topology.internode) == 1
        @test topology.internode[:OrganIndex] == 1
    end

    native_leaf = topology_with_product(:Leaf)
    @test !haskey(node_attributes(native_leaf.internode), :WhorlSlot)
    @test AMAPSim._validate_canonical_mtg(
        native_leaf.scene;
        context="native Leaf product",
    ) === native_leaf.scene

    native_leaf.internode[:WhorlSlot] = 2
    native_leaf.internode[:OrganKind] = :leaf
    native_leaf.internode[:OrganState] = :active
    native_leaf.internode[:GeometryPrototype] = :Lamina
    @test AMAPSim._validate_canonical_mtg(
        native_leaf.scene;
        context="native Leaf with independent metadata",
    ) === native_leaf.scene
    @test index(native_leaf.internode) == 1
    @test native_leaf.internode[:OrganIndex] == 1
    @test native_leaf.internode[:WhorlSlot] == 2

    for (name, invalid_value) in (
        :OrganKind => :wood,
        :OrganState => "active",
        :GeometryPrototype => "Lamina",
    )
        previous_value = native_leaf.internode[name]
        native_leaf.internode[name] = invalid_value
        @test_throws ArgumentError AMAPSim._validate_canonical_mtg(
            native_leaf.scene;
            context="native Leaf with invalid $name",
        )
        native_leaf.internode[name] = previous_value
    end

    legacy = build_initial_topology()
    @test AMAPSim._validate_import_phytomer_structure(
        legacy.phytomer,
        "legacy import",
    ) === legacy.internode
    symbol!(legacy.internode, :Leaf)
    @test_throws ArgumentError AMAPSim._validate_import_phytomer_structure(
        legacy.phytomer,
        "legacy import",
    )

    missing = topology_with_product(:Flower)
    prune!(missing.internode)
    @test_throws ArgumentError AMAPSim._validate_canonical_mtg(
        missing.scene;
        context="missing direct product",
    )

    duplicate = topology_with_product(:Internode)
    AMAPSim._amapsim_node(
        duplicate.phytomer,
        :/,
        :Leaf,
        1,
        AMAPSIM_MTG_SCALES.organ;
        attributes=(OrganIndex=1, RuntimeScaffold=false),
    )
    @test_throws ArgumentError AMAPSim._validate_canonical_mtg(
        duplicate.scene;
        context="two direct products",
    )

    wrong_scale = topology_with_product(:Flower)
    scale!(wrong_scale.internode, AMAPSIM_MTG_SCALES.phytomer)
    @test_throws ArgumentError AMAPSim._validate_canonical_mtg(
        wrong_scale.scene;
        context="wrong product scale",
    )

    wrong_link = topology_with_product(:Flower)
    link!(wrong_link.internode, :+)
    @test_throws ArgumentError AMAPSim._validate_canonical_mtg(
        wrong_link.scene;
        context="wrong product link",
    )

    wrong_index = topology_with_product(:Flower)
    index!(wrong_index.internode, 2)
    @test_throws ArgumentError AMAPSim._validate_canonical_mtg(
        wrong_index.scene;
        context="wrong product MTG index",
    )

    wrong_organ_index = topology_with_product(:Flower)
    wrong_organ_index.internode[:OrganIndex] = 2
    @test_throws ArgumentError AMAPSim._validate_canonical_mtg(
        wrong_organ_index.scene;
        context="wrong product OrganIndex",
    )

    scaffold = topology_with_product(:Flower)
    scaffold.internode[:RuntimeScaffold] = true
    @test_throws ArgumentError AMAPSim._validate_canonical_mtg(
        scaffold.scene;
        context="runtime scaffold product",
    )

    malformed_scaffold = topology_with_product(:Flower)
    malformed_scaffold.internode[:RuntimeScaffold] = "false"
    @test_throws ArgumentError AMAPSim._validate_canonical_mtg(
        malformed_scaffold.scene;
        context="malformed runtime scaffold product",
    )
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
        @test round_tripped[:SchemaVersion] == "0.3"
        @test round_trip_nodes[:Axis][:InitialPhysiologicalAge] == 1
        @test get(node_attributes(round_trip_nodes[:Axis]), :PhysiologicalAge, nothing) === nothing
        @test round_trip_nodes[:Phytomer][:AxisPhytomerIndex] == 1
        @test round_trip_nodes[:Phytomer][:LegacyAxisTestIndex] == 1
        @test round_trip_nodes[:Internode][:Length] == 0.2
        @test parent(round_trip_nodes[:Internode]) === round_trip_nodes[:Phytomer]
        @test parent(round_trip_nodes[:Bud]) === round_trip_nodes[:Phytomer]
        @test !haskey(round_trip_nodes, :TestSite)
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
    using MultiScaleTreeGraph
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
    @test topology.axis[:InitialPhysiologicalAge] == 3
    @test get(node_attributes(topology.axis), :PhysiologicalAge, nothing) === nothing
    @test topology.bud[:CurrentPhysiologicalAge] == 3
    @test topology.internode[:Length] == 0.25
    @test topology.internode[:Width] == 0.04
    @test topology.internode[:RuntimeScaffold] === true
    @test topology.phytomer === nothing
    @test parent(topology.internode) === topology.zone
    @test parent(topology.bud) === topology.zone
    @test topology.axis[:DevelopmentSiteCount] == topology.axis[:PhytomerCount] == 0
    @test topology.growth_unit[:DevelopmentSiteCount] ==
          topology.growth_unit[:PhytomerCount] == 0
    @test topology.growth_cycle[:DevelopmentSiteCount] ==
          topology.growth_cycle[:PhytomerCount] == 0
    @test topology.zone[:DevelopmentSiteCount] == topology.zone[:PhytomerCount] == 0
    @test !any(
        node -> symbol(node) in (:Phytomer, :TestSite),
        traverse(topology.scene, identity),
    )

    second = add_initial_plant!(
        topology.scene,
        parameters;
        plant_index=2,
        physiological_age=4,
    )
    @test second.axis[:InitialPhysiologicalAge] == 4
    @test get(node_attributes(second.axis), :PhysiologicalAge, nothing) === nothing
    @test second.bud[:CurrentPhysiologicalAge] == 4
    @test second.internode[:Length] == 0.25
    @test second.internode[:RuntimeScaffold] === true
    @test second.phytomer === nothing
    @test parent(second.internode) === second.zone
    @test parent(second.bud) === second.zone
    @test count(
        node -> symbol(node) == :Internode &&
                get(node_attributes(node), :RuntimeScaffold, false) === true,
        traverse(topology.scene, identity),
    ) == 2
    @test !any(
        node -> symbol(node) in (:Phytomer, :TestSite),
        traverse(topology.scene, identity),
    )
end
