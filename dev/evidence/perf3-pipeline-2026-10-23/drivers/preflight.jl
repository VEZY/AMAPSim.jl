const STARTED=time_ns()
include("/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-pipeline-2026-10-23/science-preflight.jl")
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/viewer.jl")
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/pipeline-controls.jl")
Base.invokelatest(validate_pipeline_controls, AMAPSimGrowthViewer,
    joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"controls.toml"))
println("PREFLIGHT_COMPLETE seconds=",(time_ns()-STARTED)/1e9)
