using AMAPSim, Bonito, Test

@testset "Branch calibration from the historical Branch pages" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    path = joinpath(@__DIR__, "..", "fixtures", "native_originals", "merisier.fpa")
    start = ext.AxisDraft(read(path), basename(path))
    branches = ext._BRANCH_STEPS
    @test [s.title for s in branches] == ["Shape", "Insertion", "Dimension and pruning",
        "Proleptic dormancy", "Sympodial growth"]
    expected_ids = ((75, 76, 77, 78, 79), (73, 117, 118, 88, 87, 86, 80),
        (15, 119, 27, 26, 122, 120, 121, 96), (22, 21, 25, 23, 24, 20), (29, 30, 74, 93, 92))
    for (step, expected) in zip(branches, expected_ids)
        @test Tuple(i for (_, group) in step.groups for i in group) == expected
        @test all(i -> haskey(ext._BRANCH_RULE_NAMES, i), expected)
        submit, open = Observable{Any}(nothing), Observable{Any}(nothing)
        @test !isnothing(ext._branch_laws(start, step, 2, 1, submit, open))
    end
    @test start.parameters.legacy[122] isa AMAPSim.ParameterSurface
    @test ext._BRANCH_CHOICES[27] == ("Growth unit", "Growth cycle", "Whole axis")
    @test ext._BRANCH_CHOICES[73][7] == "Heliotropic"  # FPA code 6
    @test occursin("light direction", ext._BRANCH_CHOICES[73][9])
    d = start
    for (i, code) in ((20, 0), (26, 1), (27, 2), (73, 6), (29, -0.75))
        d = ext._axis_set_point(d, i, 2, code)
    end
    reopened = ext.AxisDraft(d.bytes, "reopened.fpa")
    for (i, code) in ((20, 0), (26, 1), (27, 2), (73, 6), (29, -0.75))
        @test ext._growth_value(reopened, i, 2) == code
        @test ext._growth_value(reopened, i, 1) == ext._growth_value(start, i, 1)
    end
    @test reopened.parameters.legacy[117].source_values == start.parameters.legacy[117].source_values
    @test read(path) == start.bytes
    for (i, invalid) in ((20, 2), (26, 0.5), (27, 3), (73, -1), (73, 10), (29, -1.1),
                         (30, 1.1), (76, 1.5), (96, -0.1))
        @test_throws ArgumentError ext._axis_set_point(start, i, 2, invalid)
    end
end

@testset "Branch switches preserve calibration and materialize Qt defaults" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    path = joinpath(@__DIR__, "..", "fixtures", "native_originals", "merisier")
    authored = ext.AxisDraft(read(path * ".fpa"), "merisier.fpa")
    d = ext._axis_import_cfg(authored, read(path * ".cfg"))
    @test isempty(d.disabled_branch_sections)
    d = ext._axis_set_point(d, 78, 3, 35)
    off = ext._with_branch_sections(d, Set(s.key for s in ext._BRANCH_SWITCHES))
    effective = ext._effective_branch_draft(off)
    @test effective.parameters.legacy[78].source_values == [0]
    @test effective.parameters.legacy[86].source_values == [1]
    @test effective.parameters.legacy[121].source_values == [9999]
    @test AMAPSim.valueat(effective.parameters.legacy[122], 10, 4) == 1
    @test effective.parameters.legacy[75].source_values == d.parameters.legacy[75].source_values
    project = ext._axis_project(off)
    restored = ext._axis_read_project(project)
    @test restored.disabled_branch_sections == off.disabled_branch_sections
    @test restored.bytes == d.bytes
    @test AMAPSim.read_reference_axis_project(IOBuffer(project)).parameters.legacy[78].source_values == [0]
    @test ext._effective_branch_draft(ext._with_branch_sections(restored, Set{Symbol}())).bytes == d.bytes
end
