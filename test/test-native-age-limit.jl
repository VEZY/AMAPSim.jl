@testitem "Native maximum physiological age follows the C++ integer boundary" begin
    using TOML
    include(joinpath(@__DIR__,"native_original_checks.jl"))
    fixture=NativeOriginalFixtures
    references=TOML.parsefile(joinpath(fixture.FIXTURES,"age_boundary.toml"))
    for reference in references["cases"]
        @testset "$(reference["name"])" begin
            model=fixture.Arena.simulate(joinpath(fixture.FIXTURES,reference["input"]),
                reference["stage"];seed=1,geometry=false)
            observed=fixture.Arena.observations(model)
            @test observed["counts"]["axes"]==reference["axes"]
            @test observed["counts"]["realized"]==reference["organs"]
            @test observed["last_event_time"]==reference["last_event_time"]
            paths=fixture.paths(observed["axes"])
            @test fixture.axis_digest(observed["axes"],paths)==reference["axis_sha256"]
            @test !model.plant.geometry_complete
        end
    end
end

@testitem "The public FPA path applies the same physiological age boundary" begin
    using TOML
    dir = joinpath(@__DIR__, "fixtures", "native_originals")
    cases = TOML.parsefile(joinpath(dir, "age_boundary.toml"))["cases"]
    expected = only(c for c in cases if c["name"] == "fractional-maximum-age")
    parameters = read_parameters(joinpath(dir, expected["input"]))
    curve = parameters.axis.topology.maximum_axis_physiological_age
    tree = generate_plant(parameters; stage=Int(expected["stage"]), seed=1)
    @test AMAPSim.valueat(curve, 0) == 3.5
    @test only(summary_table(tree)).axis_count == expected["axes"]
    @test length(geometry_table(tree; require_geometry=false)) == expected["organs"]
    @test last(event_table(tree)).time == expected["last_event_time"]
end

@testitem "Only FPA age limits are truncated after interpolation" begin
    using AMAPSim: ParameterCurve, _axis_age_limit, valueat
    path = joinpath(@__DIR__, "fixtures", "native_originals", "fractional-maximum-age-v2.fpa")
    # As in the workshop, edit the FPA record and read the updated bytes.
    original = read_parameters(path).axis.topology.maximum_axis_physiological_age
    record = original.provenance.raw_line
    edited = replace(read(path, String), record => "1 2 1 2.75 3 3.75"; count=1)
    curve = read_parameters(IOBuffer(edited)).axis.topology.maximum_axis_physiological_age
    @test valueat(curve, 1) == 3.25
    @test _axis_age_limit(curve, 1) == 3
    @test curve.values == [2.75, 3.75]

    provenance = curve.provenance
    @test _axis_age_limit(ParameterCurve([0], [12000.2]; provenance), 0) == 9999
    @test_throws DomainError _axis_age_limit(ParameterCurve([0], [-0.1]; provenance), 0)
    @test _axis_age_limit(ParameterCurve([0], [3.5]), 0) == 3.5
    @test _axis_age_limit(ParameterCurve([0], [12000.2]), 0) == 12000.2
end
