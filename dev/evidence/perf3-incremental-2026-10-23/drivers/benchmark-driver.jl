include("comparison.jl")
using LinearAlgebra
LinearAlgebra.BLAS.set_num_threads(1)
AMAPSimIncrementalGeometryComparison.run_comparison(;
    output=joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"], "comparison.toml"),
    prepared_inputs="/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-geometry-2026-10-22/inputs/frozen-inputs.bin",
    expected_plantgeom_root="/Users/rvezy/Documents/dev/AMAPSim/PlantGeom-incremental",
    soft_seconds=440.0,hard_seconds=500.0)
