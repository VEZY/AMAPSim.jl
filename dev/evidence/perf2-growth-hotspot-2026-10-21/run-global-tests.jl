# Run only as a Kaimon-controlled child. The caller owns the hard deadline.
# The factory returns the exact default testset type; it only adds progress I/O.
const GLOBAL_TEST_STARTED_NS = time_ns()
const GLOBAL_TEST_INDEX = Ref(0)
const GLOBAL_TEST_CURRENT = Ref("")
println("GLOBAL_TEST_BOOT epoch_seconds=",time()," Julia=",VERSION)
flush(stdout)

using AMAPSim, Test, TestItemRunner

function progress_default_testset(description::String;verbose::Bool=false)
    GLOBAL_TEST_INDEX[] += 1
    GLOBAL_TEST_CURRENT[] = description
    parent = Test.get_testset()
    parent_name = hasproperty(parent,:description) ? string(parent.description) : "<root>"
    kind = endswith(lowercase(parent_name),".jl") ? "testitem" : "container"
    println("GLOBAL_TESTSET_START index=",GLOBAL_TEST_INDEX[],
        " epoch_seconds=",time()," elapsed_seconds=",(time_ns()-GLOBAL_TEST_STARTED_NS)/1e9,
        " kind=",kind," parent=",repr(parent_name)," current=",repr(description))
    flush(stdout)
    return Test.DefaultTestSet(description;verbose)
end

println("GLOBAL_TEST_DISCOVERY_BEGIN epoch_seconds=",time(),
    " elapsed_seconds=",(time_ns()-GLOBAL_TEST_STARTED_NS)/1e9,
    " project=",Base.active_project()," source=",pathof(AMAPSim),
    " runner_version=",Base.pkgversion(TestItemRunner)," runner_source=",pathof(TestItemRunner),
    " threads=",Threads.nthreads()," compile_enabled=",Base.JLOptions().compile_enabled,
    " opt_level=",Base.JLOptions().opt_level," inline=",Base.JLOptions().can_inline)
flush(stdout)

try
    timed = @timed TestItemRunner.run_tests(pkgdir(AMAPSim);
        verbose=true,testset=progress_default_testset)
    println("GLOBAL_TEST_COUNTS ",Test.get_test_counts(timed.value))
    println("GLOBAL_TEST_COMPLETE seconds=",timed.time,
        " allocated_bytes=",timed.bytes," gc_seconds=",timed.gctime,
        " testsets_started=",GLOBAL_TEST_INDEX[],
        " elapsed_seconds=",(time_ns()-GLOBAL_TEST_STARTED_NS)/1e9)
    flush(stdout)
catch error
    println("GLOBAL_TEST_FAILED epoch_seconds=",time(),
        " elapsed_seconds=",(time_ns()-GLOBAL_TEST_STARTED_NS)/1e9,
        " last_started=",repr(GLOBAL_TEST_CURRENT[])," error_type=",typeof(error))
    # DefaultTestSet already prints its summary before a TestSetException.
    # Retain any exception counts that this Julia version actually exposes.
    for field in (:pass,:fail,:error,:broken)
        hasproperty(error,field) && println("GLOBAL_TEST_EXCEPTION_COUNT ",field,"=",getproperty(error,field))
    end
    flush(stdout)
    rethrow()
end
