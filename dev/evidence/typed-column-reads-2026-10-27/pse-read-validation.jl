using Test,Dates,TOML
module PSEReadValidation
using Test,Dates,PlantSimEngine,MultiScaleTreeGraph,Tables,DataFrames,Statistics,PlantMeteo
using PlantSimEngine.Examples,PlantSimEngine.Diagnostics,PlantSimEngine.EnvironmentAPI
result=@testset "PSE metadata and organ read regressions" begin
 for file in ("test-organ-creation-allocation.jl","test-lifecycle-snapshot-allocations.jl","test-model-object-id.jl","test-initial-status-preparation.jl","test-model-status-type-lifecycle.jl")
  include(joinpath(pkgdir(PlantSimEngine),"test",file))
 end
end
end
report=Dict("pse"=>testcounts(PSEReadValidation.result))
open(joinpath(OUT,"pse-validation.toml"),"w")do io;TOML.print(io,report);end
report
