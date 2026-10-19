@testitem "Snapshot tables flatten deterministic multi-plant MTG rows" begin
    using AMAPSim.Modeling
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
    schema = Tables.schema(rows)
    @test isnothing(schema)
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

    all_rows = snapshot_table(first_topology.scene)
    all_schema = Tables.schema(all_rows)
    @test isnothing(all_schema)
    @test :attr_CustomMeasurement in propertynames(first(all_rows))
    all_first_internode = only(filter(all_rows) do row
        row.node_id == node_id(first_topology.internode)
    end)
    all_second_internode = only(filter(all_rows) do row
        row.node_id == node_id(second_topology.internode)
    end)
    @test all_first_internode.attr_CustomMeasurement == 12.5
    @test all_second_internode.attr_CustomMeasurement === nothing
end

@testitem "Plant summaries report fixed structural and state metrics" begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph: node_id, prune!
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
    @test getfield.(rows, :legacy_mtg_axis_count) == [0, 0]
    @test getfield.(rows, :developed_growth_unit_count) == [0, 0]
    @test getfield.(rows, :zone_count) == [1, 1]
    @test getfield.(rows, :developed_zone_count) == [0, 0]
    @test getfield.(rows, :phytomer_count) == [1, 1]
    @test getfield.(rows, :developed_phytomer_count) == [0, 0]
    @test getfield.(rows, :test_site_count) == [0, 0]
    @test getfield.(rows, :developed_test_site_count) == [0, 0]
    @test getfield.(rows, :internode_count) == [1, 1]
    @test getfield.(rows, :developed_internode_count) == [0, 0]
    @test getfield.(rows, :leaf_count) == [0, 0]
    @test getfield.(rows, :active_leaf_count) == [0, 0]
    @test getfield.(rows, :inactive_leaf_count) == [0, 0]
    @test getfield.(rows, :bud_count) == [1, 1]
    @test getfield.(rows, :dead_axis_count) == [1, 0]
    @test getfield.(rows, :active_axis_count) == [0, 1]
    @test getfield.(rows, :other_axis_state_count) == [0, 0]
    @test getfield.(rows, :total_internode_length) == [1.25, 0.75]

    first_topology.growth_unit[:PhysiologicalAge] = 1.0
    for scope in (
        first_topology.axis,
        first_topology.growth_unit,
        first_topology.growth_cycle,
        first_topology.zone,
    )
        scope[:DevelopmentSiteCount] = 3
    end
    visible = only(summary_table(first_topology))
    @test visible.legacy_mtg_axis_count == 1
    @test visible.legacy_mtg_dead_axis_count == 1
    @test visible.legacy_mtg_developed_growth_unit_count == 1
    @test visible.legacy_mtg_developed_zone_count == 1
    @test visible.phytomer_count == 1
    @test visible.developed_phytomer_count == 1
    @test visible.test_site_count == 0
    @test visible.legacy_mtg_element_count == 1

    test_only_topology = build_initial_topology()
    test_only_topology.growth_unit[:PhysiologicalAge] = 1.0
    prune!(test_only_topology.internode)
    test_only = only(summary_table(test_only_topology))
    @test test_only.developed_internode_count == 0
    @test test_only.phytomer_count == 1
    @test test_only.developed_phytomer_count == 1
    @test test_only.legacy_mtg_axis_count == 0
    @test test_only.legacy_mtg_element_count == 0

    failed_only_topology = build_initial_topology(runtime_scaffold=true)
    failed_only_topology.growth_unit[:PhysiologicalAge] = 1.0
    for scope in (
        failed_only_topology.axis,
        failed_only_topology.growth_unit,
        failed_only_topology.growth_cycle,
        failed_only_topology.zone,
    )
        scope[:DevelopmentSiteCount] = 2
    end
    failed_only = only(summary_table(failed_only_topology))
    @test failed_only.phytomer_count == 0
    @test failed_only.test_site_count == 0
    @test failed_only.total_internode_length == 0.0
    @test failed_only.legacy_mtg_axis_count == 0
    @test failed_only.legacy_mtg_element_count == 0

    second_topology.axis[:Nature] = 2
    second_topology.growth_unit[:PhysiologicalAge] = 1.0
    filtered = only(summary_table(second_topology))
    @test filtered.axis_count == 1
    @test filtered.developed_growth_unit_count == 1
    @test filtered.developed_zone_count == 1
    @test filtered.phytomer_count == 1
    @test filtered.developed_phytomer_count == 1
    @test filtered.developed_internode_count == 1
    @test filtered.legacy_mtg_axis_count == 0
    @test filtered.legacy_mtg_active_axis_count == 0
    @test filtered.legacy_mtg_developed_growth_unit_count == 0
    @test filtered.legacy_mtg_developed_zone_count == 0
    @test filtered.legacy_mtg_element_count == 0

    containing = summary_table(second_topology.internode)
    @test length(containing) == 1
    @test only(containing).plant_id == node_id(second_topology.plant)

    second_topology.internode[:Length] = NaN
    @test_throws ArgumentError summary_table(second_topology)
end

@testitem "Legacy MTG candidates exclude empty own growth units and zones" begin
    using AMAPSim.Modeling

    topology = build_initial_topology()
    topology.growth_unit[:PhysiologicalAge] = 1
    topology.zone[:DevelopmentSiteCount] = 5
    scales = AMAPSim.AMAPSIM_MTG_SCALES
    AMAPSim._amapsim_node(
        topology.growth_cycle, :+, :Zone, 2, scales.zone;
        attributes=(DevelopmentSiteCount=7,),
    )
    empty_gu = AMAPSim._amapsim_node(
        topology.annual_shoot, :+, :GrowthUnit, 2, scales.growth_unit;
        attributes=(PhysiologicalAge=2, DevelopmentSiteCount=9,),
    )
    empty_cycle = AMAPSim._amapsim_node(
        empty_gu, :/, :GrowthCycle, 1, scales.growth_cycle;
        attributes=(DevelopmentSiteCount=9,),
    )
    AMAPSim._amapsim_node(
        empty_cycle, :/, :Zone, 1, scales.zone;
        attributes=(DevelopmentSiteCount=9,),
    )
    summary = only(summary_table(topology))
    @test summary.developed_growth_unit_count == 2
    @test summary.developed_zone_count == 3
    @test summary.legacy_mtg_axis_count == 1
    @test summary.legacy_mtg_developed_growth_unit_count == 1
    @test summary.legacy_mtg_developed_zone_count == 1
    @test summary.legacy_mtg_element_count == 1
end

@testitem "Snapshot geometry inclusion is explicit" begin
    using AMAPSim.Modeling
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

@testitem "Geometry tables expose deterministic coordinates without objects" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph: node_id
    using Tables

    first_topology = build_initial_topology(
        plant_index=1,
        position=(1.0, 2.0, 3.0),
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

    @test_throws ArgumentError geometry_table(first_topology.scene)
    missing_rows = geometry_table(
        first_topology.scene;
        require_geometry=false,
    )
    @test length(missing_rows) == 2
    @test all(ismissing, getfield.(missing_rows, :base_x))
    @test all(ismissing, getfield.(missing_rows, :geometric_length))

    build_geometry!(first_topology)
    rows = geometry_table(first_topology.scene)
    @test Tables.istable(rows)
    @test getfield.(rows, :internode_id) ==
          sort([node_id(first_topology.internode), node_id(second_topology.internode)])
    @test propertynames(first(rows)) == (
        :plant_id,
        :plant_index,
        :axis_id,
        :axis_index,
        :organ_id,
        :organ_symbol,
        :organ_index,
        :internode_id,
        :axis_internode_index,
        :bearer_axis_internode_index,
        :organ_kind,
        :model_length,
        :top_width,
        :base_width,
        :base_x,
        :base_y,
        :base_z,
        :tip_x,
        :tip_y,
        :tip_z,
        :direction_x,
        :direction_y,
        :direction_z,
        :geometric_length,
    )

    first_row = only(filter(row -> row.plant_index == 1, rows))
    @test first_row.plant_id == node_id(first_topology.plant)
    @test first_row.axis_id == node_id(first_topology.axis)
    @test first_row.organ_id == node_id(first_topology.internode)
    @test first_row.organ_symbol == :Internode
    @test first_row.organ_index == 1
    @test first_row.internode_id == node_id(first_topology.internode)
    @test first_row.axis_internode_index == 1
    @test first_row.bearer_axis_internode_index === nothing
    @test first_row.model_length == 1.0
    @test first_row.top_width == 0.2
    @test first_row.base_width == 0.2
    @test [first_row.base_x, first_row.base_y, first_row.base_z] ≈
          [1.0, 2.0, 3.0]
    @test [first_row.tip_x, first_row.tip_y, first_row.tip_z] ≈
          [1.0, 2.0, 4.0]
    @test [first_row.direction_x, first_row.direction_y, first_row.direction_z] ≈
          [0.0, 0.0, 1.0]
    @test first_row.geometric_length ≈ 1.0

    containing = geometry_table(second_topology.internode)
    @test length(containing) == 1
    @test only(containing).plant_index == 2

    zero = build_initial_topology(internode_length=0.0, internode_width=0.1)
    build_geometry!(zero)
    zero_row = only(geometry_table(zero))
    @test zero_row.geometric_length == 0.0
    @test ismissing(zero_row.direction_x)
    @test ismissing(zero_row.direction_y)
    @test ismissing(zero_row.direction_z)

    first_topology.internode[:Width] = -0.1
    @test_throws DomainError geometry_table(first_topology)
    first_topology.internode[:Width] = 0.2

    leaf_geometry = first_topology.internode[:geometry]
    leaf_axis = AMAPSim._amapsim_node(
        first_topology.phytomer,
        :+,
        :Axis,
        2,
        AMAPSIM_MTG_SCALES.axis;
        attributes=(
            Nature=0,
            InitialPhysiologicalAge=4,
            BearerAxisID=node_id(first_topology.axis),
            BearerAxisPhytomerIndex=first_topology.phytomer[:AxisPhytomerIndex],
            BearerAxisInternodeIndex=1,
            BearerInternodeID=node_id(first_topology.internode),
            BearerPhytomerID=node_id(first_topology.phytomer),
        ),
    )
    leaf_phytomer = AMAPSim._amapsim_node(
        leaf_axis,
        :/,
        :Phytomer,
        1,
        AMAPSIM_MTG_SCALES.phytomer;
        attributes=(
            AxisPhytomerIndex=1,
            AxisInternodeIndex=1,
        ),
    )
    native_leaf = AMAPSim._amapsim_node(
        leaf_phytomer,
        :/,
        :Leaf,
        1,
        AMAPSIM_MTG_SCALES.organ;
        attributes=(
            OrganIndex=1,
            WhorlSlot=1,
            PhysiologicalAge=4.0,
            BirthTime=0.0,
            Lifespan=10.0,
            OrganState=:active,
            Length=1.0,
            Width=0.2,
            Thickness=0.01,
            geometry=leaf_geometry,
        ),
    )
    native_rows = geometry_table(first_topology.scene)
    @test length(native_rows) == 3
    leaf_row = only(filter(row -> row.organ_symbol == :Leaf, native_rows))
    @test leaf_row.organ_id == node_id(native_leaf)
    @test leaf_row.organ_index == 1
    @test leaf_row.internode_id === nothing
    @test :placement_axis_id ∉ propertynames(leaf_row)
    @test :placement_internode_id ∉ propertynames(leaf_row)
    @test leaf_row.axis_id == node_id(leaf_axis)
    @test leaf_row.axis_internode_index === nothing
    @test leaf_row.bearer_axis_internode_index == 1
    @test leaf_row.organ_kind == :leaf
    @test leaf_row.geometric_length ≈ 1.0

    lateral_axis = AMAPSim._amapsim_node(
        first_topology.phytomer,
        :+,
        :Axis,
        3,
        AMAPSIM_MTG_SCALES.axis;
        attributes=(
            Nature=0,
            InitialPhysiologicalAge=2,
            BearerAxisID=node_id(first_topology.axis),
            BearerAxisInternodeIndex=1,
        ),
    )
    lateral_phytomer = AMAPSim._amapsim_node(
        lateral_axis,
        :/,
        :Phytomer,
        1,
        AMAPSIM_MTG_SCALES.phytomer;
        attributes=(
            AxisPhytomerIndex=2,
            AxisInternodeIndex=2,
        ),
    )
    lateral_internode = AMAPSim._amapsim_node(
        lateral_phytomer,
        :/,
        :Internode,
        1,
        AMAPSIM_MTG_SCALES.organ;
        attributes=(
            OrganIndex=1,
            AxisInternodeIndex=2,
            Length=1.0,
            Width=0.2,
            Thickness=0.01,
            geometry=leaf_geometry,
        ),
    )
    lateral_row = only(filter(
        row -> row.organ_id == node_id(lateral_internode),
        geometry_table(first_topology.scene),
    ))
    @test lateral_row.axis_internode_index == 2
    @test lateral_row.bearer_axis_internode_index == 1
end
