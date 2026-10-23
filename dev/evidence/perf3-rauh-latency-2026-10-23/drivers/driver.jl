# Launch only through the Kaimon-controlled bounded child runner.
const LATENCY_BOOT_NS = time_ns()
const LATENCY_LOAD = @timed @eval using AMAPSim, LinearAlgebra
BLAS.set_num_threads(1)
const LATENCY_INCLUDE = @timed include(joinpath(@__DIR__, "measure.jl"))
Base.invokelatest(RauhLatency.run;
    output_dir=ENV["AMAPSIM_PERF3_OUTPUT_DIR"],
    label=ENV["AMAPSIM_LATENCY_LABEL"],
    baseline=get(ENV,"AMAPSIM_LATENCY_BASELINE",""),
    hard_seconds=parse(Int,ENV["AMAPSIM_RETRY_HARD_SECONDS"]),
    boot_ns=LATENCY_BOOT_NS,
    loading=RauhLatency.metric(LATENCY_LOAD),
    inclusion=RauhLatency.metric(LATENCY_INCLUDE))
