const BOOT_NS=time_ns()
println("PIPELINE_BOOT julia=",VERSION," thread=",Threads.threadid());flush(stdout)
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/validate_pipeline.jl")
const Pipeline=AMAPSimPipelineValidation
report=Base.invokelatest(Pipeline.run_validation;
 frozen_inputs="/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-geometry-2026-10-22/inputs/frozen-inputs.bin",
 geometry_receipt="/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-view-2026-10-22/comparison/comparison.toml",
 output=joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"pipeline.toml"),hard_seconds=557)
@assert report["status"]=="passed_complete_pipeline"
println("PIPELINE_DRIVER_COMPLETE frames=",length(report["frames"])," seconds=",(time_ns()-BOOT_NS)/1e9);flush(stdout)
