module BranchingBuild

using WasmTarget, SHA
include("compiler_compat.jl")
include("field_tree.jl")
include("reference.jl")
include("meshes.jl")

adapt_collector!()

"""Compile into a scratch directory. The checked-in module is never overwritten."""
function build(directory)
    mkpath(directory)
    entries = [
        (FieldTree.grow, (Int32, Int32, Int32, Float64, Float64, Float64, Float64, Int32), "grow"),
        (FieldTree.read_value, (Vector{Float64}, Int32), "read_value"),
    ]
    wasm = WasmTarget.compile_module(entries)
    # Trim internal Julia exports before size optimization so that only the
    # documented entry points survive and dead code can be collected.
    filter!(e -> e.name in ("grow", "read_value"), wasm.exports)
    bytes = WasmTarget.optimize(WasmTarget.to_bytes(wasm); level=:size)
    candidate = joinpath(directory, "tree.wasm")
    write(candidate, bytes)
    oracle = joinpath(directory, "reference.json")
    cases = BranchingReference.generate(oracle)
    meshes = BranchingMeshes.generate(joinpath(directory, "organs.json"))
    run(`node $(joinpath(@__DIR__, "check.mjs")) $candidate $oracle $meshes`)
    return (; candidate, meshes, bytes=length(bytes), sha256=bytes2hex(sha256(bytes)), cases)
end

end
