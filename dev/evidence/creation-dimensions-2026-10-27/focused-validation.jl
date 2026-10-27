using Test,TOML
push!(LOAD_PATH,joinpath(ROOT,"test"));push!(LOAD_PATH,joinpath(pkgdir(PlantSimEngine),"test"))
using TestItemRunner
module FocusedLifecycleValidation
using Test,PlantSimEngine,MultiScaleTreeGraph
result=@testset "Lifecycle snapshot allocation contracts" begin
 include(joinpath(pkgdir(PlantSimEngine),"test/test-lifecycle-snapshot-allocations.jl"))
end
end
function testcounts(set)
 c=Test.get_test_counts(set)
 Dict("passed"=>c.passes+c.cumulative_passes,"failed"=>c.fails+c.cumulative_fails,"errored"=>c.errors+c.cumulative_errors,"broken"=>c.broken+c.cumulative_broken)
end
amap=TestItemRunner.run_tests(ROOT;verbose=false,filter=ti -> startswith(ti.filename,joinpath(ROOT,"test")*"/") && basename(ti.filename) in ("test-dimension-update-performance.jl","test-axis-owned-traversal.jl"))
report=Dict("pse_focused"=>testcounts(FocusedLifecycleValidation.result),"amap_focused"=>testcounts(amap))
open(joinpath(OUT,"focused-validation.toml"),"w")do io;TOML.print(io,report);end
report
