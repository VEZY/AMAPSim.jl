const started=time_ns()
using AMAPSim, LinearAlgebra
BLAS.set_num_threads(1)
include(joinpath(pkgdir(AMAPSim),"benchmark/perf3_geometry.jl"))
const archive=dirname(@__FILE__)
AMAPSimPerf3Geometry.run_comparison(;
 baseline_source=joinpath(archive,"baseline-reconstruction.jl"),
 prepared_inputs=joinpath(archive,"inputs/frozen-inputs.bin"),
 output=joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"comparison.toml"),
 samples=3,max_horizon=3.,soft_seconds=360.,hard_seconds=420.)
println("COMPARISON_DRIVER_COMPLETE seconds=",(time_ns()-started)/1e9)
