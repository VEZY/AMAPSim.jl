# Fresh Kaimon child; parent enforces420s.
using AMAPSim, PlantGeom, LinearAlgebra
BLAS.set_num_threads(1)
println("AXIAL_ENV amap=",pathof(AMAPSim)," pg=",pathof(PlantGeom));flush(stdout)
include(joinpath(pkgdir(AMAPSim),"benchmark","perf3_geometry.jl"))
const report=AMAPSimPerf3Geometry.run_comparison(;
    baseline_source="/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-cache-2026-10-22/baseline-reconstruction.jl",
    baseline_revision="1e06d80e04f9d803e6a87c7f4757b1d247627ea2",
    baseline_source_sha256="104a993537a9a5adcf8229b187ff8d33296cb7f380c06a27aa8e672d6a29804c",
    prepared_inputs="/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-geometry-2026-10-22/inputs/frozen-inputs.bin",
    output=joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"comparison.toml"),
    samples=3,max_horizon=3.0,soft_seconds=360.0,hard_seconds=420.0)
println("AXIAL_COMPARISON_COMPLETE pairs=",length(report["pairs"]))
