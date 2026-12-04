using SHA

@testset "Create a plant and add a fresh production" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    new = ext._new_axis_draft("AMAPsimPlant")
    # Independent File > New reference: execute the archived V2 writer branches
    # with clearParam's numeric widget values, including the Float32 diameter.
    @test bytes2hex(sha256(new.bytes)) == "70e41e53510bd8893e43f78e61afe98e886389185c1e290bbb38f3c8bc098a0f"
    @test new.filename == "AMAPsimPlant.fpa"
    @test new.parameters.source.plant_name == "AMAPsimPlant"
    lp = only(new.parameters.lateral_productions)
    @test lp.name == "LP1"
    @test only(lp.global_parameters.axillary_probability.source_values) == 1
    @test new.parameters.legacy[73].source_values == [9]
    @test new.parameters.legacy[117].source_values == [0,60]
    @test new.parameters.legacy[116].source_values ≈ [Float64(0.1f0)]
    @test AMAPSim.valueat(lp.zones[1].branching.delayed_initial_state_1_probability, 0, 0) == 1
    @test AMAPSim.valueat(lp.zones[2].branching.delayed_initial_state_1_probability, 0, 0) == 0

    bare = ext._new_axis_draft("AMAPsimPlant"; with_production=false)
    @test isempty(bare.parameters.lateral_productions)
    @test length(new.parameters.legacy) - length(bare.parameters.legacy) == 120
    @test all(i -> bare.parameters.legacy[i].provenance.raw_line == new.parameters.legacy[i].provenance.raw_line,
        (s.index for s in AMAPSim.LEGACY_AXIS_SPECS))
    added = ext._add_lateral(bare, "LP1")
    # A freshly constructed Qt LP widget differs from the reset first LP.
    @test bytes2hex(sha256(added.bytes)) == "d5a6b1329a71b87cf3b938a34ff14523be9f44fc4f9b8e3ed0a41be74c21dc3e"
    @test only(only(added.parameters.lateral_productions).global_parameters.axillary_probability.source_values) == 0
    @test isempty(added.product_symbols)
    @test isempty(bare.parameters.lateral_productions)

    custom = ext._new_axis_draft("  Mon érable  "; initial_age=3)
    @test custom.parameters.source.plant_name == "Mon érable"
    @test custom.filename == "Mon érable.fpa"
    @test ext._new_axis_draft("NUL").filename == "plant.fpa"
    @test custom.parameters.initialization.initial_physiological_age == 3
    @test custom.parameters.legacy[117].source_values == [0, 60, 0]
    @test AMAPSim.read_parameters(IOBuffer(custom.bytes)).source.plant_name == "Mon érable"
    @test_throws ArgumentError ext._new_axis_draft("")
    @test_throws ArgumentError ext._new_axis_draft("A\nB")
    @test_throws ArgumentError ext._new_axis_draft(repeat("é", 128))
    @test_throws ArgumentError ext._new_axis_draft("A"; initial_age=0)
    @test_throws ArgumentError ext._new_axis_draft("A"; initial_age=10000)

    labeled = ext._axis_set_role(ext._axis_set_label(new, 1, "Jeune"), 1, :Leaf)
    extended = ext._add_lateral(labeled, "Latérale")
    @test extended.product_symbols == Dict(1 => :Leaf)
    @test extended.labels == Dict(1 => "Jeune")
    @test ext._axis_read_project(ext._axis_project(extended)).bytes == extended.bytes
    @test ext._lateral_duplicate(extended, 1, "Copie").product_symbols == Dict(1=>:Leaf, 3=>:Leaf)
    @test_throws ArgumentError ext._add_lateral(extended, " LATÉRALE ")

    # Imported Latin-1, CRLF and trailing whitespace survive appending a block.
    text = replace(String(copy(new.bytes)), "AMAPsimPlant" => "Érable", "\n" => "\r\n") * " \r\n"
    source = ext.AxisDraft(UInt8[UInt32(c) for c in text], "erable.fpa")
    saved = ext._add_lateral(source, "Épi")
    @test !isvalid(String(copy(saved.bytes)))
    @test endswith(String(copy(saved.bytes)), "\r\n \r\n")
    @test !occursin(r"(?<!\r)\n", AMAPSim._decode_legacy_text(saved.bytes))
    @test [p.name for p in saved.parameters.lateral_productions] == ["LP1", "Épi"]
    @test_throws ArgumentError ext._add_lateral(source, "Tige 🌱")

    for (template, expected_name) in ((source, "Hêtre"), (labeled, "Érable 🌱"))
        raw = copy(template.bytes)
        t = ext._axis_set_role(ext._axis_set_label(template, 2, "Couronne"), 1, :Leaf)
        cloned = ext._axis_from_template(t, expected_name)
        @test cloned.filename == cloned.parameters.source.path == expected_name * ".fpa"
        @test cloned.parameters.source.plant_name == expected_name
        @test cloned.parameters.source.sha256 == bytes2hex(sha256(cloned.bytes))
        @test t.labels == cloned.labels && t.labels !== cloned.labels
        @test t.product_symbols == cloned.product_symbols && t.product_symbols !== cloned.product_symbols
        @test t.bytes == raw
        before, after = ext._plant_name_span(raw), ext._plant_name_span(cloned.bytes)
        @test raw[1:first(before)-1] == cloned.bytes[1:first(after)-1]
        @test raw[last(before)+1:end] == cloned.bytes[last(after)+1:end]
        reopened = ext._axis_read_project(ext._axis_project(cloned))
        @test reopened.bytes == cloned.bytes && reopened.product_symbols == t.product_symbols && reopened.labels == t.labels
    end
    @test_throws ArgumentError ext._axis_from_template(source, "Mélèze 🌱")
    @test_throws ArgumentError ext._axis_from_template(source, "A\nB")
    @test_throws ArgumentError ext._axis_from_template(source, repeat("x", 254))  # CR also counts for C++ getline
    utf8bom = vcat(UInt8[0xef,0xbb,0xbf], codeunits(replace(String(copy(labeled.bytes)), "\n" => "\r\n")))
    bom_template = ext.AxisDraft(utf8bom, "bom.fpa")
    renamed = ext._axis_from_template(bom_template, "Hêtre")
    @test renamed.bytes == codeunits(replace(String(copy(utf8bom)), "\r\nAMAPsimPlant\r\n" => "\r\nHêtre\r\n"))

    # New production on a bare axis. At FPA age 1, enabling only axillary
    # probability emits delayed type-1 branches in the preformed zone.
    function realization(draft)
        p = AMAPSim.generate_plant(draft.parameters; stage=3, seed=1)
        axes = filter(r -> r.symbol === :Axis, AMAPSim.snapshot_table(p;
            attributes=(:BranchingType, :BearerAxisInternodeIndex)))
        return (length(AMAPSim.geometry_table(p; require_geometry=false)),
            [(r.attr_BranchingType, r.attr_BearerAxisInternodeIndex) for r in axes])
    end
    @test realization(bare) == realization(added) == (3, [(nothing,nothing)])
    whorl = ext._lateral_parameter(added, 1, 0, :axillary_probability)
    active = ext._lateral_set_point(added, whorl.provenance.legacy_index, 1, nothing, 1)
    @test realization(active) == (6, [(nothing,nothing), ("delayed_type_1",1),
        ("delayed_type_1",2), ("delayed_type_1",3)])
    initial = ext._lateral_parameter(active, 1, 1, :immediate_initial_probability)
    immediate = ext._lateral_set_point(active, initial.provenance.legacy_index, 1, 1, 1)
    @test realization(immediate) == (9, [(nothing,nothing), ("immediate",1),
        ("immediate",2), ("immediate",3)])
end

@testset "Remove a production and renumber its successors" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    path = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
    original = ext._axis_set_role(ext._axis_open_local(path), 2, :Leaf)
    reduced = ext._lateral_remove(original, 1)
    @test reduced.parameters.initialization.lateral_production_count == 1
    @test only(reduced.parameters.lateral_productions).name == original.parameters.lateral_productions[2].name
    @test reduced.product_symbols == Dict(1 => :Leaf)
    @test all(i -> reduced.parameters.legacy[127+i].provenance.raw_line ==
                   original.parameters.legacy[247+i].provenance.raw_line, 1:120)
    @test ext._axis_read_project(ext._axis_project(reduced)).product_symbols == reduced.product_symbols
    @test !isempty(only(HistoricalWorkshopReplay.historical_axis_frames(reduced.parameters, [2.0], 1)).points)
    bare = ext._lateral_remove(reduced, 1)
    @test isempty(bare.parameters.lateral_productions) && isempty(bare.product_symbols)
    @test_throws ArgumentError ext._lateral_remove(bare, 1)
end
