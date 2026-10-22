"""Read-only constructor microprobe. Launch and control only through Kaimon.

Real Rauh/Merisier organ order and parent connectivity; at most 1000 organs per
profile. This does not reconstruct geometry and makes no full-frame claim.
No existing AMAPSim or MTG method is replaced. Caller imposes a hard deadline.
"""
module PERF3ViewConstructionProbe

using AMAPSim, SHA, Serialization, TOML
import MultiScaleTreeGraph as MTG

sha(path) = bytes2hex(sha256(read(path)))
digest(value) = bytes2hex(sha256(repr(value)))

function source_record(scene)
    return [(MTG.node_id(n), MTG.parent(n) === nothing ? 0 : MTG.node_id(MTG.parent(n)),
        MTG.link(n), MTG.symbol(n), MTG.index(n), MTG.scale(n),
        sort!([(string(k), repr(v)) for (k, v) in pairs(MTG.node_attributes(n))]; by=first))
        for n in MTG.traverse(scene, identity)]
end

function staged_copy(node)
    copied = MTG.ColumnarAttrs()
    for (name, value) in pairs(MTG.node_attributes(node))
        value === nothing && continue
        attribute = Symbol(name)
        attribute in AMAPSim._GEOMETRY_SOURCE_ATTRIBUTE_DENYLIST && continue
        copied[attribute] = value
    end
    return copied
end

# Same dependencies, active products, order and bearer lookup as production.
# Rows intentionally do not evaluate bending/insertion rules or invoke RNG.
function constructor_rows(scene; max_nodes=1000)
    1 <= max_nodes <= 1000 || error("constructor probe permits at most 1000 organs")
    axes = sort!(filter(n -> MTG.symbol(n) === :Axis, MTG.traverse(scene, identity));
        by=MTG.node_id)
    pending = copy(axes)
    processed = Set{Int}()
    by_bearer = Dict{Tuple{Int,Int},Int}()
    rows = NamedTuple[]
    while !isempty(pending)
        progressed = false
        for axis in copy(pending)
            axis_id = MTG.node_id(axis)
            bearer_id = AMAPSim._axis_bearer_id(axis)
            bearer_id === nothing || bearer_id in processed || continue
            previous = 0
            for (position, organ) in enumerate(AMAPSim._axis_geometry_products(axis))
                parent_row, relation = if previous != 0
                    (previous, :<)
                elseif bearer_id === nothing
                    (0, :/)
                else
                    (by_bearer[(bearer_id, AMAPSim._axis_bearer_internode_index(axis))], :+)
                end
                axis_index = AMAPSim._axis_internode_index(organ, position - 1)
                owner = AMAPSim._geometry_owner_contract(organ, nothing)
                push!(rows, (; organ, parent_row, relation, axis_index,
                    axis_id, position, owner.organ_kind, owner.geometry_symbol))
                previous = length(rows)
                by_bearer[(axis_id, axis_index)] = previous
                length(rows) == max_nodes && return rows
            end
            push!(processed, axis_id)
            filter!(candidate -> candidate !== axis, pending)
            progressed = true
        end
        progressed || error("invalid axis bearer dependencies")
    end
    return rows
end

insert(view, parent, encoding, attrs, ::Val{false}) = MTG.Node(parent, encoding, attrs)
insert(view, parent, encoding, attrs, ::Val{true}) =
    MTG.Node(MTG.new_id(view), parent, encoding, attrs)

function construct(rows, copy_attributes, id_policy)
    view = MTG.Node(MTG.NodeMTG(:/, :AMAPSimGeometry, 1, 0),
        (Schema="AMAPSim.jl geometry view",))
    nodes = typeof(view)[]
    sizehint!(nodes, length(rows))
    for row in rows
        attrs = copy_attributes(row.organ)
        # A small fixed subset of the real builder's added metadata. Values are
        # deliberately deterministic: this measures container staging/binding.
        attrs[:BaseDiameterRatio] = 1.0
        attrs[:OrganKind] = row.organ_kind
        attrs[:GeometryPrototype] = row.geometry_symbol
        attrs[:SourceNodeID] = MTG.node_id(row.organ)
        attrs[:BendingAxisID] = row.axis_id
        attrs[:BendingInternodePosition] = row.position - 1
        attrs[:BendingGrowthUnitInternodeCount] = 1
        attrs[:BendingActualTestsFromEnd] = 0
        parent = row.parent_row == 0 ? view : nodes[row.parent_row]
        encoding = MTG.NodeMTG(row.relation, row.geometry_symbol, row.axis_index, 1)
        push!(nodes, insert(view, parent, encoding, attrs, id_policy))
    end
    return view
end

metric(t) = Dict("seconds" => t.time, "allocated_bytes" => t.bytes,
    "allocation_count" => Base.gc_alloc_count(t.gcstats), "gc_seconds" => t.gctime,
    "compile_seconds" => t.compile_time, "recompile_seconds" => t.recompile_time)

function run(; input=joinpath(dirname(pkgdir(AMAPSim)), "archive", "validation",
        "perf3-geometry-2026-10-22", "inputs", "frozen-inputs.bin"),
    output=joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"], "view-construction-probe.toml"),
    samples=3, soft_seconds=90.0)
    started = time_ns()
    deadline() = (time_ns() - started) / 1e9 < soft_seconds || error("probe soft budget exceeded")
    1 <= samples <= 3 || error("at most three warm samples")
    receipt = TOML.parsefile(input * ".toml")
    @assert receipt["status"] == "passed_preparation"
    @assert receipt["serialized_inputs_sha256"] == sha(input)
    @assert receipt["julia_version"] == string(VERSION)
    entries = filter(e -> e.horizon == 3.0, open(Serialization.deserialize, input))
    @assert sort!(string.(getproperty.(entries, :profile))) == ["merisier", "rauh"]
    paths = [@__FILE__, joinpath(pkgdir(AMAPSim), "src", "geometry", "reconstruction.jl"),
        joinpath(pkgdir(MTG), "src", "types", "Node.jl"),
        joinpath(pkgdir(MTG), "src", "types", "Attributes.jl")]
    hashes = Dict(path => sha(path) for path in paths)
    variants = (("dict_implicit_id", AMAPSim._geometry_attribute_copy, Val(false)),
        ("columnar_implicit_id", staged_copy, Val(false)),
        ("dict_known_root_id", AMAPSim._geometry_attribute_copy, Val(true)),
        ("columnar_known_root_id", staged_copy, Val(true)))
    report = Dict{String,Any}("scope" => "constructor microprobe, not full geometry",
        "julia_version" => string(VERSION), "amapsim_path" => pkgdir(AMAPSim),
        "mtg_path" => pkgdir(MTG), "driver_sha256" => sha(@__FILE__),
        "inputs_sha256" => sha(input), "source_sha256_before" => hashes,
        "max_nodes_per_profile" => 1000, "profiles" => Any[])
    for entry in entries
        deadline()
        before = source_record(entry.scene)
        rows = constructor_rows(entry.scene)
        @assert all(r.parent_row < i for (i, r) in enumerate(rows))
        expected = source_record(construct(rows, variants[1][2], variants[1][3]))
        row = Dict{String,Any}("profile" => string(entry.profile), "horizon" => entry.horizon,
            "node_count" => length(rows), "expected_view_sha256" => digest(expected),
            "source_sha256_before" => digest(before), "priming" => Any[], "warm" => Any[])
        for (name, copyfn, ids) in variants
            timing = @timed construct(rows, copyfn, ids)
            @assert source_record(timing.value) == expected
            push!(row["priming"], merge(Dict("variant" => name), metric(timing)))
        end
        for sample in 1:samples
            deadline()
            for (name, copyfn, ids) in (isodd(sample) ? variants : reverse(variants))
                timing = @timed construct(rows, copyfn, ids)
                @assert source_record(timing.value) == expected
                push!(row["warm"], merge(Dict("variant" => name, "sample" => sample), metric(timing)))
            end
        end
        @assert source_record(entry.scene) == before
        row["source_unchanged"] = true
        row["exact_all_variants"] = true
        push!(report["profiles"], row)
        println("VIEW_CONSTRUCTION_PROBE profile=", entry.profile, " nodes=", length(rows))
        flush(stdout)
    end
    after = Dict(path => sha(path) for path in paths)
    @assert hashes == after
    report["source_sha256_after"] = after
    report["source_files_unchanged"] = true
    report["elapsed_seconds_excluding_initial_imports"] = (time_ns() - started) / 1e9
    report["status"] = "passed"
    open(output, "w") do io
        TOML.print(io, report; sorted=true)
    end
    return report
end

end

PERF3ViewConstructionProbe.run();
