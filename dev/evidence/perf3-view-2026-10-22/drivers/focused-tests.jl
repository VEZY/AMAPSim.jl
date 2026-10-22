# Run only in a fresh Kaimon-controlled child; its caller owns the deadline.
const FOCUSED_STARTED_NS = time_ns()
println("FOCUSED_TEST_BOOT epoch_seconds=",time()," Julia=",VERSION)
flush(stdout)

using AMAPSim, Test, TestItemRunner, SHA

const FOCUSED_FILES = ("test-architecture-model.jl", "test-geometry-kernels.jl", "test-geometry-reconstruction.jl",
    "test-primary-insertion-geometry.jl", "test-leaf-geometry.jl",
    "test-geometry-euler-fastpath.jl", "test-axis-owned-traversal.jl",
    "test-geometry-axis-owned.jl", "test-benchmark-harness.jl", "test-geometry-view-attributes.jl")
const FOCUSED_CURRENT = Ref("")

function focused_default_testset(description::String;verbose::Bool=false)
    FOCUSED_CURRENT[] = description
    parent = Test.get_testset()
    parent_name = hasproperty(parent,:description) ? string(parent.description) : "<root>"
    println("FOCUSED_TESTSET_START epoch_seconds=",time(),
        " elapsed_seconds=",(time_ns()-FOCUSED_STARTED_NS)/1e9,
        " parent=",repr(parent_name)," current=",repr(description))
    flush(stdout)
    return Test.DefaultTestSet(description;verbose)
end

function run_focused_tests()
    expected_root = realpath(pkgdir(AMAPSim))
    @assert realpath(pkgdir(AMAPSim)) == expected_root
    @assert realpath(pathof(AMAPSim)) == realpath(joinpath(expected_root,"src","AMAPSim.jl"))
    println("FOCUSED_TEST_ENV project=",Base.active_project()," source=",pathof(AMAPSim),
        " runner_version=",Base.pkgversion(TestItemRunner),
        " threads=",Threads.nthreads()," compile_enabled=",Base.JLOptions().compile_enabled,
        " opt_level=",Base.JLOptions().opt_level," inline=",Base.JLOptions().can_inline)
    flush(stdout)
    return mktempdir() do directory
        # Only discovery is narrowed. Helpers, fixtures and AMAPSim itself keep
        # resolving through pkgdir(AMAPSim), exactly as in the original files.
        write(joinpath(directory,"Project.toml"),"name = \"AMAPSim\"\n")
        snapshots = Dict{String,Vector{UInt8}}()
        for name in FOCUSED_FILES
            source = joinpath(expected_root,"test",name)
            bytes = read(source)
            text = String(copy(bytes))
            @assert !occursin("@__DIR__",text) && !occursin("@__FILE__",text)
            target = joinpath(directory,name)
            cp(source,target)
            @assert read(target) == bytes
            snapshots[source] = bytes
            println("FOCUSED_TEST_COPY file=",repr(name)," bytes=",length(bytes),
                " sha256=",bytes2hex(sha256(bytes)))
        end
        println("FOCUSED_TEST_DISCOVERY_BEGIN files=",length(FOCUSED_FILES),
            " elapsed_seconds=",(time_ns()-FOCUSED_STARTED_NS)/1e9)
        flush(stdout)
        timed = @timed TestItemRunner.run_tests(directory;
            verbose=true,testset=focused_default_testset)
        @assert all(read(path) == bytes for (path,bytes) in snapshots)
        println("FOCUSED_TEST_COUNTS ",Test.get_test_counts(timed.value))
        println("FOCUSED_TEST_COMPLETE seconds=",timed.time," allocated_bytes=",timed.bytes,
            " gc_seconds=",timed.gctime," source_test_bytes_unchanged=true",
            " elapsed_seconds=",(time_ns()-FOCUSED_STARTED_NS)/1e9)
        flush(stdout)
        return timed.value
    end
end

try
    run_focused_tests()
catch error
    println("FOCUSED_TEST_FAILED last_started=",repr(FOCUSED_CURRENT[]),
        " elapsed_seconds=",(time_ns()-FOCUSED_STARTED_NS)/1e9," error_type=",typeof(error))
    flush(stdout)
    rethrow()
end
