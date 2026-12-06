using AMAPSim, Test

@testset "Lateral production selection shared with the simulation" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    fixture = joinpath(@__DIR__, "..", "fixtures", "native_originals", "merisier.fpa")
    draft = ext.Observable{Any}(ext.AxisDraft(read(fixture), "merisier.fpa"))
    selected = ext.Observable(1)
    session = ext.Bonito.Session()
    try
        menu, select_new = ext._lateral_production_selector(session, draft, selected)
        @test first(menu.value[]) == 1
        leaves = 2
        selected[] = leaves
        @test last(menu.value[]) == "feuilles"
        # A newly appended production becomes the first visible option.
        select_new[] = 3
        draft[] = ext._lateral_duplicate(draft[], leaves, "Second leaf cohort")
        @test selected[] == 3 && menu.option_index[] == 1
        selected[] = leaves
        @test first(menu.value[]) == leaves && menu.option_index[] != leaves
        menu.option_index[] = 1
        @test selected[] == 3
        for id in (0, -1)
            selected[] = id
            @test first(menu.value[]) == id
            draft[] = ext._axis_set_point(draft[], 115, 1, 0.3)
            @test selected[] == id && first(menu.value[]) == id
        end
        selected[] = leaves
        @test menu.value[] == (leaves => "feuilles")
        draft[] = ext._new_axis_draft("Unbranched"; with_production=false)
        @test selected[] == 0 && menu.value[] == (0 => "Founding axis")
    finally
        close(session)
    end
end

@testset "Lateral production FPA editing" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    fixture = joinpath(@__DIR__, "..", "fixtures", "native_originals", "merisier.fpa")
    pristine = ext.AxisDraft(read(fixture), "merisier.fpa")
    leaves = findfirst(p -> p.name == "feuilles", pristine.parameters.lateral_productions)
    @test leaves == 2
    fates = (:delayed, :immediate, :traumatic, :cycle_delayed)
    @test length(ext._lateral_rules(:global)) == 10
    @test sort([s.index for f in fates for s in ext._lateral_rules(f)]) == collect(1:55)
    @test_throws ArgumentError ext._lateral_rules(:unknown)

    angle = ext._lateral_parameter(pristine, leaves, 0, :axillary_phase_angle)
    ai = angle.provenance.legacy_index
    angled = ext._lateral_set_point(pristine, ai, 1, nothing, 37)
    @test angled.parameters.legacy[ai].source_values[1] == 37
    @test angled.parameters.legacy[ai].values[1] == 37 * angle.provenance.conversion
    @test ext._lateral_set_point(angled, ai, 1, nothing, 37) === angled
    with_knot = ext._lateral_set_point(angled, ai, 999, nothing, 24)
    @test last(with_knot.parameters.legacy[ai].source_positions) == 999
    @test ext._lateral_drop_point(with_knot, ai, 999, nothing).bytes == angled.bytes
    @test Int(ext._lateral_set_interpolation(angled, ai, nothing, 2).parameters.legacy[ai].interpolation) == 2
    @test_throws ArgumentError ext._lateral_set_point(angled, ai, 1, 1, 37)
    @test_throws ArgumentError ext._lateral_drop_point(angled, ai, 1, 1)
    @test_throws ArgumentError ext._lateral_set_interpolation(angled, ai, 1, 2)
    @test_throws ArgumentError ext._lateral_set_point(angled, 115, 1, nothing, 1)
    @test_throws ArgumentError ext._lateral_parameter(angled, leaves, 0, :immediate_initial_probability)

    surface = ext._lateral_parameter(pristine, leaves, 2, :immediate_initial_probability)
    index = surface.provenance.legacy_index
    spans = ext._axis_token_ranges(pristine.bytes, surface)
    function replace_record(text)
        bytes = vcat(pristine.bytes[1:first(first(spans))-1], codeunits(text),
            pristine.bytes[last(last(spans))+1:end])
        return ext.AxisDraft(bytes, pristine.filename)
    end
    # Independent positional grids, unused dummy fields, fractional source
    # coordinates, preserved numeric spellings, and a blank continuation line.
    record = "1 2 1 77 0 2 1 .2500 4 0.4\r\n\r\n 5.5 9 2 3 1 0.1 3.5\t0.2 7 0.8"
    initial = replace_record(record)
    draft = ext._axis_set_label(initial, 5, "Axe porteur")
    initial_law = draft.parameters.legacy[index]
    @test initial_law.physiological_ages == [0,4]
    @test initial_law.curves[2].positions == [0,2,6]
    @test AMAPSim.valueat(initial_law,2,2) ≈ 0.225
    @test ext._lateral_set_point(draft,index,5,3,0.2) === draft
    updated = ext._lateral_set_point(draft,index,5,3,0.75)
    @test updated.bytes == replace_record(replace(record,"3.5\t0.2"=>"3.5\t0.75")).bytes
    @test updated.parameters.legacy[index].source_dummy_values == [77,9]
    @test updated.labels == draft.labels
    @test draft.bytes == initial.bytes
    @test ext._lateral_parameter(updated,leaves,1,:immediate_initial_probability).provenance.raw_line ==
        ext._lateral_parameter(pristine,leaves,1,:immediate_initial_probability).provenance.raw_line
    @test ext._lateral_parameter(updated,1,2,:immediate_initial_probability).provenance.raw_line ==
        ext._lateral_parameter(pristine,1,2,:immediate_initial_probability).provenance.raw_line
    @test AMAPSim.valueat(updated.parameters.legacy[index],2,2) ≈ 0.5

    with_rank = ext._lateral_set_point(draft,index,1,2,0.5)
    @test with_rank.bytes == replace_record(replace(record,"0 2 1 .2500 4"=>"0 3 1 .2500 2 0.5 4")).bytes
    @test ext._lateral_drop_point(with_rank,index,1,2).bytes == draft.bytes
    extended = ext._lateral_set_point(draft,index,1,6,0.65)
    @test ext._lateral_drop_point(extended,index,1,6).bytes == draft.bytes

    new_age = ext._lateral_set_point(draft,index,3,2,0.75)
    @test new_age.parameters.legacy[index].physiological_ages == [0,2,4]
    @test AMAPSim.valueat(new_age.parameters.legacy[index],2,11) == 0.75
    @test only(new_age.parameters.legacy[index].curves[2].source_positions) == 2
    @test new_age.parameters.legacy[index].curves[2].interpolation == AMAPSim.PreviousStep
    @test new_age.parameters.legacy[index].source_dummy_values == [77,0,9]
    @test_throws ArgumentError ext._lateral_drop_point(new_age,index,3,2)
    deleted_age = ext._lateral_drop_age(new_age,index,3)
    @test AMAPSim.valueat(deleted_age.parameters.legacy[index],2,2) ≈ 0.225
    @test deleted_age.parameters.legacy[index].source_physiological_ages == [1,5.5]
    added_age = ext._lateral_set_point(draft,index,8,7,0.4)
    @test ext._lateral_drop_age(added_age,index,8).bytes == draft.bytes
    first_removed = ext._lateral_drop_age(draft,index,1)
    @test first_removed.parameters.legacy[index].source_physiological_ages == [5.5]
    @test_throws ArgumentError ext._lateral_drop_age(first_removed,index,5)
    @test_throws ArgumentError ext._lateral_drop_age(draft,index,2)
    @test_throws ArgumentError ext._lateral_drop_point(draft,index,1,3)
    @test_throws ArgumentError ext._lateral_set_point(draft,index,1,nothing,0)
    @test_throws ArgumentError ext._lateral_set_point(draft,index,1,0,0)
    @test_throws ArgumentError ext._lateral_set_point(draft,index,0,1,0)
    @test_throws ArgumentError ext._lateral_set_point(draft,index,3,4,NaN)
    @test_throws AMAPSim.LegacyParameterError ext._lateral_set_point(draft,index,3,4,1.1)
    @test_throws AMAPSim.LegacyParameterError ext._lateral_set_point(draft,index,1,4,-0.1)
    ambiguous = replace_record("0 1 1 0 0 2 3.5 0.5 3.8 0.7")
    @test_throws ArgumentError ext._lateral_set_point(ambiguous,index,1,3,0.8)

    ages_step = ext._lateral_set_interpolation(draft,index,nothing,0)
    @test ages_step.bytes == replace_record("0" * record[2:end]).bytes
    @test AMAPSim.valueat(ages_step.parameters.legacy[index],2,2) == 0.25
    ranks_linear = ext._lateral_set_interpolation(draft,index,1,1)
    @test ranks_linear.bytes == replace_record(replace(record,"1 77 0 2"=>"1 77 1 2")).bytes
    @test AMAPSim.valueat(ranks_linear.parameters.legacy[index],0,1) ≈ 0.3
    @test_throws ArgumentError ext._lateral_set_interpolation(draft,index,3,1)
    @test_throws ArgumentError ext._lateral_set_interpolation(draft,index,nothing,5)
    @test ext._axis_read_project(ext._axis_project(new_age)).bytes == new_age.bytes

    # A name starts on the very next physical line after the preceding
    # production's final surface. Removing a wrapped tail must keep that name.
    final_spec = last(AMAPSim.LEGACY_ZONE_SPECS)
    final_law = ext._lateral_parameter(pristine,1,2,final_spec.name)
    final_index = final_law.provenance.legacy_index
    loc = ext._axis_token_ranges(pristine.bytes, final_law)
    function at_boundary(text)
        bytes = vcat(pristine.bytes[1:first(first(loc))-1],codeunits(text),
            pristine.bytes[last(last(loc))+1:end])
        ext.AxisDraft(bytes,"wrapped.fpa")
    end
    single = at_boundary("0 1 1 0 0 1 1 5")
    two = at_boundary("0 2 1 0 0 1 1 5\r\n\r\n 2 0 0 1 1 6")
    @test ext._lateral_drop_age(two,final_index,2).bytes == single.bytes
    two_ranks = at_boundary("0 1 1 0 0 2 1 5\r\n\r\n 2 6")
    @test ext._lateral_drop_point(two_ranks,final_index,1,2).bytes == single.bytes

    # AmapSimEdit writes delayed, immediate, traumatic and cycle-delayed in this order.
    preceding = pristine.parameters.lateral_productions[leaves].global_parameters.bearing_axis_death_influence
    anchor = last(last(ext._axis_token_ranges(pristine.bytes, preceding)))
    raw = String(copy(pristine.bytes))
    flags = match(r"([01])\s+([01])\s+([01])\s+([01])",raw,anchor+1)
    preceding_bytes = pristine.bytes[1:flags.offset-1]
    following_bytes = pristine.bytes[flags.offset+ncodeunits(flags.match):end]
    flags_fixture(line) = vcat(preceding_bytes,codeunits(line),following_bytes)
    flag_draft = ext.AxisDraft(flags_fixture("+0\t0  0 +1"), "flags.fpa")
    for (fate, expected) in ((:delayed,"1\t0  0 +1"),(:traumatic,"+0\t0  1 +1"),
            (:immediate,"+0\t1  0 +1"),(:cycle_delayed,"+0\t0  0 +1"))
        changed = ext._lateral_set_model(flag_draft,leaves,fate,1)
        @test changed.bytes == flags_fixture(expected)
        @test ext._lateral_set_model(changed,leaves,fate,1) === changed
    end
    @test_throws ArgumentError ext._lateral_set_model(flag_draft,leaves,:global,0)
    @test_throws ArgumentError ext._lateral_set_model(flag_draft,leaves,:cycle_delayed,3)
end

@testset "Duplicate a complete lateral production" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    fixture = joinpath(@__DIR__, "..", "fixtures", "native_originals", "merisier.fpa")
    pristine = ext.AxisDraft(read(fixture), "merisier.fpa")
    base = ext._axis_set_label(pristine, 1, "Tronc")
    production_names(d) = getproperty.(d.parameters.lateral_productions, :name)
    names = production_names(base)
    dup_name = "Bourgeons d’été"
    edited = ext._lateral_duplicate(base, 1, " " * dup_name * " ")
    @test edited.filename == base.filename
    @test edited.labels == base.labels
    @test base.bytes == read(fixture)
    @test production_names(base) == names
    @test production_names(edited) == vcat(names, dup_name)
    @test edited.parameters.initialization.lateral_production_count == 3
    original, _, clone = edited.parameters.lateral_productions
    @test original.branching_models == clone.branching_models
    for zone in 0:2
        specs = zone == 0 ? AMAPSim.LEGACY_LATERAL_GLOBAL_SPECS : AMAPSim.LEGACY_ZONE_SPECS
        for spec in specs
            a = ext._lateral_parameter(edited,1,zone,spec.name)
            b = ext._lateral_parameter(edited,3,zone,spec.name)
            @test b.provenance.raw_line == a.provenance.raw_line
            @test b.provenance.legacy_index == a.provenance.legacy_index + 2 * AMAPSim.LEGACY_LATERAL_PARAMETER_COUNT
        end
    end
    prob = ext._lateral_parameter(edited,3,0,:axillary_probability)
    source_prob = ext._lateral_parameter(edited,1,0,:axillary_probability)
    changed_value = 1 - first(prob.source_values)
    modified = ext._lateral_set_point(edited,prob.provenance.legacy_index,1,nothing,changed_value)
    @test first(ext._lateral_parameter(modified,3,0,:axillary_probability).source_values) == changed_value
    @test ext._lateral_parameter(modified,1,0,:axillary_probability).source_values == source_prob.source_values
    @test ext._axis_read_project(ext._axis_project(modified)).bytes == modified.bytes
    @test getproperty.(AMAPSim.read_parameters(IOBuffer(modified.bytes)).lateral_productions,:name) == production_names(edited)

    text = rstrip(replace(String(copy(base.bytes)), "\r\n" => "\n"))
    lines = String.(split(text, '\n'))
    name1 = findfirst(==(names[1]), lines)
    name2 = findfirst(==(names[2]), lines)
    count_line = base.parameters.legacy[8].provenance.line
    for (ending, suffix, which, latin1, new_name) in [
            ("\r\n", "\r\n\r\n\t", 1, true, "Réitération apicale"),
            ("\n", "   ", 2, false, "Feuille β"),
            ("\n", "", 1, false, "Production 3")]
        source = copy(lines)
        source[2] = "Mérisier"
        encode(text) = latin1 ? UInt8[UInt32(c) for c in text] : collect(codeunits(text))
        input = ext.AxisDraft(encode(join(source, ending) * suffix), "source.fpa")
        # Build expected bytes independently, directly from the legacy lines.
        updated = copy(source)
        updated[count_line] = "3"
        body = which == 1 ? source[name1+1:name2-1] : source[name2+1:end]
        if !occursin('\n', suffix)
            updated[end] *= suffix
        end
        expected = encode(join(vcat(updated, new_name, body), ending) * suffix)
        result = ext._lateral_duplicate(input,which,new_name)
        @test result.bytes == expected
        @test last(production_names(result)) == new_name
        @test result.parameters.source.plant_name == "Mérisier"
        if latin1
            @test_throws ArgumentError ext._lateral_duplicate(input,1,"新芽")
        end
    end
    for invalid in ("", "  ", names[1], uppercase(names[2]), "x\ny", "x\ry", "x\0y", "x\u2028y", repeat("é", 128))
        @test_throws ArgumentError ext._lateral_duplicate(base,1,invalid)
    end
    @test_throws ArgumentError ext._lateral_duplicate(base,0,"Copie")
    @test_throws ArgumentError ext._lateral_duplicate(base,3,"Copie")
end

@testset "Merisier $fate two-state calibration" for (fate, slot) in ((:traumatic, 3), (:cycle_delayed, 4))
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    path = joinpath(pkgdir(AMAPSim), "test/fixtures/native_originals/merisier")
    draft = ext._axis_import_cfg(ext.AxisDraft(read(path * ".fpa"), "merisier.fpa"), read(path * ".cfg"))
    draft = ext._set_branch_states(draft, 2, fate, 2)
    for z in 1:2
        law = ext._lateral_parameter(draft, 2, z, Symbol(fate, :_branched_state_probability))
        draft = ext._lateral_set_point(draft, law.provenance.legacy_index, 2, 3, 0.75)
    end
    semi = ext._lateral_set_model(draft, 2, fate, 1)
    @test Int.(collect(semi.parameters.lateral_productions[2].branching_models)) == Int.(1:4 .== slot)
    for z in 1:2
        law = ext._lateral_parameter(semi, 2, z, Symbol(fate, :_unbranched_state_probability))
        @test AMAPSim.valueat(law, 1, 2) == 0.25
    end
end

@testset "Advanced settings preserve merisier calibration" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    path = joinpath(pkgdir(AMAPSim), "test/fixtures/native_originals/merisier")
    original = ext._axis_import_cfg(ext.AxisDraft(read(path * ".fpa"), "merisier.fpa"), read(path * ".cfg"))
    @test isempty(original.simple_productions)
    simple = ext._set_advanced(original, 2, false)
    reopened = ext._axis_read_project(ext._axis_project(simple))
    @test reopened.simple_productions == Set([2])
    effective = ext._effective_branch_draft(reopened)
    @test only(effective.parameters.lateral_productions[2].global_parameters.production_end.source_values) == 999
    restored = ext._set_advanced(reopened, 2, true)
    @test ext._effective_branch_draft(restored).bytes == original.bytes
end
