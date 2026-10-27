using AMAPSim,TOML
const ROOT=pkgdir(AMAPSim)
const OUT=get(ENV, "AMAPSIM_VALIDATION_OUTPUT", mktempdir())
push!(LOAD_PATH,joinpath(ROOT,"test"))
using TestItemRunner
using Test
try
    global VALIDATION=TestItemRunner.run_tests(ROOT; verbose=false,filter=ti -> basename(ti.filename) in ("test-axis-owned-traversal.jl","test-architecture-model.jl","test-branching-ledger.jl","test-cpp-mechanism-regressions.jl","test-rauh-stage2-final-state.jl","test-merisier-stage2-state-replay.jl"))
    global COUNTS=Test.get_test_counts(VALIDATION)
    open(joinpath(OUT,"validation.toml"),"w") do io
        TOML.print(io,Dict("passed"=>COUNTS.passes+COUNTS.cumulative_passes,"failed"=>COUNTS.fails+COUNTS.cumulative_fails,"errored"=>COUNTS.errors+COUNTS.cumulative_errors,"broken"=>COUNTS.broken+COUNTS.cumulative_broken);sorted=true)
    end
    (:pass, COUNTS)
catch err
    (type=string(typeof(err)), failures=[(source=string(f.source),expression=string(f.orig_expr)) for f in err.errors_and_fails])
end
