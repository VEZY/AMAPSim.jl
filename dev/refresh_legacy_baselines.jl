# Refresh the two already examined PAR-3 baselines; run through Kaimon.
# Usage: refresh_legacy_baselines.jl SAMPLE_ROOT NEW_OUTPUT_DIRECTORY
# Original sample files are read only. No geometry is built. These seed-1
# diagnostics are not ensemble replicates or a holdout.
using AMAPSim
using SHA
using TOML
import MultiScaleTreeGraph as MTG

length(ARGS) == 2 || error("expected SAMPLE_ROOT and NEW_OUTPUT_DIRECTORY")
sample_root, output_root = abspath.(ARGS)
ispath(output_root) && error("refusing to overwrite $output_root")
package_root = realpath(joinpath(@__DIR__, ".."))
realpath(pkgdir(AMAPSim)) == package_root || error("wrong AMAPSim checkout")
mkpath(output_root)

hashfile(path) = open(path) do io
    bytes2hex(sha256(io))
end
write_toml(path, value) = open(path, "w") do io
    TOML.print(io, value; sorted=true)
end

source_hashes = Dict(
    relpath(joinpath(root, file), package_root) => hashfile(joinpath(root, file))
    for (root, _, files) in walkdir(joinpath(package_root, "src"))
    for file in files if endswith(file, ".jl")
)
manifest_path = joinpath(
    dirname(Base.active_project()), "Manifest-v$(VERSION.major).$(VERSION.minor).toml",
)
isfile(manifest_path) || (manifest_path = joinpath(dirname(Base.active_project()), "Manifest.toml"))
receipt = Dict{String,Any}(
    "schema_version" => 1,
    "protocol_sha256" => hashfile(joinpath(package_root, "reference/legacy/par3-contract.toml")),
    "driver_sha256" => hashfile(@__FILE__),
    "julia_version" => string(VERSION),
    "package_path" => package_root,
    "project_path" => Base.active_project(),
    "project_sha256" => hashfile(Base.active_project()),
    "manifest_path" => manifest_path,
    "manifest_sha256" => hashfile(manifest_path),
    "source_sha256" => source_hashes,
    "cases" => Dict{String,Any}[],
    "completed" => false,
)
write_toml(joinpath(output_root, "receipt.toml"), receipt)

for (name, relative, stage, expected_hash) in (
    ("mod_rauh_age14_seed1", "mod_Rauh.fpa", 14,
     "d6579b1543f80fe5be360996e776699c2397776dca85a3a574a3e0d7e903ff56"),
    ("merisier_age20_seed1", "Merisier/merisier.fpa", 20,
     "cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a"),
)
    path = joinpath(sample_root, relative)
    hashfile(path) == expected_hash || error("input hash mismatch: $relative")
    @info "PAR-3 baseline starting" name stage
    elapsed = @elapsed result = generate_plant(path; stage, seed=1)
    manifest = run_manifest(result; include_geometry=false, include_lateral_geometry=false)
    filename = name * ".toml"
    write_toml(joinpath(output_root, filename), manifest)
    # Independent direct observations retain the native organ/test distinction
    # while the legacy export contract is being checked.
    nodes = collect(MTG.traverse(result.topology.plant, identity))
    symbols = Dict{String,Int}()
    for node in nodes
        key = string(MTG.symbol(node))
        symbols[key] = get(symbols, key, 0) + 1
    end
    direct = Dict{String,Any}(
        "native_symbol_counts" => symbols,
        "total_development_sites" => sum(nodes; init=0) do node
            MTG.symbol(node) == :Zone ? get(MTG.node_attributes(node), :DevelopmentSiteCount, 0) : 0
        end,
    )
    write_toml(joinpath(output_root, name * "-direct.toml"), direct)
    push!(receipt["cases"], Dict{String,Any}(
        "case_name" => name, "stage" => stage, "seed" => 1,
        "parameter_sha256" => expected_hash, "elapsed_seconds" => elapsed,
        "manifest" => filename, "manifest_sha256" => hashfile(joinpath(output_root, filename)),
        "direct" => direct,
    ))
    write_toml(joinpath(output_root, "receipt.toml"), receipt)
    @info "PAR-3 baseline completed" name elapsed symbols
    result = nothing
    manifest = nothing
    nodes = nothing
    GC.gc()
end
all(hashfile(joinpath(package_root, path)) == sha for (path, sha) in source_hashes) ||
    error("source files changed during baseline capture")
receipt["completed"] = true
write_toml(joinpath(output_root, "receipt.toml"), receipt)
println("PAR3_BASELINE_REFRESH_OK")
