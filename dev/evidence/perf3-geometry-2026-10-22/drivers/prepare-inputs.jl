const started=time_ns()
using AMAPSim, LinearAlgebra
BLAS.set_num_threads(1)
include(joinpath(pkgdir(AMAPSim),"benchmark/perf3_geometry.jl"))
AMAPSimPerf3Geometry.prepare_inputs(;
 output=joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"frozen-inputs.bin"),
 max_horizon=3.0,soft_seconds=150.,hard_seconds=180.)
println("PREPARE_DRIVER_COMPLETE seconds=",(time_ns()-started)/1e9)
