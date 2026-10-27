using Test, AMAPSim, ArchimedLight, PlantGeom, PlantSimEngine, TOML
const ROOT=pkgdir(AMAPSim)
result=@testset "Native coupled histories" begin
    include(joinpath(ROOT,"examples/ecophysiology/test/native_history_runtests.jl"))
end
@assert Base.get_extension(ArchimedLight,:ArchimedLightPlantSimEngineExt)!==nothing
@assert Base.get_extension(PlantGeom,:PlantGeomPlantSimEngineExt)!==nothing
counts=Test.get_test_counts(result)
(passed=counts.passes+counts.cumulative_passes,failed=counts.fails+counts.cumulative_fails,errored=counts.errors+counts.cumulative_errors)
