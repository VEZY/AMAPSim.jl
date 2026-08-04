@testitem "PlantGeom reconstruction preserves AMAPSim topology and placement" begin
    using LinearAlgebra: norm
    using PlantGeom

    topology = build_initial_topology(
        position=(1.0, 2.0, 3.0),
        internode_length=2.0,
        internode_width=0.4,
    )
    signature = topology_signature(topology.scene)

    @test build_geometry!(topology; internode_sides=6, cap_ends=true) === topology
    @test topology_signature(topology.scene) == signature
    geometry = topology.internode[:geometry]
    @test geometry isa PlantGeom.ExtrudedTubeGeometry
    @test geometry.n_sides == 6
    @test geometry.cap_ends === true
    @test geometry.radii == [1.0, 1.0]
    @test topology.internode[:BaseDiameterRatio] == 1.0

    base = geometry.transformation(first(geometry.path))
    tip = geometry.transformation(last(geometry.path))
    @test collect(base) ≈ [1.0, 2.0, 3.0] atol=1.0e-12
    @test norm(tip - base) ≈ 2.0 atol=1.0e-12
    @test collect(tip - base) ≈ [0.0, 0.0, 2.0] atol=1.0e-12

    mesh = PlantGeom.refmesh_to_mesh(topology.internode)
    @test PlantGeom.nvertices(mesh) > 0
    @test PlantGeom.nelements(mesh) > 0
    @test_throws DomainError build_geometry!(topology; internode_sides=2)
end
