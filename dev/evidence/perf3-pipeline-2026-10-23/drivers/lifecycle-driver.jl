const LIFECYCLE_STARTED = time_ns()
using TOML
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/viewer.jl")
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/pipeline-controls.jl")
include("/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-pipeline-2026-10-23/buffer-diagnostic.jl")
const LIFE_OUTPUT = ENV["AMAPSIM_PERF3_OUTPUT_DIR"]
const LIFE_REPORT = Dict{String,Any}("status"=>"running", "scope"=>"O0/noinline lifecycle diagnostics, not performance qualification", "active_project"=>Base.active_project(), "julia_version"=>string(VERSION), "opt_level"=>Int(Base.JLOptions().opt_level), "threads"=>Threads.nthreads())
try
    LIFE_REPORT["controls"] = Base.invokelatest(validate_pipeline_controls, AMAPSimGrowthViewer, joinpath(LIFE_OUTPUT,"controls.toml"))
catch exception
    LIFE_REPORT["controls_error"] = sprint(showerror, exception, catch_backtrace())
    println("CONTROLS_DIAGNOSTIC_ERROR ", LIFE_REPORT["controls_error"])
end
LIFE_REPORT["buffers"] = Base.invokelatest(buffer_diagnostic, AMAPSimGrowthViewer, joinpath(LIFE_OUTPUT,"buffers.toml"))
LIFE_REPORT["status"] = haskey(LIFE_REPORT,"controls_error") ? "completed_with_control_failure" : "passed_lifecycle_diagnostic"
LIFE_REPORT["elapsed_seconds_including_imports"] = (time_ns()-LIFECYCLE_STARTED)/1e9
open(joinpath(LIFE_OUTPUT,"lifecycle.toml"),"w") do io
    TOML.print(io,LIFE_REPORT;sorted=true)
end
println("LIFECYCLE_DIAGNOSTIC_COMPLETE ", LIFE_REPORT["status"])
