@testitem "Snapshot tables flatten deterministic multi-plant MTG rows" begin
    using MultiScaleTreeGraph
    using Tables

    first_topology = build_initial_topology(
        plant_index=1,
        internode_length=1.0,
        internode_width=0.2,
    )
    second_topology = add_initial_plant!(
        first_topology.scene;
        plant_index=2,
        position=(2.0, 0.0, 0.0),
        internode_length=0.5,
        internode_width=0.1,
    )
    first_topology.internode[:CustomMeasurement] = 12.5

    rows = snapshot_table(
        first_topology.scene;
        attributes=(:State, :Length, :CustomMeasurement),
    )
    @test Tables.istable(rows)
    @test getfield.(rows, :node_id) ==
          sort!(node_id.(traverse(first_topology.scene, identity)))
    @test propertynames(first(rows)) == (
        :plant_id,
        :plant_index,
        :node_id,
        :parent_id,
        :link,
        :symbol,
        :index,
        :scale,
        :attr_State,
        :attr_Length,
        :attr_CustomMeasurement,
    )

    scene_row = only(filter(row -> row.symbol == :Scene, rows))
    @test scene_row.plant_id === nothing
    @test scene_row.parent_id === nothing
    first_internode_row = only(filter(rows) do row
        row.node_id == node_id(first_topology.internode)
    end)
    second_internode_row = only(filter(rows) do row
        row.node_id == node_id(second_topology.internode)
    end)
    @test first_internode_row.plant_id == node_id(first_topology.plant)
    @test first_internode_row.plant_index == 1
    @test first_internode_row.attr_Length == 1.0
    @test first_internode_row.attr_CustomMeasurement == 12.5
    @test second_internode_row.plant_id == node_id(second_topology.plant)
    @test second_internode_row.plant_index == 2
    @test second_internode_row.attr_CustomMeasurement === nothing
end

@testitem "Plant summaries report fixed structural and state metrics" begin
    using MultiScaleTreeGraph: node_id
    using Tables

    first_topology = build_initial_topology(
        plant_index=1,
        stage=4,
        internode_length=1.25,
        internode_width=0.2,
    )
    second_topology = add_initial_plant!(
        first_topology.scene;
        plant_index=2,
        stage=7,
        internode_length=0.75,
        internode_width=0.1,
    )
    first_topology.axis[:State] = "dead"

    rows = summary_table(first_topology.scene)
    @test Tables.istable(rows)
    @test getfield.(rows, :plant_index) == [1, 2]
    @test getfield.(rows, :stage) == [4, 7]
    @test getfield.(rows, :axis_count) == [1, 1]
    @test getfield.(rows, :internode_count) == [1, 1]
    @test getfield.(rows, :bud_count) == [1, 1]
    @test getfield.(rows, :dead_axis_count) == [1, 0]
    @test getfield.(rows, :active_axis_count) == [0, 1]
    @test getfield.(rows, :other_axis_state_count) == [0, 0]
    @test getfield.(rows, :total_internode_length) == [1.25, 0.75]

    containing = summary_table(second_topology.internode)
    @test length(containing) == 1
    @test only(containing).plant_id == node_id(second_topology.plant)

    second_topology.internode[:Length] = NaN
    @test_throws ArgumentError summary_table(second_topology)
end

@testitem "Snapshot geometry inclusion is explicit" begin
    using MultiScaleTreeGraph: node_id
    using PlantGeom

    topology = build_initial_topology(
        internode_length=1.0,
        internode_width=0.2,
    )
    build_geometry!(topology)

    ordinary = snapshot_table(topology)
    @test :attr_geometry ∉ propertynames(first(ordinary))

    with_geometry = snapshot_table(topology; include_geometry=true)
    @test :attr_geometry in propertynames(first(with_geometry))
    internode_row = only(filter(
        row -> row.node_id == node_id(topology.internode),
        with_geometry,
    ))
    @test internode_row.attr_geometry isa PlantGeom.ExtrudedTubeGeometry

    selected = snapshot_table(topology; attributes=:Length)
    @test propertynames(first(selected))[end] == :attr_Length
end
