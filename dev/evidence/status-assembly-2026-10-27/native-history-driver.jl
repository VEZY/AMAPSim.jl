using Test, AMAPSim, ArchimedLight, PlantGeom, PlantSimEngine, TOML

result=@testset "Native coupled histories" begin
    include(joinpath(ROOT,"examples/ecophysiology/test/native_history_runtests.jl"))
end
@assert Base.get_extension(ArchimedLight,:ArchimedLightPlantSimEngineExt)!==nothing
@assert Base.get_extension(PlantGeom,:PlantGeomPlantSimEngineExt)!==nothing
history_counts=Test.get_test_counts(result)
report=Dict("passed"=>history_counts.passes+history_counts.cumulative_passes,"failed"=>history_counts.fails+history_counts.cumulative_fails,"errored"=>history_counts.errors+history_counts.cumulative_errors)
open(joinpath(OUT,"native-history-validation.toml"),"w")do io;TOML.print(io,report);end
report
