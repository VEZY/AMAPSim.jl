@testset "Pick a segment and find its FPA dimension laws" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    historic = HistoricalWorkshopReplay.historical_axis_frames
    fpa = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
    parameters = AMAPSim.read_parameters(fpa)
    for replay in (historic, ext._axis_frames)
        frame = only(replay(parameters, [2.0], 1; compare_sites=true))
        @test length(frame.sources) == length(frame.production) == length(frame.points) ÷ 2
        # C++ test: founder internode 14 belongs to a later growth unit.
        # Changing laws 115/116 at age 1 changes both dimensions; age 2 does not.
        i = only(i for i in eachindex(frame.production) if frame.production[i] == 0 && frame.sources[i].rank == 14)
        @test frame.sources[i].axis_age == frame.sources[i].law_age == 1
        leaf = findfirst(==(2), frame.production)
        @test frame.sources[leaf].rank == 1
        @test frame.sources[leaf].axis_age == frame.sources[leaf].law_age == 601
        @test AMAPSim.valueat(parameters.legacy[115],frame.sources[leaf].law_age-1) ≈ 22
        @test AMAPSim.valueat(parameters.legacy[116],frame.sources[leaf].law_age-1) ≈ 18
        # Picking is relative to each separate plot, including the purple
        # changed-site overlay. An endpoint must resolve to its original organ.
        path = frame.segment_sites[leaf]
        groups = ext._segment_groups(frame, 2, [path])
        for (layer, indices) in enumerate(groups), (j, organ) in enumerate(indices)
            @test ext._picked_segment(groups, layer, 2j) == organ
        end
        @test ext._picked_segment(groups, 3, 2) == leaf
        @test isnothing(ext._picked_segment(groups, 1, 0))
        @test isnothing(ext._picked_segment(groups, 2, 1))
        @test isnothing(ext._picked_segment(groups, 3, 100000))
        @test isnothing(ext._picked_segment(groups, 4, 2))
    end
    # A half-unit vigor jump produces a real daughter axis born at age 2.5.
    # An interpolated dimension law is queried at 2 in C++, at 2.5 in Julia.
    d = ext._axis_set_point(ext._new_axis_draft("Âge fractionnaire"), 101, 1, 0.5)
    d = ext._axis_set_point(d, 115, 3, 3)
    d = ext._axis_set_interpolation(d, 115, 1)
    for (replay, age) in ((historic, 2.0), (ext._axis_frames, 2.5))
        frame = only(replay(d.parameters, [4.0], 1))
        affected = filter(s -> s.axis_age == 2.5, frame.sources)
        @test !isempty(affected) && all(s -> s.law_age == age, affected)
        @test AMAPSim.valueat(d.parameters.legacy[115], age-1) == age
    end
end

@testset "Branch emission coordinates are retained in the 3D frame" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    fpa = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
    parameters = AMAPSim.read_parameters(fpa)
    for replay in (HistoricalWorkshopReplay.historical_axis_frames, ext._axis_frames)
        frame = only(replay(parameters, [2.0], 1))
        @test isempty(frame.segment_sites)
        @test all(i -> (frame.production[i] > 0) == !isnothing(frame.sources[i].emission),
            eachindex(frame.production))
        leaves = findall(==(2), frame.production)
        @test any(i -> frame.sources[i].emission.age != frame.sources[i].axis_age, leaves)
        for i in leaves
            event = frame.sources[i].emission
            @test event.zone in (1, 2)
            @test event.position >= 1
            @test haskey(parameters.lateral_productions[2].zones[event.zone].branching, event.law)
        end
    end
end
