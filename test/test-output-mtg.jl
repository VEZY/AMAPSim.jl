@testitem "High-level MTG plant output is atomic and round-trippable" begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    topology = build_initial_topology(internode_length=0.2, internode_width=0.02)
    mktempdir() do directory
        path = joinpath(directory, "plant.mtg")
        written = write_plant(path, topology)
        @test written == abspath(path)
        @test isfile(path)

        round_tripped = read_plant(path)
        @test topology_signature(round_tripped) == topology_signature(topology.scene)
        nodes = Dict(symbol(node) => node for node in traverse(round_tripped, identity))
        @test nodes[:Internode][:Length] == 0.2
        @test nodes[:Internode][:Width] == 0.02
        @test nodes[:Bud][:State] == "active"

        @test_throws ArgumentError write_plant(path, topology)
        @test write_plant(path, topology.scene; overwrite=true) == abspath(path)
        @test topology_signature(read_plant(path)) == topology_signature(topology.scene)
    end
end

@testitem "High-level plant output rejects unsupported or ambiguous formats" begin
    using AMAPSim.Modeling
    topology = build_initial_topology()
    mktempdir() do directory
        @test_throws ArgumentError write_plant(
            joinpath(directory, "plant.ops"),
            topology,
        )
        @test_throws ArgumentError write_plant(
            joinpath(directory, "plant"),
            topology,
        )
        explicit = joinpath(directory, "plant")
        @test write_plant(explicit, topology; format=:mtg) == abspath(explicit)
        @test topology_signature(read_plant(explicit; format="MTG")) ==
              topology_signature(topology.scene)
        @test_throws ArgumentError read_plant(joinpath(directory, "missing.mtg"))
    end
end

@testitem "High-level OPF output embeds centimetre geometry and round-trips" begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom

    topology = build_initial_topology(
        position=(1.0, 2.0, 3.0),
        internode_length=1.0,
        internode_width=0.2,
    )
    second_topology = add_initial_plant!(
        topology.scene;
        plant_index=2,
        position=(5.0, 0.0, 0.0),
        internode_length=0.5,
        internode_width=0.1,
    )
    @test_throws ArgumentError write_plant(tempname() * ".opf", topology)

    build_geometry!(topology; internode_sides=6, cap_ends=true)
    bounds_before = (
        PlantGeom.xmin(topology.internode),
        PlantGeom.xmax(topology.internode),
        PlantGeom.ymin(topology.internode),
        PlantGeom.ymax(topology.internode),
        PlantGeom.zmin(topology.internode),
        PlantGeom.zmax(topology.internode),
    )

    mktempdir() do directory
        path = joinpath(directory, "plant.opf")
        @test write_plant(path, topology) == abspath(path)
        @test isfile(path)
        @test occursin("<opf version=\"2.0\"", read(path, String))

        round_tripped = read_plant(path)
        @test topology_signature(round_tripped) == topology_signature(topology.scene)
        plants = filter(
            node -> symbol(node) == AMAPSIM_MTG_SYMBOLS.plant,
            traverse(round_tripped, identity),
        )
        @test sort(index.(plants)) == [1, 2]
        internode = MultiScaleTreeGraph.get_node(
            round_tripped,
            node_id(topology.internode),
        )
        @test internode[:Length] == 1.0
        @test internode[:Width] == 0.2
        @test PlantGeom.has_geometry(internode)
        second_internode = MultiScaleTreeGraph.get_node(
            round_tripped,
            node_id(second_topology.internode),
        )
        @test second_internode[:Length] == 0.5
        @test second_internode[:Width] == 0.1
        @test PlantGeom.has_geometry(second_internode)

        bounds_after = (
            PlantGeom.xmin(internode),
            PlantGeom.xmax(internode),
            PlantGeom.ymin(internode),
            PlantGeom.ymax(internode),
            PlantGeom.zmin(internode),
            PlantGeom.zmax(internode),
        )
        @test collect(bounds_after) ≈ collect(bounds_before) atol = 1.0e-12

        @test_throws ArgumentError write_plant(path, topology)
        explicit = joinpath(directory, "explicit")
        @test write_plant(explicit, topology; format=:OPF) == abspath(explicit)
        @test topology_signature(read_plant(explicit; format="opf")) ==
              topology_signature(topology.scene)
    end
end
