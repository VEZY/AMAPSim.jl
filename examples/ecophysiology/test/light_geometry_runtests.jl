module LightGeometryValidation

using Test
import MultiScaleTreeGraph as MTG
import PlantGeom

include(joinpath(@__DIR__, "..", "dynamic_geometry.jl"))
const LG = DynamicLightGeometry.LightGeometry

@testset "Keep procedural geometry until metre-scale assembly" begin
    scene = MTG.Node(MTG.NodeMTG(:/, :Scene, 1, 0))
    plant = MTG.Node(scene, MTG.NodeMTG(:/, :Plant, 1, 1))
    other = MTG.Node(scene, MTG.NodeMTG(:+, :Plant, 2, 1))
    tube = PlantGeom.ExtrudedTubeGeometry(
        [(0.0, 0.0, 0.0), (0.0, 0.0, 100.0)];
        n_sides=4, radius=10.0, cap_ends=false,
    )
    stem = MTG.Node(plant, MTG.NodeMTG(:/, :Internode, 1, 2), (geometry=tube,))
    copied = LG.tag_components!(LG.detached_plant(plant))
    @test MTG.isroot(copied)
    @test MTG.parent(plant) === scene
    @test last(MTG.children(scene)) === other
    @test !haskey(stem, :type)
    @test only(MTG.children(copied))[:type] == "Internode"
    @test only(MTG.children(copied))[:geometry] isa PlantGeom.ExtrudedTubeGeometry
    prepared = [(plant=copied, seed_stem_used=false)]
    light = DynamicLightGeometry._assemble_scene(prepared, (-1.0, -1.0, 1.0, 1.0))
    @test length(light.nodes) == 1
    @test only(values(PlantGeom.source_owners(light))).source_node_id == MTG.node_id(stem)
    @test only(values(PlantGeom.node_areas(light))) ≈ 4 * sqrt(2) * 0.1
    @test PlantGeom.zmax(stem) ≈ 100.0
    placed_stem = only(MTG.children(only(MTG.children(light.mtg))))
    @test placed_stem[:geometry] isa PlantGeom.ExtrudedTubeGeometry
    @test PlantGeom.zmax(placed_stem) ≈ 1.0
end

end
