"""Read-only axial selection prototype. Launch/control only through Kaimon.

No AMAPSim or MTG methods are replaced. Timings measure selection only, not
reconstruction, and default to three short warm samples on the existing 26
snapshots. The controlling process must impose its own hard deadline.
"""
module PERF3AxialProbe

using AMAPSim, Serialization, SHA, TOML
import MultiScaleTreeGraph as MTG

const ROOT = pkgdir(AMAPSim)
include(joinpath(ROOT, "benchmark", "perf3_geometry.jl"))
const Geometry = AMAPSimPerf3Geometry
const DEFAULT_INPUT = joinpath(dirname(ROOT), "archive", "validation",
    "perf3-geometry-2026-10-22", "inputs", "frozen-inputs.bin")

same_nodes(actual, expected) = length(actual) == length(expected) &&
    all(actual[i] === expected[i] for i in eachindex(expected))

# Literal existing AMAP helper with only the target test generalized from == a
# Symbol to membership in a Tuple. This belongs in the existing private helper
# if measured worthwhile; no second production walker is proposed.
function mixed_owned_products(axis)
    owned = typeof(axis)[]
    pending = typeof(axis)[axis]
    while !isempty(pending)
        node = pop!(pending)
        node !== axis && MTG.symbol(node) === :Axis && continue
        MTG.symbol(node) in (:Internode, :Leaf) && push!(owned, node)
        children = MTG.children(node)
        for i in lastindex(children):-1:firstindex(children)
            push!(pending, children[i])
        end
    end
    return owned
end

# Generic MTG traversal supplies pruning and preorder. Selection is in the
# callback, not the stopping predicate: containers must remain traversable.
# Axis-symbol pruning preserves + leaves and accepts a starting lateral + axis.
function generic_owned_products(axis)
    products = typeof(axis)[]
    MTG.traverse!(axis; all=false,
        filter_fun=node -> node === axis || MTG.symbol(node) !== :Axis) do node
        MTG.symbol(node) in (:Internode, :Leaf) && push!(products, node)
    end
    return products
end

# Retain every production activity/scaffold/error/sort step literally. The only
# difference is obtaining candidates without descending nested Axis subtrees.
function geometry_products(axis, selection)
    AMAPSim.organ_is_active(axis) || return MTG.Node[]
    products = filter(AMAPSim.organ_is_active, selection(axis))
    scaffold_count = count(products) do node
        MTG.symbol(node) == :Internode && AMAPSim._is_runtime_scaffold(node)
    end
    scaffold_count <= 1 || throw(ArgumentError(
        "an axis may have at most one runtime scaffold internode"))
    filter!(products) do node
        MTG.symbol(node) != :Internode || !AMAPSim._is_runtime_scaffold(node)
    end
    sort!(products; by=node -> begin
        axis_index = AMAPSim._internode_axis_index_value(node)
        (axis_index isa Integer ? Int(axis_index) : 0, MTG.node_id(node))
    end)
    missing_indices = count(products) do node
        AMAPSim._internode_axis_index_value(node) === nothing
    end
    missing_indices <= 1 || throw(ArgumentError(
        "an axis may have at most one initial product without AxisInternodeIndex"))
    return products
end

baseline(axis) = AMAPSim._axis_geometry_products(axis)
existing(axis) = geometry_products(axis, mixed_owned_products)
generic(axis) = geometry_products(axis, generic_owned_products)

function ownership_visit_count(axis)
    pending = typeof(axis)[axis]
    visited = 0
    while !isempty(pending)
        node = pop!(pending)
        visited += 1 # Includes the boundary node where pruning stops.
        node !== axis && MTG.symbol(node) === :Axis && continue
        append!(pending, MTG.children(node))
    end
    return visited
end

function signature(f, axes)
    return [(axis=MTG.node_id(axis), products=Int.(MTG.node_id.(f(axis))))
            for axis in axes]
end

function measure(f, axes)
    total = 0
    for axis in axes
        products = f(axis)
        # Consume identities so the query cannot be eliminated; independent
        # exact sequence checks are outside the timing window.
        for node in products
            total += MTG.node_id(node)
        end
    end
    return total
end

function microfixture()
    scene = MTG.Node(MTG.NodeMTG(:/, :Scene, 1, 0), Dict{Symbol,Any}())
    make(parent, link, symbol, rank, scale; attrs=Dict{Symbol,Any}()) =
        MTG.Node(parent, MTG.NodeMTG(link, symbol, rank, scale), attrs)
    axis = make(scene, :+, :Axis, 1, 2)
    annual = make(axis, :/, :AnnualShoot, 1, 3)
    gu = make(annual, :/, :GrowthUnit, 1, 4)
    phytomer = make(gu, :/, :Phytomer, 1, 7)
    wood = make(phytomer, :/, :Internode, 1, 8;
        attrs=Dict{Symbol,Any}(:AxisInternodeIndex => 1))
    leaf = make(phytomer, :+, :Leaf, 1, 8;
        attrs=Dict{Symbol,Any}(:AxisInternodeIndex => 2))
    for connection in (:+, :/)
        nested = make(phytomer, connection, :Axis, 2, 2)
        make(nested, :/, :Internode, 1, 8;
            attrs=Dict{Symbol,Any}(:AxisInternodeIndex => 99))
    end
    direct = make(axis, :/, :Internode, 2, 8;
        attrs=Dict{Symbol,Any}(:AxisInternodeIndex => 3))
    return (; scene, axis, wood, leaf, direct)
end

function fixture_checks()
    f = microfixture()
    expected = [f.wood, f.leaf, f.direct]
    assertions = 0
    for query in (baseline, existing, generic)
        @assert same_nodes(query(f.axis), expected)
        assertions += 1
        MTG.cache_nodes!(f.axis; overwrite=true)
        @assert same_nodes(query(f.axis), expected)
        assertions += 1
    end
    # Expose the existing MTG depth/cache discrepancy without treating it as
    # an axial-prototype failure. Our candidate has no depth option or cache.
    depth_fixture = microfixture()
    cold = MTG.traverse(depth_fixture.axis, MTG.node_id; recursivity_level=1)
    MTG.cache_nodes!(depth_fixture.axis)
    warm = MTG.traverse(depth_fixture.axis, MTG.node_id; recursivity_level=1)
    return (; assertions, depth_one_cold=cold, depth_one_cached=warm,
        depth_cache_consistent=cold == warm)
end

function load_inputs(path)
    receipt = TOML.parsefile(path * ".toml")
    @assert receipt["status"] == "passed_preparation"
    @assert receipt["source_files_unchanged"]
    @assert receipt["julia_version"] == string(VERSION)
    @assert receipt["serialized_inputs_sha256"] == Geometry.sha(path)
    @assert receipt["seed"] == 1 && receipt["max_horizon"] == 3 && receipt["step"] == 0.25
    entries = open(Serialization.deserialize, path)
    @assert [(entry.profile, entry.horizon) for entry in entries] ==
        [(profile, horizon) for profile in (:rauh, :merisier) for horizon in 0.0:0.25:3.0]
    @assert length(receipt["snapshots"]) == length(entries)
    for (entry, row) in zip(entries, receipt["snapshots"])
        @assert string(entry.profile) == row["profile"] && entry.horizon == row["horizon"]
        @assert entry.source_sha256 == row["source_sha256"]
        @assert entry.architecture_rng_sha256 == row["architecture_rng_sha256"]
        @assert entry.architecture_rng_serialized_hex == row["architecture_rng_serialized_hex"]
    end
    return entries
end

function run(; inputs=DEFAULT_INPUT,
    output=joinpath(get(ENV, "AMAPSIM_PERF3_OUTPUT_DIR", @__DIR__), "axial-probe.toml"),
    samples=3, soft_seconds=45.0)
    started = time_ns()
    deadline() = (time_ns() - started) / 1e9 <= soft_seconds ||
        error("axial probe soft budget exceeded")
    1 <= samples <= 3 || error("bounded probe permits one to three warm samples")
    entries = load_inputs(inputs)
    fixture = fixture_checks()
    report = Dict{String,Any}(
        "schema_version" => 1, "julia_version" => string(VERSION),
        "amapsim_path" => ROOT, "mtg_path" => pkgdir(MTG),
        "inputs_sha256" => Geometry.sha(inputs), "driver_sha256" => Geometry.sha(@__FILE__),
        "scope" => "read-only selection only, not full reconstruction",
        "samples" => samples, "fixture" => Dict(string(k) => v for (k, v) in pairs(fixture)),
        "snapshots" => Any[])
    guards = [Geometry.prepared_record(entry) for entry in entries]
    for (entry_index, entry) in enumerate(entries)
        deadline()
        axes = filter(node -> MTG.symbol(node) === :Axis, MTG.traverse(entry.scene, identity))
        expected = signature(baseline, axes)
        @assert signature(existing, axes) == expected
        @assert signature(generic, axes) == expected
        row = Dict{String,Any}("profile" => string(entry.profile), "horizon" => entry.horizon,
            "axis_count" => length(axes), "product_count" => sum(length(item.products) for item in expected),
            "sequence_sha256" => Geometry.digest(expected),
            "architecture_rng_sha256" => entry.architecture_rng_sha256,
            "source_unchanged" => true, "exact_axis_product_order" => true,
            "whole_subtree_visits" => sum(AMAPSim.organ_is_active(a) ? length(MTG.traverse(a, identity)) : 0 for a in axes),
            "owned_pruned_visits" => sum(AMAPSim.organ_is_active(a) ? ownership_visit_count(a) : 0 for a in axes),
            "priming" => Any[], "warm" => Any[])
        queries = (("whole_subtree", baseline), ("owned_mixed_query", existing),
            ("generic_single_query", generic))
        totals = Int[]
        for (name, query) in queries
            timing = @timed measure(query, axes)
            push!(totals, timing.value)
            push!(row["priming"], merge(Dict("variant" => name), Geometry.metric(timing)))
        end
        @assert allequal(totals)
        for sample in 1:samples
            deadline()
            for (name, query) in (isodd(sample) ? queries : reverse(queries))
                timing = @timed measure(query, axes)
                @assert timing.value == first(totals)
                push!(row["warm"], merge(Dict("variant" => name, "sample" => sample),
                    Geometry.metric(timing)))
            end
        end
        @assert Geometry.prepared_record(entry) == guards[entry_index]
        push!(report["snapshots"], row)
        Geometry.checkpoint(report, output)
    end
    @assert all(Geometry.prepared_record(entry) == before for (entry, before) in zip(entries, guards))
    report["source_scene_parameters_unchanged"] = true
    report["architecture_rng_payload_unchanged"] = true
    report["elapsed_seconds_excluding_imports"] = (time_ns() - started) / 1e9
    report["status"] = "passed"
    Geometry.checkpoint(report, output)
    return report
end

end

if abspath(PROGRAM_FILE) == abspath(@__FILE__)
    PERF3AxialProbe.run()
end
