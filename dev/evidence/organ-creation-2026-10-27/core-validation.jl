using Test,Dates
push!(LOAD_PATH,joinpath(pkgdir(AMAPSim),"test"))
push!(LOAD_PATH,joinpath(pkgdir(MultiScaleTreeGraph),"test"))
push!(LOAD_PATH,joinpath(pkgdir(PlantSimEngine),"test"))
module MTGValidation
    using Test
    const ROOT=Main.ROOT
    global result=@testset "Complete MTG" begin
        cd(joinpath(pkgdir(Main.MultiScaleTreeGraph),"test")) do
            include(joinpath(pkgdir(Main.MultiScaleTreeGraph),"test/runtests.jl"))
        end
    end
end
module PSEValidation
    using Test,Dates,PlantSimEngine,MultiScaleTreeGraph,Tables,Statistics,PlantMeteo,DataFrames
    using PlantSimEngine.Examples,PlantSimEngine.Diagnostics,PlantSimEngine.EnvironmentAPI
    global result=@testset "Organ creation and lifecycle" begin
        for f in ("test-organ-creation-allocation.jl","test-initial-status-preparation.jl","test-model-status-initialization.jl","test-model-initializers.jl","test-model-status-type-lifecycle.jl","test-selector-candidate-empty-scope.jl","test-model-lifecycle-empty-targets.jl","test-model-newborn-retention.jl")
            include(joinpath(pkgdir(PlantSimEngine),"test",f))
        end
    end
end
using TestItemRunner
amap=TestItemRunner.run_tests(ROOT;verbose=false,filter=ti -> startswith(ti.filename,joinpath(ROOT,"test")*"/") && basename(ti.filename) in ("test-topology.jl","test-status-ownership.jl","test-status-initializer-compilation.jl","test-custom-rng-status.jl","test-native-initiation.jl","test-native-applications.jl","test-axis-owned-traversal.jl","test-growth-intents.jl","test-growth-allocation.jl","test-bud-state-copy.jl","test-branching-ledger.jl","test-cpp-mechanism-regressions.jl","test-organ-lifecycle.jl","test-architecture-model.jl"))
function testcounts(set)
    c=Test.get_test_counts(set)
    Dict("passed"=>c.passes+c.cumulative_passes,"failed"=>c.fails+c.cumulative_fails,"errored"=>c.errors+c.cumulative_errors,"broken"=>c.broken+c.cumulative_broken)
end
report=Dict("mtg"=>testcounts(MTGValidation.result),"pse"=>testcounts(PSEValidation.result),"amap"=>testcounts(amap))
open(joinpath(OUT,"core-validation.toml"),"w")do io;TOML.print(io,report);end
report
