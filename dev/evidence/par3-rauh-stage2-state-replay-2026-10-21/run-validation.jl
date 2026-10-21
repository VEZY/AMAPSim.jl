using AMAPSim,Test,TestItemRunner
println("Julia=",VERSION," source=",pathof(AMAPSim)," project=",Base.active_project());flush(stdout)
println("TestItemRunner=",Base.pkgversion(TestItemRunner));flush(stdout)
files=["test-rauh-stage2-state-replay.jl", "test-rauh-stage2-final-state.jl", "test-rauh-stage2-extended-profile-replay.jl", "test-rauh-stage2-profile-replay.jl", "test-categorical-profile-replay.jl", "test-interpolated-axillary-profile-replay.jl", "test-stage2-profile-replay.jl"]
r=mktempdir() do directory
 write(joinpath(directory,"Project.toml"),string("name = ",repr("AMAPSim"),Char(10)))
 for file in files
  source=joinpath(pkgdir(AMAPSim),"test",file)
  target=joinpath(directory,file);cp(source,target);@assert read(source)==read(target)
 end
 started=time_ns()
 tests=TestItemRunner.run_tests(directory;verbose=true)
 (;counts=Test.get_test_counts(tests),seconds=(time_ns()-started)/1e9)
end
println("TEST_SECONDS=",r.seconds," COUNTS=",r.counts);flush(stdout)
