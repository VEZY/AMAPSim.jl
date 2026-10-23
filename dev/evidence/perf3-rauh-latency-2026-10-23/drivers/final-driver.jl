# Launch only through the Kaimon-controlled parent and its cumulative deadline.
const TARGET_BOOT_NS = time_ns()
const TARGET_LOAD = @timed @eval using AMAPSim, LinearAlgebra
BLAS.set_num_threads(1)
const TARGET_INCLUDE = @timed begin
    include(joinpath(@__DIR__,"measure.jl"))
    include(joinpath(@__DIR__,"final-measure.jl"))
end
Base.invokelatest(RauhTargetLatency.run;
    output_dir=ENV["AMAPSIM_PERF3_OUTPUT_DIR"],
    label=ENV["AMAPSIM_LATENCY_LABEL"],
    baseline=ENV["AMAPSIM_LATENCY_BASELINE"],
    hard_seconds=parse(Int,ENV["AMAPSIM_RETRY_HARD_SECONDS"]),
    boot_ns=TARGET_BOOT_NS,loading=RauhLatency.metric(TARGET_LOAD),
    inclusion=RauhLatency.metric(TARGET_INCLUDE))
