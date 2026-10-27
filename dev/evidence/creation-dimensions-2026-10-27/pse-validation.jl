using Test,Dates,TOML
push!(LOAD_PATH,joinpath(ROOT,"test"));push!(LOAD_PATH,joinpath(pkgdir(PlantSimEngine),"test"))
module PSELifecycleValidation
using Test,Dates,PlantSimEngine,MultiScaleTreeGraph,Tables,DataFrames,Statistics,PlantMeteo
using PlantSimEngine.Examples,PlantSimEngine.Diagnostics,PlantSimEngine.EnvironmentAPI
result=@testset "Creation topology and lifecycle regressions" begin
 for file in ("test-organ-creation-allocation.jl","test-unified-model-object-api.jl","test-model-object-id.jl","test-initial-status-preparation.jl","test-model-status-type-lifecycle.jl","test-model-newborn-retention.jl","test-model-api-stabilization.jl","test-model-lifecycle-empty-targets.jl","test-selector-candidate-empty-scope.jl")
  @info "PSE lifecycle validation" file
  include(joinpath(pkgdir(PlantSimEngine),"test",file))
 end
end
end
report=Dict("pse"=>testcounts(PSELifecycleValidation.result))
open(joinpath(OUT,"pse-validation.toml"),"w")do io;TOML.print(io,report);end
report
