# Run only in a fresh Kaimon-controlled child; its parent owns the 420 s cap.
# Use separate pinned environments for released and upstream PlantGeom.
const UPSTREAM_AMAP_STARTED_NS = time_ns()
using AMAPSim, PlantGeom, LinearAlgebra, TOML, SHA
BLAS.set_num_threads(1)

const EXPECTED_PLANTGEOM = get(ENV, "AMAPSIM_EXPECT_PLANTGEOM_ROOT", "")
isempty(EXPECTED_PLANTGEOM) ||
    realpath(pkgdir(PlantGeom)) == realpath(EXPECTED_PLANTGEOM) ||
    error("PlantGeom was loaded from an unexpected package root")
println("UPSTREAM_AMAP_ENV Julia=", VERSION, " AMAPSim=", pathof(AMAPSim),
    " PlantGeom=", pathof(PlantGeom), " PlantGeom_version=", Base.pkgversion(PlantGeom))
flush(stdout)

include(joinpath(pkgdir(AMAPSim), "benchmark", "perf3_geometry.jl"))
const PREVIOUS_ARCHIVE = joinpath(dirname(@__DIR__), "perf3-geometry-2026-10-22")
const OUTPUT_DIRECTORY = abspath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"])
mkpath(OUTPUT_DIRECTORY)
const COMPACT_PATH = joinpath(OUTPUT_DIRECTORY, "canonical-geometry-digests.toml")
!ispath(COMPACT_PATH) || error("compact digest output must be new")
const COMPARISON = AMAPSimPerf3Geometry.run_comparison(;
    baseline_source=joinpath(PREVIOUS_ARCHIVE, "baseline-reconstruction.jl"),
    prepared_inputs=joinpath(PREVIOUS_ARCHIVE, "inputs", "frozen-inputs.bin"),
    output=joinpath(OUTPUT_DIRECTORY, "comparison.toml"),
    samples=3, max_horizon=3.0, soft_seconds=360.0, hard_seconds=420.0,
)

# These same-version digests permit comparison between the two PlantGeom
# environments. Timing/order metadata are intentionally excluded from each
# canonical record; the full comparison report retains every measurement.
const DIGEST_FIELDS = (
    "semantic_sha256", "geometry_objects_sha256", "persisted_attributes_sha256",
    "geometry_table_sha256", "per_owner_mesh_sha256", "merged_mesh_sha256",
    "geometry_rng_sha256",
)
const COMPACT = Dict{String,Any}(
    "schema_version" => 1, "status" => COMPARISON["status"],
    "julia_version" => string(VERSION), "plantgeom_source" => pathof(PlantGeom),
    "plantgeom_version" => string(Base.pkgversion(PlantGeom)),
    "prepared_inputs_sha256" => COMPARISON["prepared_inputs_sha256"],
    "comparison_sha256" => bytes2hex(sha256(read(joinpath(OUTPUT_DIRECTORY, "comparison.toml")))),
    "pairs" => [Dict{String,Any}(
        "profile" => row["profile"], "horizon" => row["horizon"],
        "repetition" => row["repetition"],
        "reference" => Dict(field => row["reference"][field] for field in DIGEST_FIELDS),
        "candidate" => Dict(field => row["candidate"][field] for field in DIGEST_FIELDS),
    ) for row in COMPARISON["pairs"]],
)
open(COMPACT_PATH, "w") do io
    TOML.print(io, COMPACT; sorted=true)
end
println("UPSTREAM_AMAP_COMPLETE pairs=", length(COMPARISON["pairs"]),
    " seconds=", (time_ns() - UPSTREAM_AMAP_STARTED_NS) / 1e9)
flush(stdout)
