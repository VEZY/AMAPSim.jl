using AMAPSim,Test,TestItemRunner
r=mktempdir() do directory
 write(joinpath(directory,"Project.toml"),string("name = ",repr("AMAPSim"),Char(10)))
 source=joinpath(pkgdir(AMAPSim),"test","test-perf2-compilation.jl");target=joinpath(directory,"test-perf2-compilation.jl")
 cp(source,target);@assert read(source)==read(target)
 timed=@timed tests=TestItemRunner.run_tests(directory;verbose=true)
 (;seconds=timed.time,counts=Test.get_test_counts(tests))
end
println("TEST_SECONDS=",r.seconds," COUNTS=",r.counts);flush(stdout)
