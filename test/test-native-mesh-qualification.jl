@testmodule NativeMeshQualificationFixtures begin
    using AMAPSim
    include(joinpath(pkgdir(AMAPSim), "dev", "mesh_qualification.jl"))
    const Q = AMAPSimMeshQualification
end

@testitem "Mesh qualification detects surface, winding, unit and degeneracy differences" setup=[NativeMeshQualificationFixtures] begin
    using LinearAlgebra: norm
    Q = NativeMeshQualificationFixtures.Q
    vertices = [[0.0, 0.0, 0.0], [2.0, 0.0, 0.0], [2.0, 0.5, 0.0], [0.0, 0.5, 0.0]]
    polygon = Q.mesh_record(vertices, [[1, 2, 3, 4]]; length_unit="cm")
    triangles = Q.mesh_record(vertices, [[1, 2, 3], [1, 3, 4]]; length_unit="cm")
    metrics = Q.mesh_metrics(polygon)
    @test metrics["surface_area"] == 1.0
    @test metrics["area_unit"] == "cm^2"
    @test metrics["topology"]["boundary_edges"] == 4
    @test metrics["topology"]["nonmanifold_edges"] == 0
    @test metrics["topology"]["inconsistent_shared_edge_orientation"] == 0
    @test metrics["degenerate_triangles"] == 0
    @test metrics["maximum_polygon_nonplanarity"] == 0.0
    @test all(n -> n == [0.0, 0.0, 1.0], metrics["geometric_triangle_normals"])
    same_surface = Q.compare_meshes(triangles, polygon)
    @test same_surface["coordinate_comparison"]["within_declared_atol"]
    @test !same_surface["authored_polygon_index_and_winding_identity"]
    @test same_surface["declared_fan_triangle_index_and_winding_identity"]
    @test same_surface["area_absolute_error"] == 0.0

    # Same counts and area cannot conceal reversed winding or a moved vertex.
    reversed = Q.mesh_record(vertices, [[1, 3, 2], [1, 4, 3]]; length_unit="cm")
    reversal = Q.compare_meshes(reversed, triangles)
    @test !reversal["declared_fan_triangle_index_and_winding_identity"]
    @test reversal["area_absolute_error"] == 0.0
    @test all(n -> n == [0.0, 0.0, -1.0], reversal["actual_metrics"]["geometric_triangle_normals"])
    moved_vertices = deepcopy(vertices); moved_vertices[3][3] = 0.1
    moved = Q.mesh_record(moved_vertices, [[1, 2, 3, 4]]; length_unit="cm")
    @test !Q.compare_meshes(moved, polygon)["coordinate_comparison"]["within_declared_atol"]
    @test Q.mesh_metrics(moved)["maximum_polygon_nonplanarity"] > 0.0
    @test Q.mesh_metrics(moved)["surface_area"] > 1.0
    @test_throws ArgumentError Q.compare_meshes(polygon, Q.mesh_record(vertices, [[1, 2, 3, 4]]; length_unit="m"))
    @test_throws ArgumentError Q.mesh_record([[NaN, 0.0, 0.0]], [[1, 1, 1]]; length_unit="m")
    @test_throws ArgumentError Q.mesh_record(vertices, [[0, 1, 2]]; length_unit="m")
    collapsed = Q.mesh_metrics(Q.mesh_record([[0, 0, 0], [0, 0, 0], [0, 0, 0]], [[1, 2, 3]]; length_unit="m"))
    @test collapsed["surface_area"] == 0.0
    @test collapsed["degenerate_triangles"] == 1
    @test collapsed["geometric_triangle_normals"] == [[0.0, 0.0, 0.0]]
end

@testitem "Native Leaf world surfaces retain dimensions, winding and merged owner area" setup=[NativeMeshQualificationFixtures] begin
    using AMAPSim, AMAPSim.Modeling, MultiScaleTreeGraph, PlantGeom
    using LinearAlgebra: cross, norm
    using Random: Xoshiro
    using Serialization: serialize
    Q = NativeMeshQualificationFixtures.Q
    GB = PlantGeom.GeometryBasics

    topology = build_initial_topology(position=(1.0, 2.0, 3.0),
        internode_length=2.0, internode_width=0.2, runtime_scaffold=false)
    rotation = [1.0 8.0 4.0; 8.0 1.0 -4.0; -4.0 4.0 -7.0] / 9
    local_vertices = [[0.0, -0.5, 0.0], [1.0, -0.5, 0.0], [1.0, 0.5, 0.0], [0.0, 0.5, 0.0]]
    faces = [[1, 2, 3], [1, 3, 4]]
    reference = PlantGeom.RefMesh("independent rectangular leaf",
        GB.Mesh(GB.Point{3,Float64}.(local_vertices), GB.TriangleFace{Int}.(Tuple.(faces))))
    prototype = PlantGeom.RefMeshPrototype(reference; normalize=false, warn=false, length_axis=:x)
    leaves = Any[]
    dimensions = ((0.7, 0.3, 0.02), (0.4, 0.2, 0.03))
    for (slot, (length, width, thickness)) in enumerate(dimensions)
        axis = AMAPSim._amapsim_node(topology.phytomer, :+, :Axis, slot + 1,
            AMAPSIM_MTG_SCALES.axis; attributes=(Nature=0, InitialPhysiologicalAge=4,
                LateralProductionIndex=1, BearerAxisID=node_id(topology.axis),
                BearerAxisPhytomerIndex=topology.phytomer[:AxisPhytomerIndex],
                BearerAxisInternodeIndex=1, BearerInternodeID=node_id(topology.internode),
                BearerPhytomerID=node_id(topology.phytomer), WhorlSlot=slot, WhorlSize=2))
        phytomer = AMAPSim._amapsim_node(axis, :/, :Phytomer, 1, AMAPSIM_MTG_SCALES.phytomer;
            attributes=(AxisPhytomerIndex=1, GrowthUnitPhytomerIndex=1,
                CyclePhytomerIndex=1, ZonePhytomerIndex=1, AxisInternodeIndex=1,
                GrowthUnitInternodeIndex=1, CycleInternodeIndex=1, LegacyAxisTestIndex=1,
                LegacyGrowthUnitTestIndex=1, LegacyCycleTestIndex=1, LegacyZoneTestIndex=1))
        leaf = AMAPSim._amapsim_node(phytomer, :/, :Leaf, 1, AMAPSIM_MTG_SCALES.organ;
            attributes=(OrganIndex=1, WhorlSlot=slot, PhysiologicalAge=4, BirthTime=0.0,
                Lifespan=10.0, OrganState=:active, Length=length, Width=width,
                Thickness=thickness, YInsertionAngle=0.0, Phyllotaxy=0.0))
        # Independently authored absolute world frame, not an expected output
        # copied from reconstruction. It isolates placement and dimensional scale.
        AMAPSim._store_geometry_frame!(leaf, rotation)
        push!(leaves, leaf)
    end
    rng_bytes(rng) = (io = IOBuffer(); serialize(io, rng); take!(io))
    rng = Xoshiro(391); before_rng = rng_bytes(rng)
    signature = topology_signature(topology.scene)
    anchor = [1.0, 2.0, 5.0]
    function check_world_leaf(leaf, dims, bending)
        length, width, thickness = dims
        expected = [anchor + rotation * [length*p[1], width*p[2], thickness*bending*p[1]*p[2]] for p in local_vertices]
        actual = Q.mesh_record(PlantGeom.refmesh_to_mesh(leaf); length_unit="cm")
        comparison = Q.compare_meshes(actual, Q.mesh_record(expected, faces; length_unit="cm"); coordinate_atol=1.0e-12)
        @test comparison["coordinate_comparison"]["within_declared_atol"]
        @test comparison["declared_fan_triangle_index_and_winding_identity"]
        @test comparison["area_absolute_error"] <= 1.0e-12
        @test comparison["geometric_normal_comparison"]["maximum_component_error"] <= 1.0e-12
        @test comparison["actual_metrics"]["degenerate_triangles"] == 0
        @test comparison["actual_metrics"]["topology"]["boundary_edges"] == 4
        @test leaf[:SourceNodeID] == node_id(leaf)
        @test leaf[:geometry].ref_mesh === reference
        return actual
    end
    build_geometry!(topology; rng, organ_prototypes=Dict(:Leaf => prototype))
    original = [check_world_leaf(leaf, dims, 0.0) for (leaf, dims) in zip(leaves, dimensions)]
    for (record, dims) in zip(original, dimensions)
        @test Q.mesh_metrics(record)["surface_area"] ≈ dims[1] * dims[2] atol=1.0e-12
        @test all(n -> n ≈ rotation[:, 3], Q.mesh_metrics(record)["geometric_triangle_normals"])
    end
    build_geometry!(topology; rng, organ_prototypes=Dict(:Leaf => prototype))
    @test isequal([Q.mesh_record(PlantGeom.refmesh_to_mesh(leaf); length_unit="cm") for leaf in leaves], original)
    @test rng_bytes(rng) == before_rng
    @test topology_signature(topology.scene) == signature

    # Quantify area per botanical owner in the real merged scene, then ensure
    # abscission removes precisely that owner's triangles and area.
    function owner_areas()
        mesh, owners = PlantGeom.build_merged_mesh_with_map(topology.scene)
        areas = Q.mesh_metrics(Q.mesh_record(mesh; length_unit="cm"))["triangle_areas"]
        return Dict(node_id(leaf) => sum(areas[findall(==(node_id(leaf)), owners)]) for leaf in leaves), owners
    end
    areas, owners = owner_areas()
    @test areas[node_id(leaves[1])] ≈ 0.21 atol=1.0e-12
    @test areas[node_id(leaves[2])] ≈ 0.08 atol=1.0e-12
    leaves[1][:OrganState] = :abscised
    build_geometry!(topology; rng, organ_prototypes=Dict(:Leaf => prototype))
    after_areas, after_owners = owner_areas()
    @test node_id(leaves[1]) ∉ after_owners
    @test after_areas[node_id(leaves[1])] == 0.0
    @test after_areas[node_id(leaves[2])] ≈ 0.08 atol=1.0e-12

    # A non-affine intrinsic fold must change the actual world surface and its
    # normals, while retaining the same shared source mesh and owner mapping.
    leaves[1][:OrganState] = :active
    folded = PlantGeom.PointMapPrototype(reference; normalize=false, warn=false,
        intrinsic_shape=params -> point -> (point[1], point[2], 0.4*point[1]*point[2]))
    build_geometry!(topology; rng, organ_prototypes=Dict(:Leaf => folded))
    folded_records = [check_world_leaf(leaf, dims, 0.4) for (leaf, dims) in zip(leaves, dimensions)]
    @test all(leaf -> leaf[:geometry] isa PlantGeom.PointMappedGeometry, leaves)
    @test all(i -> Q.mesh_metrics(folded_records[i])["surface_area"] > Q.mesh_metrics(original[i])["surface_area"], eachindex(leaves))
    @test norm(Q.mesh_metrics(folded_records[1])["geometric_triangle_normals"][1] - Q.mesh_metrics(folded_records[1])["geometric_triangle_normals"][2]) > 1.0e-4
    build_geometry!(topology; rng, organ_prototypes=Dict(:Leaf => folded))
    @test isequal([Q.mesh_record(PlantGeom.refmesh_to_mesh(leaf); length_unit="cm") for leaf in leaves], folded_records)
    @test rng_bytes(rng) == before_rng
    @test topology_signature(topology.scene) == signature
end

@testitem "Authored native C++ symbol meshes remain hermetic and geometrically equivalent" begin
    using AMAPSim, TOML, SHA
    include(joinpath(pkgdir(AMAPSim), "dev", "mesh_qualification.jl"))
    Q = AMAPSimMeshQualification
    root = joinpath(pkgdir(AMAPSim), "test", "fixtures", "authored_symbol_meshes")
    reference = joinpath(root, "reference.toml")
    @test bytes2hex(sha256(read(reference))) ==
        "dd6e48c073c546c1989e5e5ea45c36eb6fdfd992eefd10c85d5e2a3c88c36b9f"
    @test bytes2hex(sha256(read(joinpath(root, "index.toml")))) ==
        "60a999a03edee6bc455edc67a0340b6e75999fa5b8799583a666e72538b79466"
    report = Q.qualify_native_fixture(reference)
    @test length(report["cases"]) == 3
    @test report["integrity"]["all_recorded_pins_verified"]
    @test report["native_GPU_triangulation_observed"] === false
    for row in report["cases"]
        comparison = row["comparison"]
        @test comparison["coordinate_comparison"]["within_declared_atol"]
        @test comparison["declared_fan_triangle_index_and_winding_identity"]
        @test comparison["area_absolute_error"] < 1.0e-6
        @test comparison["geometric_normal_comparison"]["maximum_component_error"] < 1.0e-5
        @test comparison["actual_metrics"]["degenerate_triangles"] == 0
        @test row["shared_placement_input"]
        @test row["production_SMB_importer_claim"] === false
    end
end
