@testitem "High-level MTG plant output is atomic and round-trippable" begin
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
    topology = build_initial_topology()
    mktempdir() do directory
        @test_throws ArgumentError write_plant(
            joinpath(directory, "plant.opf"),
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
