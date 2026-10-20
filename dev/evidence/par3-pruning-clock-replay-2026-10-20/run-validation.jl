using AMAPSim,Test,TestItemRunner
println("Julia=",VERSION," source=",pathof(AMAPSim)," project=",Base.active_project());flush(stdout)
println("TestItemRunner=",Base.pkgversion(TestItemRunner));flush(stdout)
files=["test-stage2-profile-replay.jl", "test-pruning-clock-rounding.jl", "test-architecture-model.jl", "test-cpp-mechanism-regressions.jl", "test-reference-fixtures.jl", "test-event-queue.jl"]
whole_files=Set(["test-stage2-profile-replay.jl","test-pruning-clock-rounding.jl","test-event-queue.jl"])
selected_names=Set(["Delayed Markov branching scans a completed growth unit", "Apical growth ends at the configured growth-unit limit", "Total pruning removes an ended axis and cancels descendant events", "Progressive pruning removes terminal growth units before the axis", "Progressive pruning refreshes surviving canonical axis counts", "Floating apical windows prune branches and pending events", "Same-time fatal pruning consumes the selected event exactly once", "Synthetic progressive-pruning fixture removes growth units then the axis", "Synthetic mortality fixture prunes the dead axis at the same time"])
r=mktempdir() do directory
 write(joinpath(directory,"Project.toml"),string("name = ",repr("AMAPSim"),Char(10)))
 for file in files
  source=joinpath(pkgdir(AMAPSim),"test",file)
  target=joinpath(directory,file);cp(source,target);@assert read(source)==read(target)
 end
 started=time_ns()
 tests=TestItemRunner.run_tests(directory;verbose=true,
  filter=ti -> basename(ti.filename) in whole_files || ti.name in selected_names)
 (;counts=Test.get_test_counts(tests),seconds=(time_ns()-started)/1e9)
end
println("TEST_SECONDS=",r.seconds," COUNTS=",r.counts);flush(stdout)
