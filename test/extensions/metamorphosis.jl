using AMAPSim, Test, Random

@testset "AmapSimEdit bud metamorphosis" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    start = ext._new_axis_draft("Metamorphosis"; with_production=false)
    mode = ext._metamorphosis_mode
    switch_mode = ext._set_metamorphosis_mode
    simple = ext._set_simple_metamorphosis
    semi = ext._set_semi_markov_metamorphosis
    fpa(d) = ext.AxisDraft(d.bytes, d.filename)
    project(d) = ext._axis_read_project(ext._axis_project(d))
    function record(d, i)
        c = d.parameters.legacy[i]
        return (c.interpolation, c.source_positions, c.source_values)
    end
    value(d,i,age) = AMAPSim.valueat(d.parameters.legacy[i], age-1)

    @testset "Linked simple laws and ambiguous FPA files" begin
        @test mode(start) === :simple
        for name in ("merisier", "mod_Rauh")
            path = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", name*".fpa")
            @test mode(ext._axis_open_local(path)) === :simple
        end
        advanced = switch_mode(start,:semi_markov)
        @test advanced.bytes == start.bytes
        @test mode(fpa(advanced)) === :simple
        @test mode(project(advanced)) === :semi_markov
        @test mode(ext._axis_from_template(advanced,"New template")) === :semi_markov
        @test switch_mode(advanced,:semi_markov) === advanced
        @test_throws ArgumentError switch_mode(start,:other)
        # AmapSimEdit's CFG stores the user's tab even when the FPA records
        # are numerically identical. Both supported CFG preambles can disambiguate.
        for version in (1,2), (flag, expected) in ((0,:simple),(1,:semi_markov))
            cfg = "#Parameter configuration file Version $version\n" *
                join(zeros(Int,16)," ") * "\n0\n0\n$flag 1\n0\n0\n"
            annotated = ext._axis_import_cfg(start,collect(codeunits(cfg)))
            @test mode(annotated) === expected
            @test annotated.bytes == start.bytes
        end

        same = simple(start, 5, 1, 1)
        @test same.bytes == start.bytes  # an unchanged displayed value adds no knot
        edited = simple(start, 5, 0.25, 2.5)
        @test record(edited,98) == record(edited,19)
        @test record(edited,101) == record(edited,124)
        @test value(edited,98,1) == 1
        @test value(edited,98,5) == 0.25
        @test value(edited,101,5) == 2.5
        @test mode(fpa(edited)) === :simple
        @test record(ext._axis_set_interpolation(start,19,1),98)[1] == AMAPSim.LinearInterpolation
        with_knot = ext._axis_set_point(start,124,3,1)
        @test record(with_knot,124) == record(with_knot,101)
        dropped = ext._axis_drop_point(edited,19,5)
        @test record(dropped,19) == record(dropped,98)
        for (age, p, k) in ((0,1,1),(1.5,1,1),(1,-1,1),(1,NaN,1),(1,1,-1))
            @test_throws ArgumentError simple(start,age,p,k)
        end
    end

    @testset "Calibrations survive mode switches and project reopening" begin
        # Preserve the physical layout of an imported advanced block during a
        # round trip. Nonmetamorphosis edits must survive that round trip too.
        crlf = replace(String(copy(start.bytes)), r"\r?\n"=>"\r\n")
        base = ext.AxisDraft(collect(codeunits(crlf)),start.filename)
        marked = semi(switch_mode(base,:semi_markov),1,0,1,1,[0,1],[2,-7])
        marked = semi(marked,7,0,1,1,[1,0],[2,-7])
        @test mode(fpa(marked)) === :semi_markov
        @test value(marked,99,1) == value(marked,99,8) == 2
        @test value(marked,103,1) == -7
        five = semi(marked,1,1,0.5,2,[0,0,0,0,1],[0,0,0,0,-12])
        @test value(five,99,1) == value(five,99,8) == 5
        @test value(fpa(five),108,1) == 1
        @test value(fpa(five),109,1) == -12
        selected = switch_mode(marked,:simple)
        @test mode(fpa(selected)) === :simple
        @test only(selected.parameters.legacy[97].source_values) == -1
        @test only(selected.parameters.legacy[110].source_values) == 0
        @test all(i -> only(selected.parameters.legacy[i].source_values) == 0,102:109)
        @test switch_mode(project(selected),:semi_markov).bytes == marked.bytes
        # The FPA stores the active calibration. The project keeps the inactive one.
        @test value(switch_mode(fpa(selected),:semi_markov),99,1) == 1
        edited = ext._axis_set_label(simple(selected,1,0.5,4),7,"Flowering axis")
        restored = switch_mode(project(edited),:semi_markov)
        @test restored.labels[7] == "Flowering axis"
        @test value(restored,19,1) == 0.5
        @test value(restored,124,1) == 4
        @test all(i -> record(restored,i) == record(marked,i),97:110)
        @test record(switch_mode(restored,:simple),98) == record(edited,19)

        varying = ext._axis_set_point(marked,99,7,1)
        update = semi(varying,7,0,0.5,1,[1],[3])
        @test record(update,99) == record(varying,99)
        @test value(update,99,1) == 2
        @test value(update,99,7) == 1
        @test_throws ArgumentError semi(marked,7,0,1,1,[1],[1]) # a zero-weight row at age 1
        # A linear count of 1.5 uses just destination 1. Both integer-age
        # endpoints can have positive weight while an intermediate bud has none.
        between = semi(switch_mode(start,:semi_markov),1,0,1,1,[0,1],[2,3])
        between = ext._axis_set_point(between,100,2,1)
        between = ext._axis_set_point(between,99,2,1)
        @test_throws ArgumentError ext._axis_set_interpolation(between,99,1)
        @test_throws ArgumentError semi(marked,1,0,1,1,[],[])
        @test_throws ArgumentError semi(marked,1,0,1,1,[0,0],[1,2])
        @test_throws ArgumentError semi(marked,1,0,1,1,[1,1],[1])
        @test_throws ArgumentError semi(marked,1,0,1,1,ones(6),ones(6))
        @test_throws ArgumentError semi(marked,1,0,1,1,[1],[Inf])
        @test_throws ArgumentError simple(marked,1,0.5,1)
        @test_throws ArgumentError semi(start,1,0,1,1,[1],[1])
    end

    @testset "Six growth units against the C++ meristem" begin
        # In gaspp, law 94 was set to a linear age ruler so each internode's
        # length in cm independently reports its growth unit's one-based age.
        # Single-axis Qt defaults, horizon 6, seed 1 and simplification 0/0.
        ruler = ext._axis_surface_edit(start,94,
            ext._axis_surface_state(start.parameters.legacy[94],201,1),"point",201,0)
        ruler = ext._axis_surface_edit(ruler,94,nothing,"outer",nothing,1)
        def = switch_mode(ruler,:semi_markov)
        marked = semi(semi(def,1,0,1,1,[0,1],[2,-7]),7,0,1,1,[1,0],[2,-7])
        for (d, expected) in (
            (simple(ruler,1,0,2), [1,1,1,1,1,1]),
            (simple(ruler,1,0.25,2), [1,1,3,5,5,7]),
            (simple(ruler,1,1,2), [1,3,5,7,9,11]),
            (marked, [1,7,9,11,13,15]),
        )
            frame = only(HistoricalWorkshopReplay.historical_axis_frames(fpa(d).parameters,[6.0],1))
            @test getfield.(frame.sources,:surface_age) == expected
            lengths = [sqrt(sum(abs2,frame.points[2i] - frame.points[2i-1])) for i in eachindex(frame.sources)]
            @test lengths ≈ expected
        end
        frozen = simple(ruler,1,0,2).parameters
        state = AMAPSim.initial_vigor_state(Random.Xoshiro(1),frozen)
        @test state.remaining_growth_units == 5000
        @test AMAPSim.advance_vigor(Random.Xoshiro(1),frozen,state).next_reference_age == 0
        frame = only(ext._axis_frames(frozen,[6.0],1))
        @test !isempty(frame.sources)
        @test all(s -> s.surface_age == 1, frame.sources)
    end
end
