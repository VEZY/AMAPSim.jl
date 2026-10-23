const BOOT=time_ns()
using AMAPSim, LinearAlgebra
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/validate_pipeline.jl")
const P=AMAPSimPipelineValidation
report=Base.invokelatest(P.run_validation;
    frozen_inputs="/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-geometry-2026-10-22/inputs/frozen-inputs.bin",
    geometry_receipt="/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-view-2026-10-22/comparison/comparison.toml",
    output=joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"pipeline.toml"),
    hard_seconds=parse(Int,ENV["AMAPSIM_RETRY_HARD_SECONDS"]))
@assert report["status"]=="passed_complete_pipeline"
report["driver_elapsed_including_initial_imports"]=(time_ns()-BOOT)/1e9
P.M.checkpoint(report,joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"pipeline.toml"))
println("PIPELINE_COMPLETE frames=",length(report["frames"])," seconds=",(time_ns()-BOOT)/1e9)
