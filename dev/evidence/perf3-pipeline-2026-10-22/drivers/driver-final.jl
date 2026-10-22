const BOOT_NS=time_ns()
println("PIPELINE_BOOT julia=",VERSION," thread=",Threads.threadid());flush(stdout)
const INITIAL_IMPORTS=@timed @eval using AMAPSim, LinearAlgebra
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/validate_pipeline.jl")
const Pipeline=AMAPSimPipelineValidation
report=Base.invokelatest(Pipeline.run_validation;
 frozen_inputs="/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-geometry-2026-10-22/inputs/frozen-inputs.bin",
 geometry_receipt="/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-view-2026-10-22/comparison/comparison.toml",
 output=joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"pipeline.toml"),hard_seconds=424)
@assert report["status"]=="passed_complete_pipeline"
report["initial_driver_imports"] = Pipeline.M.metric(INITIAL_IMPORTS)
report["driver_elapsed_including_initial_imports"] = (time_ns()-BOOT_NS)/1e9
Pipeline.M.checkpoint(report,joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"pipeline.toml"))
println("PIPELINE_DRIVER_COMPLETE frames=",length(report["frames"])," seconds=",(time_ns()-BOOT_NS)/1e9);flush(stdout)
