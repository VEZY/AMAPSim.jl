using Test,Dates,PlantSimEngine,MultiScaleTreeGraph,TOML
push!(LOAD_PATH,joinpath(ROOT,"test"))
push!(LOAD_PATH,joinpath(pkgdir(PlantSimEngine),"test"))
module StatusValidation
using Test,Dates,PlantSimEngine,MultiScaleTreeGraph,Tables,DataFrames,Statistics,PlantMeteo
using PlantSimEngine.Examples,PlantSimEngine.Diagnostics,PlantSimEngine.EnvironmentAPI
result=@testset "Status assembly and lifecycle" begin
    for file in ("test-Status.jl","test-organ-status-assembly.jl","test-organ-creation-allocation.jl","test-unified-model-object-api.jl","test-model-object-id.jl","test-initial-status-preparation.jl","test-model-status-type-lifecycle.jl","test-model-newborn-retention.jl")
        @info "Status validation" file
        include(joinpath(pkgdir(PlantSimEngine),"test",file))
    end
end
end
c=Test.get_test_counts(StatusValidation.result)
report=Dict("passed"=>c.passes+c.cumulative_passes,"failed"=>c.fails+c.cumulative_fails,"errored"=>c.errors+c.cumulative_errors)
open(joinpath(OUT,"retained-tests.toml"),"w") do io;TOML.print(io,report);end
report
