"""Read-only attribute staging microprobe. Launch only through Kaimon.

No production methods are replaced. Supply an external process deadline.
This isolates copying/attachment; it does not estimate complete frame latency.
"""
using AMAPSim, Random, Serialization, SHA, TOML, Statistics
import MultiScaleTreeGraph as MTG

const STARTED = time_ns()
const SOFT_SECONDS = 120.0
const INPUTS = get(ENV, "AMAPSIM_PERF3_FROZEN_INPUTS",
    "/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-geometry-2026-10-22/inputs/frozen-inputs.bin")
const OUTPUT = get(ENV, "AMAPSIM_PERF3_OUTPUT_DIR", dirname(@__FILE__))
mkpath(OUTPUT)

sha(path) = bytes2hex(sha256(read(path)))
function checkpoint()
    (time_ns() - STARTED) / 1e9 <= SOFT_SECONDS || error("attribute probe soft deadline")
end
function serialized_digest(value)
    io = IOBuffer()
    Serialization.serialize(io, value)
    return bytes2hex(sha256(take!(io)))
end

function reference_copy(node)
    source = MTG.node_attributes(node)
    copied = Dict{Symbol,Any}()
    sizehint!(copied, length(source))
    for (name, value) in pairs(source)
        value === nothing && continue
        key = Symbol(name)
        key in AMAPSim._GEOMETRY_SOURCE_ATTRIBUTE_DENYLIST && continue
        copied[key] = value
    end
    return copied
end

function singlepass_copy(node)
    source = MTG.node_attributes(node)
    copied = Dict{Symbol,Any}()
    for (name, value) in pairs(source)
        value === nothing && continue
        key = Symbol(name)
        key in AMAPSim._GEOMETRY_SOURCE_ATTRIBUTE_DENYLIST && continue
        copied[key] = value
    end
    return copied
end

# Candidate experiment only: node_attributes is the public accessor, its
# concrete empty container is fresh/unbound and uses dictionary operations.
# No store/ref/staged fields are accessed and no source container is attached.
function unbound_copy(node)
    source = MTG.node_attributes(node)
    copied = typeof(source)()
    for (name, value) in pairs(source)
        value === nothing && continue
        key = Symbol(name)
        key in AMAPSim._GEOMETRY_SOURCE_ATTRIBUTE_DENYLIST && continue
        copied[key] = value
    end
    return copied
end

function copies(copyfun::F, nodes) where {F}
    return [copyfun(node) for node in nodes]
end

function attached(copyfun::F, nodes) where {F}
    view = MTG.Node(MTG.NodeMTG(:/, :AttributeProbe, 1, 0),
        (Schema="attribute-copy probe",))
    for (position, node) in enumerate(nodes)
        attrs = copyfun(node)
        # Representative augmentation happens before attachment, as in the
        # production view. Avoid a real source ID collision with the view root.
        attrs[:SourceNodeID] = MTG.node_id(node)
        attrs[:GeometryPrototype] = MTG.symbol(node)
        attrs[:BaseDiameterRatio] = 1.0
        MTG.Node(position + 1, view,
            MTG.NodeMTG(:/, MTG.symbol(node), MTG.index(node), 1), attrs)
    end
    return view
end

function assert_copy(reference, candidate)
    Set(keys(reference)) == Set(keys(candidate)) || error("copy presence mismatch")
    for (key, value) in reference
        # Preserve payload sharing, missing, and exact numeric representations.
        candidate[key] === value || error("copy identity mismatch at $key")
    end
end

function compare_attached(reference, candidate)
    ref_nodes = MTG.traverse(reference, identity)
    cand_nodes = MTG.traverse(candidate, identity)
    length(ref_nodes) == length(cand_nodes) || error("attachment size mismatch")
    order_matches = true
    for (ref, cand) in zip(ref_nodes, cand_nodes)
        (MTG.link(ref), MTG.symbol(ref), MTG.index(ref), MTG.scale(ref)) ==
            (MTG.link(cand), MTG.symbol(cand), MTG.index(cand), MTG.scale(cand)) ||
            error("attachment MTG mismatch")
        assert_copy(MTG.node_attributes(ref), MTG.node_attributes(cand))
        order_matches &= collect(keys(MTG.node_attributes(ref))) ==
            collect(keys(MTG.node_attributes(cand)))
    end
    return order_matches
end

function adversarial_presence(cases)
    payload = Ref([1, 2, 3])
    tree = MTG.Node(MTG.NodeMTG(:/, :Plant, 1, 0))
    first = MTG.Node(tree, MTG.NodeMTG(:/, :Internode, 1, 1),
        Dict{Symbol,Any}(:ExplicitNothing => nothing, :ExplicitMissing => missing,
            :Payload => payload, :Length => nothing, :length => 2.0,
            :ZEuler => nothing, :zeuler => 0.25, :geometry => :stale,
            :BearerDeviationRecordsV1 => "ignored"))
    second = MTG.Node(tree, MTG.NodeMTG(:/, :Internode, 2, 1),
        Dict{Symbol,Any}(:length => 3.0, :Payload => payload,
            :plantsimengine_status => Ref(:status)))
    source_before = serialized_digest(tree)
    nodes = [first, second]
    expected = copies(reference_copy, nodes)
    !haskey(expected[1], :ExplicitNothing) || error("reference nothing policy")
    expected[1][:ExplicitMissing] === missing || error("reference missing policy")
    !haskey(expected[2], :Length) || error("column absence lost")
    expected_view = attached(reference_copy, nodes)
    orders = Dict{String,Bool}()
    for (name, copyfun) in cases
        candidates = copies(copyfun, nodes)
        for (ref, cand) in zip(expected, candidates)
            assert_copy(ref, cand)
            cand[:Payload] === payload || error("payload no longer shared")
        end
        orders[name] = compare_attached(expected_view, attached(copyfun, nodes))
    end
    serialized_digest(tree) == source_before || error("adversarial source mutation")
    return orders
end

function metric(t)
    Dict("seconds" => t.time, "bytes" => t.bytes,
        "allocations" => Base.gc_alloc_count(t.gcstats),
        "compile_seconds" => t.compile_time,
        "recompile_seconds" => t.recompile_time,
        "gc_seconds" => t.gctime)
end

function run_probe()
    metadata = TOML.parsefile(INPUTS * ".toml")
    metadata["serialized_inputs_sha256"] == sha(INPUTS) || error("frozen input hash")
    snapshots = open(Serialization.deserialize, INPUTS)
    cases = (("reference", reference_copy), ("singlepass", singlepass_copy),
        ("unbound", unbound_copy))
    report = Dict{String,Any}(
        "scope" => "copying and representative attachment only, no geometry or RNG draws",
        "input_sha256" => sha(INPUTS), "julia" => string(VERSION),
        "amapsim_root" => pkgdir(AMAPSim), "mtg_root" => pkgdir(MTG),
        "mtg_version" => string(Base.pkgversion(MTG)),
        "adversarial_column_order_exact" => adversarial_presence(cases),
        "samples" => 5, "rows" => Dict{String,Any}[])
    for snapshot in snapshots
        snapshot.horizon in (1.0, 2.0, 3.0) || continue
        checkpoint()
        source_before = serialized_digest(snapshot.scene)
        nodes = filter(MTG.traverse(snapshot.scene, identity)) do node
            MTG.symbol(node) in (AMAPSim.AMAPSIM_MTG_SYMBOLS.internode,
                AMAPSim.AMAPSIM_MTG_SYMBOLS.leaf)
        end
        expected = copies(reference_copy, nodes)
        expected_view = attached(reference_copy, nodes)
        for (name, copyfun) in cases
            candidate = copies(copyfun, nodes)
            for (ref, cand) in zip(expected, candidate)
                assert_copy(ref, cand)
            end
            order_match = compare_attached(expected_view, attached(copyfun, nodes))
            # Warm both callable kernels before collecting any sample.
            copies(copyfun, nodes)
            attached(copyfun, nodes)
            for repetition in 1:5
                checkpoint()
                for (phase, kernel) in (("copy", copies), ("attach", attached))
                    timing = @timed kernel(copyfun, nodes)
                    result = timing.value
                    result === nothing && error("unexpected empty probe result")
                    push!(report["rows"], Dict("profile" => string(snapshot.profile),
                        "horizon" => snapshot.horizon, "node_count" => length(nodes),
                        "case" => name, "phase" => phase,
                        "repetition" => repetition, "column_order_exact" => order_match,
                        "metric" => metric(timing)))
                end
            end
        end
        serialized_digest(snapshot.scene) == source_before || error("source mutation")
        println("ATTRIBUTE_PROBE profile=", snapshot.profile,
            " horizon=", snapshot.horizon, " organs=", length(nodes))
        flush(stdout)
    end
    report["seconds"] = (time_ns() - STARTED) / 1e9
    report["source_scenes_unchanged"] = true
    open(joinpath(OUTPUT, "attribute-copy-probe.toml"), "w") do io
        TOML.print(io, report; sorted=true)
    end
    println("ATTRIBUTE_PROBE_COMPLETE rows=", length(report["rows"]),
        " seconds=", report["seconds"])
    return nothing
end

run_probe()
