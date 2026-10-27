using Test,TOML
push!(LOAD_PATH,joinpath(ROOT,"test"))
using TestItemRunner
amap=TestItemRunner.run_tests(ROOT;verbose=false,filter=ti -> startswith(ti.filename,joinpath(ROOT,"test")*"/") && basename(ti.filename) in ("test-topology.jl","test-status-ownership.jl","test-status-initializer-compilation.jl","test-custom-rng-status.jl","test-native-initiation.jl","test-native-applications.jl","test-axis-owned-traversal.jl","test-growth-intents.jl","test-growth-allocation.jl","test-bud-state-copy.jl","test-branching-ledger.jl","test-cpp-mechanism-regressions.jl","test-organ-lifecycle.jl","test-architecture-model.jl","test-leaf-geometry.jl","test-leaf-abscission.jl","test-geometry-axis-owned.jl","test-lateral-six-geometry.jl","test-primary-insertion-geometry.jl","test-dimension-update-performance.jl"))
function testcounts(set)
    c=Test.get_test_counts(set)
    Dict("passed"=>c.passes+c.cumulative_passes,"failed"=>c.fails+c.cumulative_fails,"errored"=>c.errors+c.cumulative_errors,"broken"=>c.broken+c.cumulative_broken)
end

report=Dict("amap"=>testcounts(amap))
open(joinpath(OUT,"amap-validation.toml"),"w")do io;TOML.print(io,report);end
report
