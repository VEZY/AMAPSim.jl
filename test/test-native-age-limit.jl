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
