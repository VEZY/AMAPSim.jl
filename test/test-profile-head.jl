@testitem "A terminal head belongs to one site throughout a sampled trajectory" begin
    src = joinpath(pkgdir(AMAPSim),"examples","calibration","sunflower","sunflower.toml")
    @test "AMAPSim.RadiateHead@1" in available_models(:Head)
    p = read_profile(src)
    @test_throws ArgumentError with_parameter(p,"organs.Head.head.ray_width_cm",50.)
    @test_throws DomainError with_parameter(p,"organs.Head.head.ray_count",0)
    times = [1.,7.,8.,10.]
    sampled = profile_series(p,times) do _,plant
        profile_dimensions(plant)
    end
    @test getproperty.(sampled,:leaves) == getproperty.(profile_series(src,times),:leaves)
    @test last(sampled).leaves == 32
    @test [get(row.result.parts,:Capitulum,0) for row in sampled] == [0,0,1,1]
    d = last(sampled).result
    @test d.parts[:Leaf] == 32
    @test d.parts[:Peduncle] == d.parts[:Disc] == d.parts[:RayFloret] == 1
    @test 1.6 < d.height_m < 2.0
    @test d.widths_m[1:3] ≈ d.widths_m[4:6]
    @test all(>(0), d.widths_m)
    plant = generate_plant(p; seed=2026,stage=10)
    before = event_table(plant)
    @test_throws ArgumentError profile_dimensions(plant;azimuths=[])
    @test_throws ArgumentError profile_geometry(plant;foliage_detail=:invalid)
    @test_throws ArgumentError profile_geometry(with_parameter(plant,"organs.Head.head.terminal_rank",26))
    preview = profile_dimensions(plant;scene=profile_geometry(plant;foliage_detail=:canopy))
    @test !haskey(preview.parts,:Midrib)
    @test preview.parts[:Leaf] == d.parts[:Leaf]
    @test preview.height_m ≈ d.height_m
    @test maximum(abs.(d.widths_m .- preview.widths_m)) < 0.02
    @test isequal(event_table(plant),before)
    @test_throws ArgumentError profile_series(src, [1.,0.])
    @test_throws ArgumentError profile_series(src, [1.,2.]; ages=[1.,1.])
    @test_throws ErrorException profile_series((_,x)->advance_to!(x,6.),src,[1.])
end
