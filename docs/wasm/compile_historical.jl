module HistoricalBuild
using WasmTarget, SHA
import JSON
import AMAPSim
include(joinpath(pkgdir(AMAPSim),"dev","native","native.jl"))
include("compiler_compat.jl")
include("historical.jl")
include("historical_profile.jl")
include("historical_meshes.jl")
include("historical_reference.jl")
adapt_collector!()

# The native arena calls system libm. Resolve those four functions and the
# rotation pair through Julia when targeting Wasm, leaving Julia unchanged.
# Wasm has no scalar fused multiply-add. Compute products in Float64
# before the single rounding back to the native frame precision.
@overlay WasmTarget.WASM_METHOD_TABLE Base.fma(x::Float32, y::Float32, z::Float32) =
    Float32(Float64(x)*Float64(y)+Float64(z))
const B = NativeAMAP.NativeAMAPGeometryBending
const P = NativeAMAP.NativeAMAPGeometryPrimitives
@overlay WasmTarget.WASM_METHOD_TABLE B.source_sin(x::Float32) = Float32(sin(Float64(x)))
@overlay WasmTarget.WASM_METHOD_TABLE B.source_cos(x::Float32) = Float32(cos(Float64(x)))
@overlay WasmTarget.WASM_METHOD_TABLE B.source_acos(x::Float32) = Float32(acos(Float64(x)))
@overlay WasmTarget.WASM_METHOD_TABLE B.source_asin(x::Float32) = Float32(asin(Float64(x)))
@overlay WasmTarget.WASM_METHOD_TABLE P.source_sincos(x::Float32, ::Val{:system_cexp}) =
    (Float32(sin(Float64(x))), Float32(cos(Float64(x))))

# The two supported insertion modes never use the mode-5 logarithm.
# Reject it explicitly so the collector does not import system log10f/powf.
@overlay WasmTarget.WASM_METHOD_TABLE NativeAMAP.NativeAMAPGeometryScalars.pseudo_plagiotropic_phyllotaxy(
    ::Float32, ::Float32) = throw(ArgumentError("unsupported historical insertion mode"))

function compile(directory)
    mkpath(directory)
    for spec in HistoricalProfile.PROFILES
        profile = HistoricalProfile.profile(spec)
        write(joinpath(directory,spec.name*".json"),JSON.json(profile))
        HistoricalMeshes.generate(directory,profile.leaf)
        isnothing(profile.flower) || HistoricalMeshes.generate(directory,profile.flower)
    end
    entries = [
        (Historical.allocate, (Int32,), "allocate"),
        (Historical.set_value, (Vector{Float64}, Int32, Float64), "set_value"),
        (Historical.grow, (Vector{Float64}, Int32, Int32), "grow"),
        (Historical.read_value, (Vector{Float64}, Int32), "read_value"),
    ]
    wasm = WasmTarget.compile_module(entries)
    filter!(e -> e.name in last.(entries), wasm.exports)
    raw = WasmTarget.to_bytes(wasm)
    bytes = WasmTarget.optimize(raw; level=:size)
    candidate = joinpath(directory, "growth.wasm")
    write(candidate, bytes)
    return (; candidate, bytes=length(bytes), sha256=bytes2hex(sha256(bytes)))
end

function build(directory)
    result = compile(directory)
    cases = 0
    for spec in HistoricalReference.PROFILES
        cases += mktempdir(directory) do scratch
            oracle = joinpath(scratch, spec.name*".bin")
            count = HistoricalReference.generate(oracle,spec)
            run(`node $(joinpath(@__DIR__, "check_historical.mjs")) $directory $(spec.name) $oracle`)
            return count
        end
    end
    return (; result..., cases)
end
end
