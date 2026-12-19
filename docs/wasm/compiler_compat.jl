# Julia 1.13.1 requires the external_linkage keyword on Compiler.compile!.
# Like the ArchimedLight demos, adapt only the closed-world collector in the
# compiler session. No installed package or method in AMAPSim is modified.
function adapt_collector!()
    VERSION == v"1.13.1" && pkgversion(WasmTarget) == v"0.5.3" ||
        error("Use the pinned compiler environment in docs/wasm")
    path = joinpath(pkgdir(WasmTarget), "src", "codegen", "trimcollect.jl")
    source = read(path, String)
    calls = r"CC\.compile!\([^\n)]*; invokelatest_queue(?:=fresh_ilq)?\)"
    length(collect(eachmatch(calls, source))) == 4 || error("Unexpected WasmTarget collector")
    patched = replace(source, calls => call -> chop(call) * ", external_linkage=false)")
    collector = only(ex for ex in Meta.parseall(patched; filename=path).args
                     if ex isa Expr && ex.head == :function &&
                        startswith(string(ex.args[1]), "collect_closed_world("))
    Core.eval(WasmTarget, collector)
    return nothing
end

# Avoid pulling Julia's IO and experimental exception handling into browsers
# just to format a dimension error. Keep the error on incompatible shapes.
using Base.Experimental: @overlay
@overlay WasmTarget.WASM_METHOD_TABLE Base.throw_promote_shape_mismatch(
    a::Tuple, b::Union{Nothing,Tuple}, i) = throw(DimensionMismatch("incompatible array sizes"))
