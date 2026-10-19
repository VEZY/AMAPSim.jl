# Run through Kaimon: capture_observation_contract.jl INPUT.fpa NEW_OUTPUT.toml
# The fixed diagnostic matrix is declared in par3-contract-amendment1.toml.
using AMAPSim, SHA, TOML
import MultiScaleTreeGraph as MTG

length(ARGS) == 2 || error("expected INPUT.fpa and NEW_OUTPUT.toml")
input, output = abspath.(ARGS)
ispath(output) && error("refusing to overwrite $output")
repo = realpath(joinpath(@__DIR__, ".."))
@assert realpath(pkgdir(AMAPSim)) == repo
hashfile(path) = bytes2hex(sha256(read(path)))
@assert hashfile(input) == "af7c945da961c5373cb228d6432d8ab01d6fa878ac41bd4f5d6f8ee66171e2a1"
source_hashes = Dict(
    relpath(joinpath(root, name), repo) => hashfile(joinpath(root, name))
    for (root, _, files) in walkdir(joinpath(repo, "src"))
    for name in files if endswith(name, ".jl")
)

rows = Dict{String,Any}[]
for stage in (2, 3), seed in (1, 2)
    result = generate_plant(input; stage, seed)
    summary = Dict(string(k) => v for (k, v) in pairs(only(summary_table(result.topology.plant))) if v !== nothing)
    nodes = collect(MTG.traverse(result.topology.plant, identity))
    units = filter(nodes) do node
        MTG.symbol(node) == :GrowthUnit &&
            get(MTG.node_attributes(node), :PhysiologicalAge, nothing) isa Real
    end
    push!(rows, Dict{String,Any}(
        "stage" => stage, "seed" => seed, "summary" => summary,
        "growth_units" => [
            Dict("test_count" => unit[:DevelopmentSiteCount], "physiological_age" => unit[:PhysiologicalAge])
            for unit in units
        ],
        "manifest" => run_manifest(result; include_geometry=false, include_lateral_geometry=false),
    ))
end
record = Dict{String,Any}(
    "schema_version" => 1, "julia_version" => string(VERSION),
    "input_sha256" => hashfile(input), "driver_sha256" => hashfile(@__FILE__),
    "amendment_sha256" => hashfile(joinpath(repo, "reference/legacy/par3-contract-amendment1.toml")),
    "compile_enabled" => Int(Base.JLOptions().compile_enabled),
    "opt_level" => Int(Base.JLOptions().opt_level),
    "source_sha256" => source_hashes,
    "rows" => rows,
)
@assert all(hashfile(joinpath(repo, path)) == sha for (path, sha) in source_hashes)
open(output, "w") do io
    TOML.print(io, record; sorted=true)
end
println("PAR3_OBSERVATION_CONTRACT_OK")
