@testset "Calibrate the organ selected from a cherry tree" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    cherry = ext._axis_open_local(joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa"))
    @test 4 in first.(ext._organ_symbol_choices(cherry))
    for (a,id) in ((0,1),(1.5,2),(1,0),(1,2.5),(1,10001))
        @test_throws ArgumentError ext._set_organ_symbol(cherry,a,id)
    end
    @test_throws ArgumentError ext._axis_set_point(cherry,14,601,3.5)
    changed = ext._set_organ_symbol(cherry, 601, 2)
    @test changed.parameters.legacy[14].interpolation == cherry.parameters.legacy[14].interpolation
    @test AMAPSim.valueat(AMAPSim.read_parameters(IOBuffer(changed.bytes)).legacy[14], 600) == 2
    @test ext._axis_read_project(ext._axis_project(changed)).bytes == changed.bytes
    for replay in (HistoricalWorkshopReplay.historical_axis_frames, ext._axis_frames)
        run(d) = only(replay(d.parameters, [2.0], 1))
        original = run(cherry)
        frame = run(changed)
        leaf = findfirst(==(2), original.production)
        info = original.sources[leaf]
        @test info.symbol_age == 601
        @test original.placements[leaf].symbol_id == 4
        @test frame.placements[leaf].symbol_id == 2
        @test frame.production == original.production
        @test frame.points == original.points
        @test all(i -> frame.placements[i].symbol_id ==
            trunc(Int, AMAPSim.valueat(changed.parameters.legacy[14], frame.sources[i].symbol_age - 1)),
            eachindex(frame.placements))
        @test !isnothing(info.position)
        @test info.position >= 1
        ratio = AMAPSim.valueat(changed.parameters.legacy[94], info.surface_age - 1, info.position - 1)
        state = ext._axis_surface_state(changed.parameters.legacy[94], info.surface_age, info.position)
        resized = ext._axis_surface_edit(changed, 94, state, "point", ratio / 2, 0)
        smaller = run(resized)
        length_cm(f) = sqrt(sum(abs2, f.points[2leaf] - f.points[2leaf-1]))
        @test smaller.production == frame.production
        @test length_cm(smaller) ≈ length_cm(frame) / 2 rtol=1e-5
    end
end
