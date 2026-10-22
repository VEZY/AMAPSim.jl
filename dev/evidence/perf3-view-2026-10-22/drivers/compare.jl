const started=time_ns()
using AMAPSim, LinearAlgebra
BLAS.set_num_threads(1)
include(joinpath(pkgdir(AMAPSim),"benchmark/perf3_geometry.jl"))
const archive=dirname(@__FILE__)
AMAPSimPerf3Geometry.run_comparison(;
 baseline_source=joinpath(archive,"baseline-reconstruction.jl"),
 prepared_inputs="/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-geometry-2026-10-22/inputs/frozen-inputs.bin",
 baseline_revision="fddd2ac88183ac92d6ad67ed7f989f1e2b2ebe33",
 baseline_source_sha256="5292d8b827c5a1c235c737aa42a56054a6ccd5e827825e741cac30b1a5903658",
 output=joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"comparison.toml"),
 samples=3,max_horizon=3.,soft_seconds=360.,hard_seconds=420.)
println("COMPARISON_DRIVER_COMPLETE seconds=",(time_ns()-started)/1e9)
