using AMAPSim,Test,TestItemRunner
println("Julia=",VERSION," source=",pathof(AMAPSim)," project=",Base.active_project());flush(stdout)
r=mktempdir() do directory
 write(joinpath(directory,"Project.toml"),string("name = ",repr("AMAPSim"),Char(10)))
 source=joinpath(pkgdir(AMAPSim),"test","test-interpolated-axillary-profile-replay.jl")
 target=joinpath(directory,"test-interpolated-axillary-profile-replay.jl");cp(source,target);@assert read(source)==read(target)
 started=time_ns()
 tests=TestItemRunner.run_tests(directory;verbose=true)
 (;counts=Test.get_test_counts(tests),seconds=(time_ns()-started)/1e9)
end
println("TEST_SECONDS=",r.seconds," COUNTS=",r.counts);flush(stdout)
