using AMAPSim,Test,TestItemRunner
const testfile=joinpath(@__DIR__,"test-geometry-view-attributes.jl")
const started=time_ns()
result=mktempdir() do dir
    write(joinpath(dir,"Project.toml"),"name = \"AMAPSim\"\n")
    cp(testfile,joinpath(dir,basename(testfile)))
    TestItemRunner.run_tests(dir;verbose=true)
end
println("BASELINE_VIEW_TESTS_COMPLETE counts=",Test.get_test_counts(result)," seconds=",(time_ns()-started)/1e9)
