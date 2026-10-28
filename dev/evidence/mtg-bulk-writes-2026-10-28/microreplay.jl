module MTGBulkWriteMicroReplay
using MultiScaleTreeGraph, Statistics, TOML, SHA
const MTG = MultiScaleTreeGraph
Sys.isapple() || error("Recorded CPU clock units require macOS")
const OUT = get(ENV,"AMAPSIM_MTG_WRITE_OUTPUT",@__DIR__)
const FIELDS = (:Length, :Width, :Thickness, :GeometryPosition, :IndexFromTheoreticalEnd)
const CASES = (("one-exact", 1, :exact), ("one-nullable", 1, :nullable),
               ("one-mixed", 1, :mixed), ("many-exact", 1000, :exact),
               ("many-nullable", 1000, :nullable), ("many-mixed", 1000, :mixed))

function _values(mode)
    mode === :mixed && return (
        (Length=1.0f0, Width=2.0f0, Thickness=2.0f0,
         GeometryPosition=Int16(3), IndexFromTheoreticalEnd=Int16(4)),
        (Length=1.5, Width=2.5, Thickness=2.5,
         GeometryPosition=Int32(4), IndexFromTheoreticalEnd=Int32(5)))
    a = (Length=1.0, Width=2.0, Thickness=2.0, GeometryPosition=3, IndexFromTheoreticalEnd=4)
    b = mode === :nullable ?
        (Length=nothing, Width=2.5, Thickness=nothing,
         GeometryPosition=nothing, IndexFromTheoreticalEnd=5) :
        (Length=1.5, Width=2.5, Thickness=2.5, GeometryPosition=4, IndexFromTheoreticalEnd=5)
    return a, b
end
function _fixture(n, mode)
    root = Node(NodeMTG(:/, :Scene, 1, 0))
    nodes = typeof(root)[]
    shared = [7.0, 8.0]
    for i in 1:n
        push!(nodes, Node(root, NodeMTG(:+, :Internode, i, 1), (payload=shared,)))
    end
    for key in FIELDS
        numeric = key in (:GeometryPosition, :IndexFromTheoreticalEnd) ? Int : Float64
        T = mode === :exact ? numeric : Union{Nothing,numeric}
        default = mode === :exact ? zero(numeric) : nothing
        add_column!(root, :Internode, key, T; default)
    end
    a, b = _values(mode)
    # Prepare stable schemas and presence bits outside clocks, including mixed widening.
    for node in nodes, updates in (a, b), (key, value) in pairs(updates)
        node[key] = value
    end
    return (; root, nodes, shared, a, b)
end
function _scalar!(nodes, rounds, a, b)
    for round in 1:rounds
        updates = isodd(round) ? a : b
        for node in nodes
            node[:Length] = updates.Length
            node[:Width] = updates.Width
            node[:Thickness] = updates.Thickness
            node[:GeometryPosition] = updates.GeometryPosition
            node[:IndexFromTheoreticalEnd] = updates.IndexFromTheoreticalEnd
        end
    end
    return nothing
end
function _bulk!(nodes, rounds, a, b)
    for round in 1:rounds
        updates = isodd(round) ? a : b
        for node in nodes
            append!(node, updates)
        end
    end
    return nothing
end
function _snapshot(f)
    attrs = node_attributes(first(f.nodes))
    store = attrs.ref.store
    bucket = store.buckets[store.symbol_to_bucket[:Internode]]
    @assert all(node_attributes(node)[:payload] === f.shared for node in f.nodes)
    @assert all(col.n_present == count(col.present) for col in bucket.columns)
    return (copy(bucket.row_to_node), copy(bucket.node_to_row),
        [(col.name, eltype(col.data), typeof(col.default), col.default,
          copy(col.present), col.n_present, [(typeof(v), v) for v in col.data])
         for col in bucket.columns])
end
function _parity(n, mode)
    scalar, bulk = _fixture(n, mode), _fixture(n, mode)
    _scalar!(scalar.nodes, 4, scalar.a, scalar.b)
    _bulk!(bulk.nodes, 4, bulk.a, bulk.b)
    @assert isequal(_snapshot(scalar), _snapshot(bulk)) "bulk/scalar semantic mismatch"
    return true
end
function _measure(kernel, fixture, rounds)
    before = ccall(:clock, Culong, ())
    t = @timed Base.invokelatest(kernel, fixture.nodes, rounds, fixture.a, fixture.b)
    after = ccall(:clock, Culong, ())
    return Dict{String,Any}("seconds"=>t.time,
        "cpu_seconds"=>Float64(after-before)/1_000_000,
        "compile_seconds"=>t.compile_time, "recompile_seconds"=>t.recompile_time,
        "allocated_bytes"=>t.bytes, "allocation_count"=>Base.gc_alloc_count(t.gcstats),
        "gc_seconds"=>t.gctime)
end
function _save(output, report)
    open(output, "w") do io; TOML.print(io, report; sorted=true); end
end
"""Run bounded steady-state diagnostics; fixture construction and equality are outside clocks."""
function run!(label; samples=5, updates_per_sample=10_000,
              output=joinpath(OUT, string(label, "-microreplay.toml")))
    samples > 0 || error("samples must be positive")
    rows = Dict{String,Any}[]
    root = pkgdir(MTG)
    report = Dict{String,Any}("label"=>string(label), "complete"=>false,
        "julia"=>string(VERSION), "mtg_source"=>root, "steady_state_only"=>true,
        "attributes_sha256"=>bytes2hex(sha256(read(joinpath(root,"src/types/Attributes.jl")))),
        "append_sha256"=>bytes2hex(sha256(read(joinpath(root,"src/compute_MTG/append_attributes.jl")))),
        "rows"=>rows)
    _save(output, report)
    summaries = Dict{String,Any}[]
    for (name, n, mode) in CASES
        parity = _parity(n, mode)
        rounds = max(2, cld(updates_per_sample, n))
        rounds += isodd(rounds) # End each replay on the second value tuple.
        for iteration in 0:samples
            # Alternate measurement order; each kernel gets its own fresh fixture.
            order = iseven(iteration) ? (("scalar5", _scalar!), ("append", _bulk!)) :
                                       (("append", _bulk!), ("scalar5", _scalar!))
            for (variant, kernel) in order
                fixture = _fixture(n, mode)
                GC.gc()
                metrics = _measure(kernel, fixture, rounds)
                _snapshot(fixture) # Validate row presence and aliases after each timed replay.
                warm = iteration > 0 && iszero(metrics["compile_seconds"]) &&
                       iszero(metrics["recompile_seconds"])
                push!(rows, Dict("case"=>name, "variant"=>variant,
                    "sample"=>iteration, "warm"=>warm, "parity"=>parity,
                    "nodes"=>n, "updates"=>n*rounds, "metrics"=>metrics))
            end
        end
        for variant in ("scalar5", "append")
            warm = filter(r -> r["case"] == name && r["variant"] == variant && r["warm"], rows)
            length(warm) == samples || error("not all requested warm samples were compilation-free: $name/$variant")
            push!(summaries, Dict("case"=>name, "variant"=>variant, "warm_samples"=>length(warm),
                "median_seconds"=>median(r["metrics"]["seconds"] for r in warm),
                "median_cpu_seconds"=>median(r["metrics"]["cpu_seconds"] for r in warm),
                "median_allocated_bytes"=>median(r["metrics"]["allocated_bytes"] for r in warm)))
        end
        _save(output, report)
    end
    report["summary"] = summaries
    report["complete"] = true
    _save(output, report)
    return (complete=true, output=output, summary=summaries)
end
end
