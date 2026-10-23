# Only launch in a fresh Kaimon-controlled child, with an external deadline.
const STARTED = time_ns()
using AMAPSim, Test, TestItemRunner, SHA, TOML
const ROOT = pkgdir(AMAPSim)
const FILES = ("test-parameters.jl", "test-branching-kernels.jl",
    "test-geometry-kernels.jl", "test-bud-state-copy.jl", "test-axis-owned-traversal.jl")
const OUTPUT = joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"], "focused.toml")
const HASHES = Dict(joinpath(ROOT,"test",n)=>bytes2hex(sha256(read(joinpath(ROOT,"test",n)))) for n in FILES)
function run_focused()
    mktempdir() do directory
        write(joinpath(directory,"Project.toml"),"name = \"AMAPSim\"\n")
        for name in FILES
            source = joinpath(ROOT,"test",name)
            text = read(source,String)
            @assert !occursin("@__DIR__",text) && !occursin("@__FILE__",text)
            cp(source,joinpath(directory,name))
        end
        measured = @timed TestItemRunner.run_tests(directory;verbose=true)
        counts = Test.get_test_counts(measured.value)
        @assert all(bytes2hex(sha256(read(p))) == h for (p,h) in HASHES)
        report = Dict("status"=>"passed", "source"=>pathof(AMAPSim),
            "active_project"=>Base.active_project(), "julia_version"=>string(VERSION),
            "threads"=>Threads.nthreads(), "opt_level"=>Int(Base.JLOptions().opt_level),
            "inline_enabled"=>Int(Base.JLOptions().can_inline),
            "test_source_sha256"=>HASHES, "test_files_unchanged"=>true,
            "counts"=>Dict(string(k)=>getproperty(counts,k) for k in propertynames(counts)),
            "test_seconds"=>measured.time,
            "elapsed_seconds_including_startup"=>(time_ns()-STARTED)/1e9)
        open(OUTPUT,"w") do io; TOML.print(io,report;sorted=true); end
        println("RAUH_FOCUSED_COMPLETE ",counts," seconds=",report["elapsed_seconds_including_startup"])
        flush(stdout)
    end
end
Base.invokelatest(run_focused)
