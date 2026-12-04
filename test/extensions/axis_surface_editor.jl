using AMAPSim, Test

@testset "Reference axis positional laws" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    path = joinpath(@__DIR__, "..", "fixtures", "native_originals", "merisier.fpa")
    original = ext.AxisDraft(read(path), "merisier.fpa")
    @test sort(first.(ext._AXIS_SURFACES)) ==
        sort([s.index for s in AMAPSim.LEGACY_AXIS_SPECS if s.kind == :surface])

    # The two rows deliberately have different grids, interpolation modes,
    # nonzero legacy placeholders and a line break inside the FPA record.
    span = ext._axis_token_ranges(original.bytes, original.parameters.legacy[94])
    prefix = original.bytes[1:first(first(span))-1]
    suffix = original.bytes[last(last(span))+1:end]
    record = "1 2 1 77 0 2 1 .25 4 .5\r\n 5 9 2 3 1 .5 3 .75 7 1.0"
    wrapped = ext.AxisDraft(vcat(prefix, codeunits(record), suffix), original.filename)
    s = wrapped.parameters.legacy[94]
    state(d, i, age, rank) = ext._axis_surface_state(d.parameters.legacy[i], age, rank)
    edit(d, i, a, r, action; value=nothing, mode=0) =
        ext._axis_surface_edit(d, i, state(d,i,a,r), action, value, mode)

    @test state(wrapped,94,5,3).value == 0.75
    middle = state(wrapped,94,3,3)
    @test middle.value == 0.5
    @test isnothing(middle.inner) && middle.editable && middle.hits == 0
    fractional = state(wrapped,94,3.5,2.5)
    @test !fractional.editable && fractional.value == AMAPSim.valueat(s,2.5,1.5)
    @test_throws ArgumentError edit(wrapped,94,3.5,2.5,"point"; value=0.8)
    @test isnothing(state(wrapped,94,0,1).value)
    @test isnothing(state(wrapped,94,1,NaN).value)
    for orientation in (:age,:position)
        cut = ext._slice_plot_data(s,3.5,2.5,orientation)
        @test only(cut.cursor)[2] == fractional.value
        @test only(cut.cursor)[1] == (orientation == :age ? 3.5 : 2.5)
        @test isempty(cut.knots)
    end
    @test first.(ext._slice_plot_data(s,1,2,:position).knots) == [1,4]
    line = ext._slice_plot_data(s,1,2,:position).line
    @test any(p -> p[1] == 4 && p[2] == 0.25, line)
    @test any(p -> p[1] == 4 && p[2] == 0.5, line)

    changed = edit(wrapped,94,5,3,"point"; value=0.9)
    @test changed.bytes == vcat(prefix, codeunits(replace(record,"3 .75"=>"3 0.9")), suffix)
    inserted = edit(wrapped,94,3,2,"point"; value=1.5)
    @test inserted.parameters.legacy[94].source_dummy_values == [77,0,9]
    @test state(inserted,94,3,20).value == 1.5
    removed = edit(inserted,94,3,2,"slice")
    @test removed.parameters.legacy[94].source_physiological_ages == [1,5]
    @test removed.parameters.legacy[94].source_dummy_values == [77,9]
    @test state(removed,94,3,3).value == middle.value
    extra_point = edit(inserted,94,3,4,"point"; value=2.5)
    @test edit(extra_point,94,3,4,"remove").bytes == inserted.bytes
    @test_throws ArgumentError edit(inserted,94,3,2,"remove")
    @test_throws ArgumentError edit(wrapped,94,2,1,"inner"; mode=1)
    @test_throws ArgumentError edit(wrapped,94,1,1,"point"; value=-0.01)
    @test_throws ArgumentError edit(wrapped,122,1,1,"point"; value=1.01)
    for mode in 0:2
        outer = edit(wrapped,94,3,2,"outer"; mode)
        @test Int(outer.parameters.legacy[94].interpolation) == mode
        inner = edit(wrapped,94,1,2,"inner"; mode)
        @test state(inner,94,1,2).value ≈ (mode == 0 ? 0.25 : 1/3)
    end

    for (index, v) in ((94,1.5),(95,0.75),(122,0.25))
        modified = edit(original,index,3,4,"point"; value=v)
        fpa = AMAPSim.read_parameters(IOBuffer(modified.bytes))
        @test AMAPSim.valueat(fpa.legacy[index],2,3) == v
        @test ext._axis_read_project(ext._axis_project(modified)).bytes == modified.bytes
        if index != 122
            at_age = fpa.axis.geometry
            dims = AMAPSim.internode_dimensions(at_age,0,2,3,0)
            baseline = edit(modified,index,3,4,"point"; value=1)
            other = AMAPSim.internode_dimensions(baseline.parameters.axis.geometry,0,2,3,0)
            which = index == 94 ? :length : :diameter
            @test getproperty(dims,which) ≈ getproperty(other,which)*v
        end
    end
    for (direction_code, expected_origin) in ((0,"base"), (1,"tip"))
        d = ext._axis_set_point(original,82,1,direction_code)
        @test occursin("from the $expected_origin",ext._axis_position_description(d,94,1))
        @test occursin("from the base",ext._axis_position_description(d,122,1))
    end

    # Navigation from an inspected organ must accept interpolated coordinates.
    # Saving that age as a control slice changes the inner mode from absent to
    # present while the same Bonito panel is mounted.
    session = ext.Bonito.Session()
    try
        draft = ext.Observable{Any}(wrapped)
        err = ext.Observable("")
        _, open_surface = ext._axis_surface_panel(session, draft, err)
        @test_nowarn begin
            open_surface(94, 3, 2)
            draft[] = inserted
            open_surface(122, 3.5, 2.5)
        end
        @test isempty(err[])
    finally
        close(session)
    end
end
