@testitem "Makie remains outside the AMAPSim core load path" begin
    using AMAPSim.Modeling
    @test Base.get_extension(AMAPSim, :AMAPSimMakieExt) === nothing
    @test isempty(methods(visualize))
    @test plantviz === AMAPSim.PlantGeom.plantviz
    @test !hasmethod(plantviz, Tuple{AMAPSimTopology})
    @test !hasmethod(plantviz, Tuple{GeneratedPlant})
    @test !any(package_id -> package_id.name == "Makie", keys(Base.loaded_modules))
end
