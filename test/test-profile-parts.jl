@testitem "Mesh parts retain botanical identity and surface units" begin
    import MultiScaleTreeGraph as MTG
    import PlantGeom
    using LinearAlgebra: norm, cross
    root = joinpath(pkgdir(AMAPSim),"examples","profiles")
    plant(name,stage) = generate_plant(joinpath(root,name*".toml"); seed=2026,stage)
    meshes(scene) = filter(PlantGeom.has_geometry, collect(MTG.traverse(scene, identity)))

    function check_area(n, row, scale)
        m = PlantGeom.refmesh_to_mesh(n)
        points = PlantGeom.GeometryBasics.coordinates(m)
        area = sum(PlantGeom.GeometryBasics.faces(m)) do f
            a,b,c = (points[i] for i in f)
            norm(cross(b-a,c-a))/2
        end
        @test row.node_id == MTG.node_id(n)
        @test row.area_m2 ≈ scale^2 * area > 0
    end

    p = plant("maize",10)
    before = event_table(p), snapshot_table(p)
    scene = profile_geometry(p)
    rows = profile_parts(p;scene)
    ns = meshes(scene)
    @test getproperty.(rows,:node_id) == MTG.node_id.(ns)
    @test length(rows) == sum(values(profile_dimensions(p;scene).parts))
    @test all(r -> isfinite(r.area_m2) && r.area_m2 >= 0, rows)
    blades = filter(r -> r.part === :Leaf, rows)
    veins = filter(r -> r.part === :Midrib, rows)
    @test Set(r.source_id for r in blades) == Set(r.source_id for r in veins)
    @test length(blades) == only(summary_table(p)).leaf_count
    @test only(r.source_id for r in rows if r.part === :Husk) ==
          only(r.source_id for r in rows if r.part === :Ear)
    j = findfirst(r -> r.part === :Leaf, rows)
    check_area(ns[j], rows[j], 0.01)
    native = profile_parts(p; scene=profile_geometry(p; detailed=false))
    @test !isempty(native)
    @test all(r -> !r.explicit_source && r.source_id == r.node_id &&
                   r.source_symbol === r.part, native)
    @test isequal(before, (event_table(p), snapshot_table(p)))
    ns[j][:SourceID] = -1
    @test_throws ArgumentError profile_parts(p;scene)

    palm = plant("oil",0)
    @test isempty(profile_parts(palm))
    advance_to!(palm,3)
    view = profile_geometry(palm; leaflet_segments=2)
    fronds = profile_parts(palm; scene=view)
    @test all(r -> r.explicit_source, fronds)
    @test Set(r.source_id for r in fronds if r.part === :Leaflets) ==
          Set(r.source_id for r in fronds if r.part === :Rachis)
    j = findfirst(r -> r.part === :Leaflets, fronds)
    @test fronds[j].source_symbol === :Leaf
    check_area(meshes(view)[j], fronds[j], 1.0)

    tomato = profile_parts(plant("sympodium/tomato",10))
    fruits = filter(r -> r.part === :Fruit, tomato)
    @test length(fruits) == 11
    @test all(r -> r.source_symbol === :Internode, fruits)
    @test length(unique(r.source_id for r in fruits)) < length(fruits)
end
