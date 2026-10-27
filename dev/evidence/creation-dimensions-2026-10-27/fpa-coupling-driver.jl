using Test,AMAPSim,PlantSimEngine,PlantGeom,ArchimedLight,TOML
include(joinpath(ROOT,"examples/ecophysiology/test/fpa_runtests.jl"))
result=FpaCouplingValidation.run_tests()
@assert Base.get_extension(ArchimedLight,:ArchimedLightPlantSimEngineExt)!==nothing
@assert Base.get_extension(PlantGeom,:PlantGeomPlantSimEngineExt)!==nothing
report=Dict("fpa_coupled"=>testcounts(result))
open(joinpath(OUT,"fpa-coupling-validation.toml"),"w")do io;TOML.print(io,report);end
report
