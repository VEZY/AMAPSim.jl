const CONTROLS_BOOT = time_ns()
using TOML
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/viewer.jl")
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/pipeline-controls.jl")
report=Base.invokelatest(validate_pipeline_controls,AMAPSimGrowthViewer,joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"controls.toml"))
@assert report["status"]=="passed"
report["elapsed_seconds_including_imports"]=(time_ns()-CONTROLS_BOOT)/1e9
open(joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"controls.toml"),"w") do io
    TOML.print(io,report;sorted=true)
end
println("FINAL_CONTROLS_COMPLETE ",report["check_count"])
