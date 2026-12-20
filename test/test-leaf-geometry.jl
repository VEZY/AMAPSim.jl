@testitem "Direct developmental Leaves own geometry without Nature inference" setup=[
    BotanicalArchitectureFixtures,
] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom
    using PlantSimEngine
    using Random: Xoshiro

    parameters = BotanicalArchitectureFixtures.parameters(
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
    )
    parameters = BotanicalArchitectureFixtures.with_organ_symbol(
        parameters,
        :Leaf,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=0.5,
        parameters,
        seed=61,
    )
    run!(model; outputs=:none)
    run!(model; outputs=:none)
    leaf_object = only(model_objects(model; scale=:Leaf))
    leaf = source_node(model, leaf_object)
    leaf_status = model_status(model, leaf)
    @test !haskey(node_attributes(leaf), :plantsimengine_status)
    leaf_axis = AMAPSim._ancestor_with_symbol(leaf, :Axis)
    @test leaf_axis[:Nature] == 0
    @test get(node_attributes(leaf), :PlacementAxisID, nothing) === nothing
    @test get(node_attributes(leaf), :PlacementInternodeID, nothing) === nothing

    leaf_ref_mesh = PlantGeom.lamina_refmesh(
        "direct developmental leaf";
        length=1.0,
        max_width=1.0,
        n_long=8,
        n_half=2,
    )
    leaf_prototype = PlantGeom.RefMeshPrototype(
        leaf_ref_mesh;
        normalize=true,
        warn=false,
        length_axis=:x,
    )
    custom_payload = Ref(:retained_by_geometry_view)
    leaf[:CustomGeometryAttribute] = custom_payload
    leaf[:geometry] = :stale_geometry
    leaf[:BaseDiameterRatio] = -1.0
    leaf[:OrganKind] = :stale_kind
    leaf[:GeometryPrototype] = :StalePrototype
    leaf[:SourceNodeID] = -1
    leaf[:BearerDeviationRecordsV1] = (:stale_bearer_deviation,)

    denied_source_attributes = (
        :geometry,
        :plantsimengine_status,
        :BaseDiameterRatio,
        :OrganKind,
        :GeometryPrototype,
        :SourceNodeID,
        :BearerDeviationRecordsV1,
    )
    @test AMAPSim._GEOMETRY_SOURCE_ATTRIBUTE_DENYLIST ==
          denied_source_attributes
    copied_attributes = AMAPSim._geometry_attribute_copy(leaf)
    for name in denied_source_attributes
        @test !haskey(copied_attributes, name)
    end
    @test copied_attributes[:CustomGeometryAttribute] === custom_payload

    (
        _,
        source_by_view,
        _,
        _,
        _,
        _,
    ) = AMAPSim._build_geometry_view(
        topology.scene,
        8,
        false,
        Xoshiro(0),
        StandardSampling(),
        nothing,
        nothing,
        Dict(:Leaf => leaf_prototype),
    )
    view_leaf = only(
        view_organ for (view_organ, source_organ) in source_by_view
        if source_organ === leaf
    )
    view_attributes = node_attributes(view_leaf)
    @test !haskey(view_attributes, :plantsimengine_status)
    @test view_attributes[:CustomGeometryAttribute] === custom_payload
    @test view_attributes[:BaseDiameterRatio] == 1.0
    @test view_attributes[:OrganKind] === :leaf
    @test view_attributes[:GeometryPrototype] === :Leaf
    @test view_attributes[:SourceNodeID] == node_id(leaf)

    @test build_geometry!(
        topology;
        organ_prototypes=Dict(:Leaf => leaf_prototype),
    ) === topology
    @test model_status(model, leaf) === leaf_status
    @test source_node(model, leaf_status) === leaf
    @test !haskey(node_attributes(leaf), :plantsimengine_status)
    @test leaf[:CustomGeometryAttribute] === custom_payload
    @test leaf[:BaseDiameterRatio] == 1.0
    @test leaf[:OrganKind] === :leaf
    @test leaf[:GeometryPrototype] === :Leaf
    @test leaf[:SourceNodeID] == node_id(leaf)
    @test leaf[:geometry] isa PlantGeom.Geometry
    @test leaf[:geometry].ref_mesh === leaf_prototype.ref_mesh

    first_geometry = leaf[:geometry]
    leaf[:BaseDiameterRatio] = -2.0
    leaf[:OrganKind] = :stale_kind
    leaf[:GeometryPrototype] = :StalePrototype
    leaf[:SourceNodeID] = -2
    @test build_geometry!(
        topology;
        organ_prototypes=Dict(:Leaf => leaf_prototype),
    ) === topology
    @test leaf[:geometry] !== first_geometry
    @test model_status(model, leaf) === leaf_status
    @test !haskey(node_attributes(leaf), :plantsimengine_status)
    @test leaf[:CustomGeometryAttribute] === custom_payload
    @test leaf[:BaseDiameterRatio] == 1.0
    @test leaf[:OrganKind] === :leaf
    @test leaf[:GeometryPrototype] === :Leaf
    @test leaf[:SourceNodeID] == node_id(leaf)

    leaf_row = only(
        row for row in geometry_table(topology)
        if row.organ_id == node_id(leaf)
    )
    @test leaf_row.organ_symbol === :Leaf
    @test leaf_row.organ_kind === :leaf
    @test leaf_row.axis_id == node_id(leaf_axis)
    @test leaf_row.bearer_axis_internode_index ==
          leaf_axis[:BearerAxisInternodeIndex]
    @test :placement_axis_id ∉ propertynames(leaf_row)
    @test :placement_internode_id ∉ propertynames(leaf_row)

    # A PlantGeom blade changes the shape, keeping the same developmental leaf.
    for template in (:cereal, :broadleaf)
        blade = PlantGeom.organ_prototype(template; bend=15, twist=8)
        build_geometry!(topology; organ_prototypes=Dict(:Leaf => blade))
        @test leaf[:geometry] isa PlantGeom.PointMappedGeometry
        @test leaf[:geometry].ref_mesh === blade.ref_mesh
        @test model_status(model, leaf) === leaf_status
    end

    leaf[:OrganState] = :abscised
    build_geometry!(topology; organ_prototypes=Dict(:Leaf => leaf_prototype))
    @test get(node_attributes(leaf), :geometry, nothing) === nothing
    @test get(node_attributes(leaf), :BaseDiameterRatio, nothing) === nothing
    @test leaf[:OrganKind] === :leaf
    @test leaf[:GeometryPrototype] === :Leaf
    @test leaf[:SourceNodeID] == node_id(leaf)
    @test model_status(model, leaf) === leaf_status
    @test !haskey(node_attributes(leaf), :plantsimengine_status)
    @test leaf[:CustomGeometryAttribute] === custom_payload
    leaf[:OrganState] = :active
    build_geometry!(topology)
    @test model_status(model, leaf) === leaf_status
    @test !haskey(node_attributes(leaf), :plantsimengine_status)
    @test leaf[:CustomGeometryAttribute] === custom_payload
    @test leaf[:BaseDiameterRatio] == 1.0
    @test leaf[:OrganKind] === :leaf
    @test leaf[:GeometryPrototype] === :Leaf
    @test leaf[:SourceNodeID] == node_id(leaf)
    @test leaf[:geometry].ref_mesh.name == "broadleaf"
    @test only(filter(r -> r.organ_id == node_id(leaf), geometry_table(topology))).geometric_length ≈ leaf[:Length]

    @test_throws ArgumentError build_geometry!(
        topology;
        organ_prototypes=Dict(:Unknown => leaf_prototype),
    )

    nature_two = build_initial_topology(runtime_scaffold=false)
    nature_two.axis[:Nature] = 2
    build_geometry!(
        nature_two;
        organ_prototypes=Dict(:Leaf => leaf_prototype),
    )
    @test nature_two.internode[:OrganKind] === :wood
    @test nature_two.internode[:GeometryPrototype] === :Internode
    @test nature_two.internode[:geometry] isa PlantGeom.ExtrudedTubeGeometry
end

@testitem "Explicit Flower, Inflorescence and Fruit products use replaceable PlantGeom defaults" setup=[
    BotanicalArchitectureFixtures,
] begin
    using MultiScaleTreeGraph
    import PlantGeom
    using PlantSimEngine

    parsed = BotanicalArchitectureFixtures.parameters(
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
    )
    @test isnothing(AMAPSim._drawing_profile(parsed))
    for (role, kind, name, replacement) in (
        (:Flower, :flower, "blossom", "fleumeri"),
        (:Inflorescence, :inflorescence, "blossom", "fleumeri"),
        (:Fruit, :fruit, "berry", "frumeri"),
    )
        parameters = BotanicalArchitectureFixtures.with_organ_symbol(parsed, role)
        topology = build_initial_topology(parameters)
        model = build_model(topology; development_increment=0.5, parameters, seed=61)
        run!(model; outputs=:none)
        run!(model; outputs=:none)
        organ = source_node(model, only(model_objects(model; scale=role)))
        status = model_status(model, organ)
        build_geometry!(topology)
        @test organ[:GeometryPrototype] === role
        @test organ[:OrganKind] === kind
        @test organ[:geometry].ref_mesh.name == name
        @test !isempty(PlantGeom.GeometryBasics.faces(PlantGeom.geometry_to_mesh(organ[:geometry])))
        row = only(r for r in geometry_table(topology) if r.organ_id == node_id(organ))
        @test row.organ_symbol === role
        @test row.organ_kind === kind
        @test isnothing(row.axis_internode_index)
        @test row.geometric_length ≈ organ[:Length]

        prototype = PlantGeom.organ_prototype(replacement)
        build_geometry!(topology; organ_prototypes=Dict(role => prototype))
        @test organ[:geometry].ref_mesh === prototype.ref_mesh
        @test model_status(model, organ) === status
        @test symbol(organ) === role
        organ[:OrganState] = :abscised
        build_geometry!(topology)
        @test isnothing(get(node_attributes(organ), :geometry, nothing))
        @test all(r -> r.organ_id != node_id(organ), geometry_table(topology))
    end
end

@testitem "Direct Leaf cleanup is bounded to the requested Plant" setup=[
    BotanicalArchitectureFixtures,
] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom
    using StableRNGs: StableRNG

    function add_leaf_fixture!(topology, slot)
        bearer = topology.phytomer
        axis = AMAPSim._amapsim_node(
            bearer,
            :+,
            :Axis,
            slot + 1,
            AMAPSIM_MTG_SCALES.axis;
            attributes=(
                Nature=2,
                InitialPhysiologicalAge=4,
                LateralProductionIndex=3,
                BearerAxisID=node_id(topology.axis),
                BearerAxisPhytomerIndex=bearer[:AxisPhytomerIndex],
                BearerAxisInternodeIndex=1,
                BearerInternodeID=node_id(topology.internode),
                BearerPhytomerID=node_id(bearer),
                WhorlSlot=slot,
                WhorlSize=2,
            ),
        )
        leaf_phytomer = AMAPSim._amapsim_node(
            axis,
            :/,
            :Phytomer,
            1,
            AMAPSIM_MTG_SCALES.phytomer;
            attributes=(
                AxisPhytomerIndex=1,
                GrowthUnitPhytomerIndex=1,
                CyclePhytomerIndex=1,
                ZonePhytomerIndex=1,
                AxisInternodeIndex=1,
                GrowthUnitInternodeIndex=1,
                CycleInternodeIndex=1,
                LegacyAxisTestIndex=1,
                LegacyGrowthUnitTestIndex=1,
                LegacyCycleTestIndex=1,
                LegacyZoneTestIndex=1,
            ),
        )
        leaf = AMAPSim._amapsim_node(
            leaf_phytomer,
            :/,
            :Leaf,
            1,
            AMAPSIM_MTG_SCALES.organ;
            attributes=(
                OrganIndex=1,
                WhorlSlot=slot,
                PhysiologicalAge=4,
                BirthTime=0.0,
                Lifespan=10.0,
                OrganState=:active,
                Length=0.7,
                Width=0.3,
                Thickness=0.02,
                YInsertionAngle=0.4,
                Phyllotaxy=0.2,
            ),
        )
        return (; axis, leaf)
    end

    first_topology = build_initial_topology(
        plant_index=1,
        internode_length=1.0,
        internode_width=0.1,
    )
    second_topology = add_initial_plant!(
        first_topology.scene;
        plant_index=2,
        position=(2.0, 0.0, 0.0),
        internode_length=1.0,
        internode_width=0.1,
    )
    first_leaf = add_leaf_fixture!(first_topology, 1)
    second_leaf = add_leaf_fixture!(second_topology, 1)
    build_geometry!(first_topology.scene)

    first_geometry = first_leaf.leaf[:geometry]
    second_geometry = second_leaf.leaf[:geometry]
    second_prototype = second_leaf.leaf[:GeometryPrototype]
    scene_version_before = PlantGeom.scene_version(first_topology.scene)

    preserved_names = (
        :GeometryInsertionAngle,
        :GeometryPhyllotaxy,
        :GeometryInsertionMode,
        :GeometryPlagiotropy,
        :GeometryDirectionX,
        :GeometryDirectionY,
        :GeometryDirectionZ,
        :GeometrySecondaryX,
        :GeometrySecondaryY,
        :GeometrySecondaryZ,
        :GeometryNormalX,
        :GeometryNormalY,
        :GeometryNormalZ,
        :GeometryLightDirectionX,
        :GeometryLightDirectionY,
        :GeometryLightDirectionZ,
        :GravityBendingAngle,
    )
    preserved_values = Any[
        0.11,
        0.22,
        "CENTER",
        0.33,
        1.0,
        0.0,
        0.0,
        0.0,
        1.0,
        0.0,
        0.0,
        0.0,
        1.0,
        0.0,
        0.0,
        -1.0,
        0.44,
    ]
    for (name, value) in zip(preserved_names, preserved_values)
        second_leaf.leaf[name] = value
    end
    preserved_before = Dict(
        name => second_leaf.leaf[name] for name in preserved_names
    )

    first_leaf.leaf[:Length] *= 1.1
    @test build_geometry!(first_topology.plant) === first_topology.plant
    @test first_leaf.leaf[:geometry] !== first_geometry
    @test second_leaf.leaf[:geometry] === second_geometry
    @test second_leaf.leaf[:GeometryPrototype] === second_prototype
    @test PlantGeom.scene_version(first_topology.scene) == scene_version_before + 1

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=1.0,
    )
    build_geometry!(first_topology.plant; parameters, rng=StableRNG(2026))
    @test Dict(name => second_leaf.leaf[name] for name in preserved_names) ==
          preserved_before
end
