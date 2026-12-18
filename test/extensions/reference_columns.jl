@testset "Workshop reference-axis columns" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    path = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
    original = ext.AxisDraft(read(path), basename(path))
    angle = only(s for s in ext.RULES if s.index == 117)
    surface = first(s for s in AMAPSim.LEGACY_AXIS_SPECS if s.kind == :surface)
    project = ext._axis_project(original)
    @test !haskey(ext.TOML.parse(project), "reference_columns")
    @test isnothing(ext._axis_read_project(project).reference_columns)
    @test ext._visible_reference_columns(original, angle) == [115, 116, 19, 117]
    @test ext._visible_reference_columns(original, surface) == [115, 116, 19]

    ordered = [116, 117]
    customised = ext._axis_set_columns(original, ordered)
    empty!(ordered)
    @test ext._visible_reference_columns(customised, surface) == [116, 117]
    @test isnothing(original.reference_columns)
    @test customised.bytes == original.bytes
    for candidate in (customised, ext._axis_set_role(customised, 1, :Leaf))
        recovered = ext._axis_read_project(ext._axis_project(candidate))
        @test recovered.reference_columns == [116, 117]
        @test recovered.product_symbols == candidate.product_symbols
        @test recovered.bytes == original.bytes
        @test ext._axis_from_template(recovered, "Cherry trial").reference_columns == [116, 117]
        @test ext._with_drawing(recovered, recovered.drawing).reference_columns == [116, 117]
    end
    named = ext._axis_set_label(customised, 5000, "Crown")
    @test named.reference_columns == [116, 117]
    curves = [named.parameters.legacy[i] for i in named.reference_columns]
    expected_ages = sort!(unique!([5000; curves[1].positions .+ 1; curves[2].positions .+ 1]))
    @test ext._reference_ages(named, curves) == expected_ages
    no_curves = ext._axis_set_columns(named, Int[])
    @test ext._axis_read_project(ext._axis_project(no_curves)).reference_columns == Int[]
    @test ext._reference_ages(no_curves, []) == [5000]
    for indices in ([117, 117], [surface.index], [5], [10000], [true], ["115"], [115.0], 115)
        @test_throws ArgumentError ext._axis_set_columns(original, indices)
        payload = ext.TOML.parse(project)
        payload["reference_columns"] = indices
        @test_throws ArgumentError ext._axis_read_project(sprint(io -> ext.TOML.print(io, payload)))
    end
end

@testset "Merisier CFG calibration table" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    dir = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals")
    d = ext.AxisDraft(read(joinpath(dir, "merisier.fpa")), "merisier.fpa")
    imported = ext._axis_import_cfg(d, read(joinpath(dir, "merisier.cfg")))
    project = ext._axis_project(imported)
    for key in ("automatic", "qt_record")
        payload = ext.TOML.parse(project)
        delete!(first(payload["calibration_columns"]), key)
        @test_throws ArgumentError ext._axis_read_project(sprint(io -> ext.TOML.print(io, payload)))
    end
    for model in (imported, ext._axis_read_project(project))
        columns = model.reference_columns.columns
        @test getproperty.(columns, :production) == [1,1,1,1,2,2]
        @test getproperty.(columns, :zone) == [1,1,2,2,1,2]
        for (c, law) in zip(columns, (:delayed_type_1_minimum_jump, :immediate_minimum_jump,
                :delayed_type_1_minimum_jump, :immediate_minimum_jump, :immediate_minimum_jump, :immediate_minimum_jump))
            @test only(ext._cfg_fields(model,c)) === model.parameters.lateral_productions[c.production].zones[c.zone].branching[law]
        end
    end
    reduced = ext._lateral_remove(imported, 1)
    @test [c.production for c in reduced.reference_columns.columns] == [1,1]
end

@testset "CFG columns follow the current production" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    path = joinpath(pkgdir(AMAPSim), "test/fixtures/native_originals/merisier")
    imported = ext._axis_import_cfg(ext.AxisDraft(read(path*".fpa"), "merisier.fpa"), read(path*".cfg"))
    custom = ext.CFGColumn("Length",0,0,Symbol[],115)
    push!(imported.reference_columns.columns, custom)
    for n in (3,2,3)
        imported = ext._set_branch_states(imported,1,:delayed,n)
        reopened = ext._axis_read_project(ext._axis_project(imported))
        columns = ext._current_cfg_columns(reopened)
        @test last(columns).title == "Length"
        for z in 1:2
            c = only(c for c in columns if c.production == 1 && c.zone == z && endswith(c.title,"-D"))
            laws = [:delayed_type_1_minimum_jump, :delayed_type_2_minimum_jump][1:n-1]
            @test c.laws == laws
            @test ext._cfg_fields(reopened,c) == [ext._lateral_parameter(reopened,1,z,law) for law in laws]
        end
    end
    off = ext._set_zone_enabled(imported,1,1,false)
    @test all(c -> c.production != 1 || c.zone != 1, ext._current_cfg_columns(off))
    @test last(ext._current_cfg_columns(off)).title == "Length"
end
