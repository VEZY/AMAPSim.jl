const BOOT=time_ns()
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/measure.jl")
const Measurements=AMAPSimGrowthMeasurements
report=Base.invokelatest(Measurements.run_measurements;
    output=joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"measurements.toml"))
report["status"]=="complete" || error("measurement incomplete")
println("MEASUREMENT_COMPLETE frames=",length(report["frames"])," seconds=",(time_ns()-BOOT)/1e9);flush(stdout)
include("/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-2026-10-22/ui-validation.jl")
Base.invokelatest(validate_ui,Measurements.Viewer,
    joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"ui-validation.toml"))
println("PERF3_DRIVER_COMPLETE seconds=",(time_ns()-BOOT)/1e9);flush(stdout)
