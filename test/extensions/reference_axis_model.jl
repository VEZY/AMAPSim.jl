using AMAPSim, Test

@testset "Reference-axis FPA document" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    fixture = joinpath(@__DIR__, "..", "fixtures", "native_originals", "mod_Rauh.fpa")
    start = ext.AxisDraft(read(fixture), "rauh.fpa")
    length_law = 115
    line = start.parameters.legacy[length_law].provenance.line
    # Mix CRLF, Latin-1, extra blank lines, tabs, fractional source ages and
    # numeric spelling. The only bytes changed on an update are its value.
    lines = split(replace(read(fixture, String), "\r\n" => "\n"), '\n'; keepempty=true)
    function raw_fixture(record)
        content = String.(lines)
        content[2] = "caf@"
        content[line] = record
        encoded = collect(codeunits(join(content, "\r\n")))
        replace!(encoded, UInt8('@') => 0xe9)
        return encoded
    end
    record = "0 3 1 4.00\r\n\r\n 2.5\t5 4 9"
    bytes = raw_fixture(record)
    draft = ext.AxisDraft(bytes, "café.fpa")
    @test draft.parameters.source.plant_name == "café"
    @test draft.bytes !== bytes
    changed = ext._axis_set_point(draft, length_law, 2, 7.5)
    @test changed.bytes == raw_fixture(replace(record, "\t5" => "\t7.5"))
    @test changed.parameters.legacy[length_law].source_values == [4.0, 7.5, 9.0]
    @test changed.parameters.legacy[length_law].source_positions == [1, 2.5, 4]
    @test draft.bytes == bytes
    @test draft.parameters.legacy[length_law].source_values == [4.0, 5.0, 9.0]

    inserted = ext._axis_set_point(draft, length_law, 3, 5.25)
    @test inserted.bytes == raw_fixture("0 4 1 4.00\r\n\r\n 2.5\t5 3 5.25 4 9")
    appended = ext._axis_set_point(inserted, length_law, 5, 11.0)
    @test appended.parameters.legacy[length_law].positions == collect(0:4)
    removed = ext._axis_drop_point(appended, length_law, 2)
    @test removed.parameters.legacy[length_law].source_values == [4, 5.25, 9, 11]
    @test_throws ArgumentError ext._axis_drop_point(removed, length_law, 2)
    @test_throws ArgumentError ext._axis_drop_point(start, 19, 1)
    @test_throws ArgumentError ext._axis_set_point(draft, length_law, 0, 2)
    @test_throws ArgumentError ext._axis_set_point(draft, length_law, 1, NaN)
    @test_throws AMAPSim.LegacyParameterError ext._axis_set_point(draft, length_law, 1, -1)
    @test_throws AMAPSim.LegacyParameterError ext._axis_set_point(draft, 19, 1, 1.1)
    @test_throws ArgumentError ext._axis_set_point(draft, 122, 1, 0.1) # 2D survival surface
    duplicate = ext.AxisDraft(raw_fixture("0 2 1.1 3 1.5 9"), "duplicate.fpa")
    @test_throws ArgumentError ext._axis_set_point(duplicate, length_law, 1, 3.5)
    @test_throws ArgumentError ext._axis_drop_point(duplicate, length_law, 1)
    angle = ext._axis_set_point(draft, 117, 1, 45.0).parameters.legacy[117]
    @test first(angle.source_values) == 45.0
    @test first(angle.values) == 45.0 * angle.provenance.conversion
    for mode in 0:2
        edited = ext._axis_set_interpolation(draft, length_law, mode)
        @test edited.bytes == raw_fixture(replace(record, "0 3" => "$mode 3"; count=1))
        @test Int(edited.parameters.legacy[length_law].interpolation) == mode
    end
    @test_throws ArgumentError ext._axis_set_interpolation(draft, length_law, 3)

    @test_throws ArgumentError ext._axis_set_point(start, 99, 1, 6)
    @test_throws ArgumentError ext._axis_set_point(start, 99, 1, 1.5)
    @test_throws ArgumentError ext._axis_set_point(start, 100, 1, 0.0)
    two_states = ext._axis_set_point(ext._axis_set_point(start, 102, 1, 4.0), 99, 1, 2)
    @test ext._axis_set_point(two_states, 100, 1, 0.0).parameters.legacy[102].values == [4.0]
    @test ext._axis_set_point(two_states, 103, 1, -4).parameters.legacy[103].source_values == [-4.0]

    named = ext._axis_set_label(changed, 2, "Branche plagiotrope")
    @test named.labels == Dict(2 => "Branche plagiotrope")
    @test isempty(changed.labels)
    @test isempty(ext._axis_set_label(named, 2, " ").labels)
    @test_throws ArgumentError ext._axis_set_label(named, -1, "Axe")
    @test_throws ArgumentError ext._axis_set_label(named, 1, "Axe\nAxe")
    project = ext._axis_project(named)
    recovered = ext._axis_read_project(project)
    @test recovered.bytes == changed.bytes
    @test recovered.filename == "café.fpa"
    @test recovered.labels == named.labels
    @test ext._axis_project(recovered) == project
    @test occursin("version = 2", project)
    @test isempty(read_reference_axis_project(IOBuffer(project)).product_symbols)
    @test_throws ArgumentError ext._axis_read_project(replace(project, "version = 2" => "version = 1"))
    @test_throws ArgumentError ext._axis_read_project(replace(project, "[product_symbols]" => "[other]"))
    @test_throws ArgumentError ext._axis_read_project("format = 'other'")
    @test_throws "scene_editor" ext._axis_read_project("format = 'AMAPSim.native_scene'\nschema_version = 1")

    trial = ext._axis_trial_parameters(changed, 7)
    @test trial.initialization.initial_physiological_age == 7
    @test trial.legacy[length_law].source_values == [4.0, 7.5, 9.0]
    @test changed.parameters.initialization.initial_physiological_age == 1
    @test changed.bytes == raw_fixture(replace(record, "\t5" => "\t7.5"))
    @test_throws ArgumentError ext._axis_trial_parameters(changed, 0)

    # Configuration as written by Parameter::v1Conf / v2Conf, including a
    # custom column with a free-form display name after the labels.
    config = """
    #Parameter configuration file Version 2
    0 0 0 1 1 1 1 1 0 0 1 1 1
    1 1 1
    1
    1 0 0 0 0 1 0 0 0 0 0 0 0 0 0
    0
    0 1
    2
    1 Axe de réf@rence
    3 Rameau court
    1
    -1 -1 -1 symbolNumber Numéro du symbole
    """
    config = replace(config, "é" => "@")
    for ver in (1, 2)
        cfg = collect(codeunits(replace(config, "Version 2" => "Version $ver")))
        replace!(cfg, UInt8('@') => 0xe9)
        imported = ext._axis_import_cfg(named, cfg)
        @test imported.labels == Dict(1 => "Axe de référence", 2 => "Branche plagiotrope", 3 => "Rameau court")
        @test imported.bytes == named.bytes
        @test named.labels == Dict(2 => "Branche plagiotrope")
    end
    @test_throws ArgumentError ext._axis_cfg_labels(collect(codeunits("#Parameter configuration file Version 1\n0 0")))
end
