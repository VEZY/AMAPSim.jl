@testset "Historical replay of the new Qt plant and its unbranched axis" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    replay = HistoricalWorkshopReplay.historical_axis_frames
    stages = collect(0.0:4.0)
    plain = ext._new_axis_draft("Axe isolé"; with_production=false)
    branched = ext._new_axis_draft("Plante Qt")

    # C++ gaspp on the FPA written by AmapSimEdit's new-plant command, seed 1.
    # Removing its LP block and setting gllnghoup to zero leaves the founder.
    single = replay(plain.parameters, stages, UInt64(1); compare_sites=true)
    whole = replay(branched.parameters, stages, UInt64(1); compare_sites=true)
    @test [length(f.production) for f in single] == [0, 1, 2, 3, 4]
    @test [length(f.production) for f in whole] == [0, 1, 3, 6, 10]
    for (stage, frame) in zip(0:4, single)
        @test all(iszero, frame.production)
        @test all(isempty, frame.segment_sites)
        @test sum(values(frame.sites); init=0) == stage
        if stage > 0
            tip = [0.0001 * (stage - 1), 0.0, Float64(stage)]
            @test collect(last(frame.points)) ≈ tip atol=1e-7
        end
    end
    @test [count(==(1), f.production) for f in whole] == [0, 0, 1, 3, 6]
    # Mode 9 shares the bearer-relative rotation of mode 1. Its non-zero
    # insertion angle also displaces the base radially by 40% of the diameter.
    first_branch = only(findall(==(1), whole[3].production))
    @test collect(whole[3].points[2 * first_branch - 1]) ≈ [-0.040000003, 0, 1] atol=1e-6
    @test collect(whole[3].points[2 * first_branch]) ≈ [-0.906025648, 0, 1.499999642] atol=1e-6
    final = only(replay(branched.parameters, [4.0], UInt64(1)))
    @test final.points == last(whole).points
    @test final.production == last(whole).production
end
