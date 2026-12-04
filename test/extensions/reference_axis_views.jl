@testset "Inclusive workshop capture range" begin
    stages = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)._capture_stages
    @test stages(3, 4) == [3.0, 4.0]
    @test stages(4, 4) == [4.0]
    @test stages(1.25, 3.5) == [1.25, 2.0, 3.0, 3.5]
    @test stages(2.1, 2.9) == [2.1, 2.9]
    @test_throws ArgumentError stages(4, 3)
    @test_throws ArgumentError stages(-1, 2)
    @test_throws ArgumentError stages(0, Inf)
    @test_throws ArgumentError stages(NaN, 2)
end

@testset "Explicit workshop stage list" begin
    stages = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)._capture_stages
    @test stages("0, 3, 4") == [0.0, 3.0, 4.0]
    @test stages("  1.25, 3.5  ") == [1.25, 3.5]
    @test stages("4") == [4.0]
    for invalid in ("", " ", "0,", "0,,3", "0, a", "-1, 2", "NaN", "Inf", "3, 2", "1, 1.0")
        @test_throws ArgumentError stages(invalid)
    end
end

@testset "Reference axis and architectural stages" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    path = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
    draft = ext.AxisDraft(read(path), basename(path))
    frames = ext._axis_frames(draft.parameters, [0.0, 1.0, 2.0], UInt64(1))
    @test [length(f.production) for f in frames] == [0, 22, 71]
    @test all(f -> length(f.points) == 2 * length(f.production), frames)
    @test frames[2].points !== frames[3].points
    replay = ext._axis_frames(draft.parameters, [2.0], UInt64(1))
    @test only(replay).points == last(frames).points
    @test only(replay).production == last(frames).production
    leaves = findfirst(p -> p.name == "feuilles", draft.parameters.lateral_productions)
    rest, highlighted, changed = ext._production_segments(last(frames), leaves, ext.BearingPath[])
    @test isempty(changed)
    @test length(highlighted) == 2 * 25
    @test length(rest) == 2 * 46
    # The kernel and the bud-fate panel use the same zero-based destination.
    @test AMAPSim._vigor_destination(2.0, 2.0) + 1 == 5
    @test AMAPSim._vigor_destination(2.0, -6.0) + 1 == 6
    @test AMAPSim._vigor_destination(2.0, -1.0) + 1 == 3
end

@testset "Curve markers preserve FPA editing coordinates" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    spec = only(s for s in ext.RULES if s.index == 115)
    d = ext._new_axis_draft("Point selection")
    d = ext._axis_set_point(ext._axis_set_point(d, 115, 3, 4), 115, 7, 2)
    for mode in 0:2
        curve = ext._axis_set_interpolation(d, 115, mode)
        plot = ext._axis_plot_data(curve, spec)
        @test first.(plot.knots) == [1, 3, 7]
        @test last.(plot.knots) == [1, 4, 2]
        @test length(plot.line) == (mode == 0 ? 5 : 3)
        @test ext._axis_point_state(curve, spec, 3, 1, 1).hits == 1
        preview = ext._axis_point_state(curve, spec, 5, 1, 2)
        @test preview.hits == 0 && preview.value == (mode == 0 ? 4 : 3)
        @test !ext._axis_point_state(curve, spec, 3.5, 1, 3).integer_age
    end
    m = ext.Makie
    fig = m.Figure()
    axis = m.Axis(fig[1, 1]; limits=(0, 8, 0, 5))
    knots = ext._axis_plot_data(d, spec).knots
    # Clicking inside a marker selects its exact stored age. In the space
    # between markers the FPA coordinate is rounded to a whole-number age.
    click = (px=m.project(axis.scene, knots[2]), data=(5.1, 3.9))
    @test ext._axis_picked_age(axis, click, knots) == 3
    @test ext._axis_picked_age(axis, (px=(-10_000, -10_000), data=(4.7, 2)), knots) == 5
end
