@testitem "Nature-2 organs reuse one leaf reference mesh" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=1.0,
        lateral_nature=2.0,
        axillary_count=2.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
        phyllotaxy_angle=90.0,
        initial_organ_insertion_angle=55.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=2.0,
        parameters,
        seed=812,
    )
    run!(model; outputs=:none)

    function owning_axis(node)
        current = parent(node)
        while current !== nothing && symbol(current) != :Axis
            current = parent(current)
        end
        return current
    end

    leaf_axes = filter(traverse(topology.scene, identity)) do node
        symbol(node) == :Axis || return false
        get(node_attributes(node), :Nature, nothing) == 2
    end
    @test !isempty(leaf_axes)
    @test all(leaf_axes) do axis
        count(traverse(axis, identity)) do node
            symbol(node) == :Internode &&
                owning_axis(node) === axis
        end == 1
    end

    leaf_ref_mesh = PlantGeom.lamina_refmesh(
        "test coffee leaf";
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

    @test build_geometry!(
        topology;
        organ_prototypes=Dict(:Leaf => leaf_prototype),
    ) === topology

    leaf_internodes = filter(traverse(topology.scene, identity)) do node
        symbol(node) == :Internode || return false
        get(node_attributes(node), :OrganKind, nothing) == :leaf
    end
    @test length(leaf_internodes) == length(leaf_axes)
    @test all(node -> node[:GeometryPrototype] == :Leaf, leaf_internodes)
    @test all(node -> node[:geometry] isa PlantGeom.Geometry, leaf_internodes)
    @test all(
        node -> node[:geometry].ref_mesh === leaf_prototype.ref_mesh,
        leaf_internodes,
    )
    @test length(unique(objectid(node[:geometry]) for node in leaf_internodes)) ==
          length(leaf_internodes)

    leaf_rows = filter(row -> row.organ_kind == :leaf, geometry_table(topology))
    @test length(leaf_rows) == length(leaf_internodes)
    @test all(row -> row.geometric_length ≈ row.model_length, leaf_rows)

    build_geometry!(topology)
    @test all(node -> node[:OrganKind] == :leaf, leaf_internodes)
    @test all(node -> node[:GeometryPrototype] == :Internode, leaf_internodes)
    @test all(
        node -> node[:geometry] isa PlantGeom.ExtrudedTubeGeometry,
        leaf_internodes,
    )

    @test_throws ArgumentError build_geometry!(
        topology;
        organ_prototypes=Dict(:Flower => leaf_prototype),
    )
end
