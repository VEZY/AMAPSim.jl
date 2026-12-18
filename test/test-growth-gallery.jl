@testitem "Rauh drawing symbols distinguish flowers from stems" begin
    using LinearAlgebra
    import PlantGeom
    include(joinpath(pkgdir(AMAPSim), "docs", "growth.jl"))
    path = joinpath(@__DIR__, "fixtures", "native_originals", "mod_Rauh.fpa")
    frames = GrowthGallery.historical(path, :rauh, range(0, 4; length=25))
    @test isempty(first(frames))
    @test count(o -> o.kind === :flower, frames[8]) == 5
    mature = last(frames)
    @test length(mature) == 2129
    leaves = filter(o -> o.kind === :leaf, mature)
    @test length(leaves) == 318
    flowers = filter(o -> o.kind === :flower, mature)
    @test length(flowers) == 159
    @test all(o -> isapprox(norm(o.points[1] - o.points[4]), 0.075 * o.bottom; rtol=1e-5), flowers)

    cherry = joinpath(dirname(path), "merisier.fpa")
    frame = only(GrowthGallery.historical(cherry, :merisier, [2.0]))
    cherry_leaves = filter(o -> o.kind === :leaf, frame)
    @test length(cherry_leaves) == 25
    gb = PlantGeom.GeometryBasics
    for (organs, name) in ((leaves,"feulit2"), (flowers,"fleu101"), (cherry_leaves,"feumeri2"))
        mesh = PlantGeom.reference_mesh(name).mesh
        # LineTree swaps Y and Z. The gallery reverses each triangle once.
        faces = [(Int(f[1]),Int(f[3]),Int(f[2])) for f in gb.faces(mesh)]
        @test all(o -> length(o.points) == length(gb.coordinates(mesh)) && o.faces == faces, organs)
        @test all(o -> o.faces === first(organs).faces, organs)
    end

    # Test the transverse scales and the extension of a fruit beyond x=1.
    V = GrowthGallery.V
    drawings = GrowthGallery.drawing_library(:merisier)
    for (id, name, kind) in ((5,"fleumeri",:flower), (9,"frumeri",:fruit), (11,"apexpisum",:bud))
        placed = GrowthGallery.place_drawing(drawings[id], V(1,2,3), V(11,2,3), 4.0, 3.0,
                                             V(0,0,1), V(0,1,0))
        mesh = PlantGeom.reference_mesh(name).mesh
        @test placed.kind === kind
        @test placed.points ≈ [V(1+10x, 2+(4-x)*z, 3+(4-x)*y)
                               for (x,y,z) in V.(gb.coordinates(mesh))]
    end
end
