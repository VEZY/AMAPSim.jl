using AMAPSim,Test,TestItemRunner
r=mktempdir() do directory
 write(joinpath(directory,"Project.toml"),string("name = ",repr("AMAPSim"),Char(10)))
 for file in ("test-status-initializer-compilation.jl","test-status-ownership.jl")
  source=joinpath(pkgdir(AMAPSim),"test",file);target=joinpath(directory,file)
  cp(source,target);@assert read(source)==read(target)
 end
 timed=@timed tests=TestItemRunner.run_tests(directory;verbose=true)
 (;seconds=timed.time,counts=Test.get_test_counts(tests))
end
println("TEST_SECONDS=",r.seconds," COUNTS=",r.counts);flush(stdout)
