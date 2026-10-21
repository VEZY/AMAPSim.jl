using AMAPSim,Test,TestItemRunner
println("Julia=",VERSION," project=",Base.active_project()," source=",pathof(AMAPSim));flush(stdout)
timed=@timed tests=TestItemRunner.run_tests(pkgdir(AMAPSim);verbose=true)
println("TEST_SECONDS=",timed.time," COUNTS=",Test.get_test_counts(tests));flush(stdout)
