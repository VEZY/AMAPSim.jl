"""Fresh-state C++/Julia simulation comparison. Include and run through Kaimon.

The deliverable is a developed plant with analytic organ placement and dimensions.
Geometry construction retains the ordinary PlantGeom instances; it does not
materialize triangle meshes, render, export, or run light/physiology. Julia's
ordinary MTG, PSE registry, site ledger and event history remain enabled. This
compares equivalent requested outputs, not identical internal representations.
All observations, fingerprints, explicit GC and report writes are outside clocks.
"""
module AMAPSimEquivalentSimulation

using AMAPSim, Random, SHA, Serialization, TOML, Statistics
import MultiScaleTreeGraph as MTG
import PlantSimEngine as PSE

const PHASES = ("parse", "initialize", "model", "growth", "geometry")
const OMITTED_ATTRIBUTES = (:geometry, :plantsimengine_status, :node,
    :_scene_version, :_scene_cache)
const CLOCKS_PER_SECOND = 1_000_000.0 # Darwin/Linux C clock(): process CPU.

sha(path) = bytes2hex(sha256(read(path)))
digest(value) = begin
    io = IOBuffer(); serialize(io, value); bytes2hex(sha256(take!(io)))
end

function canonical(value)
    if value === nothing || ismissing(value) || value isa Union{Number,Symbol,Enum,AbstractString}
        return value
    elseif value isa MTG.Node
        throw(ArgumentError("a scientific attribute contains a live MTG node"))
    elseif value isa AbstractDict
        return (:dict, [(canonical(key), canonical(value[key]))
            for key in sort!(collect(keys(value)); by=string)])
    elseif value isa NamedTuple
        return (:namedtuple, [(key, canonical(getproperty(value, key))) for key in keys(value)])
    elseif value isa Tuple
        return (:tuple, map(canonical, value))
    elseif value isa AbstractArray
        return (:array, size(value), map(canonical, collect(value)))
    elseif isstructtype(typeof(value)) && fieldcount(typeof(value)) > 0
        return (string(typeof(value)), [(key, canonical(getfield(value, key)))
            for key in fieldnames(typeof(value))])
    end
    throw(ArgumentError("unsupported fingerprint value $(typeof(value))"))
end

function checkpoint(report, output)
    open(output * ".partial", "w") do io
        TOML.print(io, report; sorted=true)
    end
    mv(output * ".partial", output; force=true)
end

function measure(f)
    cpu_before = ccall(:clock, Culong, ())
    timed = @timed Base.invokelatest(f)
    cpu_after = ccall(:clock, Culong, ())
    cpu_before != typemax(Culong) && cpu_after != typemax(Culong) ||
        error("process CPU clock unavailable")
    return timed.value, Dict{String,Any}(
        "seconds" => timed.time,
        "cpu_seconds" => Float64(cpu_after - cpu_before) / CLOCKS_PER_SECOND,
        "compile_seconds" => timed.compile_time,
        "recompile_seconds" => timed.recompile_time,
        "allocated_bytes" => timed.bytes,
        "allocation_count" => Base.gc_alloc_count(timed.gcstats),
        "gc_seconds" => timed.gctime,
    )
end

function fingerprint(topology, model, geometry_rows)
    nodes = sort!(MTG.traverse(topology.scene, identity); by=MTG.node_id)
    graph = map(nodes) do node
        attributes = MTG.node_attributes(node)
        names = sort!([name for name in keys(attributes) if name ∉ OMITTED_ATTRIBUTES]; by=string)
        parent = MTG.parent(node)
        (id=MTG.node_id(node), parent=parent === nothing ? 0 : MTG.node_id(parent),
            children=MTG.node_id.(MTG.children(node)), link=MTG.link(node),
            symbol=MTG.symbol(node), index=MTG.index(node), scale=MTG.scale(node),
            attributes=[(name, canonical(attributes[name])) for name in names])
    end
    status = PSE.model_status(model, topology.plant)
    state = (bud_states=status.bud_states, sites=status.development_sites,
        branching=status.branching_site_states, trace=status.event_trace,
        queue=status.event_queue, time=status.development_time,
        processed=status.processed_events, last_event_id=status.last_event_id)
    registry = sort!([(id=object.id.value,
        parent=object.parent === nothing ? 0 : object.parent.value,
        children=[id.value for id in object.children], scale=object.scale,
        kind=object.kind, species=object.species) for object in PSE.model_objects(model)]; by=row -> row.id)
    return Dict("scientific_sha256" => digest(graph),
        "runtime_queue_sha256" => digest(canonical(state)),
        "registry_sha256" => digest(registry),
        "complete_rng_sha256" => digest(status.rng),
        "geometry_rows_sha256" => digest(canonical(geometry_rows)))
end

"""Native live axes and developed organs; local IDs are preorder ordinals.

Cross-language correspondence must use parent/site/child-order relationships,
not assume that the engines have the same raw IDs or traversal convention.
"""
function observations(topology, model; geometry)
    nodes = MTG.traverse(topology.scene, identity)
    axes = filter(node -> MTG.symbol(node) === :Axis, nodes)
    ordinals = Dict(Int(MTG.node_id(axis)) => index for (index, axis) in enumerate(axes))
    owners = Dict{Int,Int}()
    realized = Dict(index => 0 for index in eachindex(axes))
    growth_units = Dict(index => 0 for index in eachindex(axes))
    for node in nodes
        id = Int(MTG.node_id(node)); parent = MTG.parent(node)
        owner = MTG.symbol(node) === :Axis ? ordinals[id] :
            parent === nothing ? 0 : get(owners, Int(MTG.node_id(parent)), 0)
        owners[id] = owner
        owner == 0 && continue
        attributes = MTG.node_attributes(node)
        if MTG.symbol(node) in (:Internode, :Leaf) &&
           get(attributes, :RuntimeScaffold, false) !== true
            realized[owner] += 1
        elseif MTG.symbol(node) === :GrowthUnit &&
               get(attributes, :DevelopmentSiteCount, 0) > 0
            growth_units[owner] += 1
        end
    end
    axis_rows = map(enumerate(axes)) do (id, axis)
        attributes = MTG.node_attributes(axis)
        parent = MTG.parent(axis)
        parent_axis = parent === nothing ? 0 : get(owners, Int(MTG.node_id(parent)), 0)
        bearer = parent_axis == 0 ? -1 :
            Int(get(MTG.node_attributes(parent), :LegacyAxisTestIndex, 0)) - 1
        Dict{String,Any}("axis_id" => id, "parent_axis_id" => parent_axis,
            "bearer_test_index_zero_based" => bearer,
            "nature" => Int(get(attributes, :Nature, 0)),
            "lp_index_zero_based" => Int(get(attributes, :LateralProductionIndex, 1)) - 1,
            "whorl_slot_zero_based" => Int(get(attributes, :WhorlSlot, 1)) - 1,
            "phy_age_initial" => Float64(AMAPSim._axis_initial_physiological_age(axis; allow_legacy=false)),
            "growth_unit_count" => growth_units[id],
            "realized_count" => realized[id],
            "test_count" => Int(get(attributes, :DevelopmentSiteCount, 0)),
            "birth_time" => Float64(get(attributes, :BirthTime, 0.0)))
    end
    organ_rows = Dict{String,Any}[]
    if geometry
        for row in AMAPSim.geometry_table(topology; include_inactive=true)
            row.axis_internode_index === nothing &&
                throw(ArgumentError("comparison requires internode products with native axis ranks"))
            push!(organ_rows, Dict{String,Any}(
                "axis_id" => ordinals[Int(row.axis_id)],
                "axis_internode_index_zero_based" => Int(row.axis_internode_index) - 1,
                "base" => [row.base_x, row.base_y, row.base_z],
                "tip" => [row.tip_x, row.tip_y, row.tip_z],
                "length" => row.model_length,
                "diameter_top" => row.top_width, "diameter_bottom" => row.base_width))
        end
        sort!(organ_rows; by=row -> (row["axis_id"], row["axis_internode_index_zero_based"]))
    end
    status = PSE.model_status(model, topology.plant)
    return Dict{String,Any}("axes" => axis_rows, "organs" => organ_rows,
        "counts" => Dict("axes" => length(axes), "realized" => sum(values(realized)),
            "tests" => sum(row["test_count"] for row in axis_rows),
            "geometry_organs" => length(organ_rows), "julia_nodes" => length(nodes),
            "processed_events" => status.processed_events,
            "recorded_events" => length(status.event_trace)),
        "development_time" => status.development_time)
end

function sample(fpa, stage, seed, index; geometry=true)
    GC.gc()
    phases = Dict{String,Any}()
    parameters, phases["parse"] = measure(() -> AMAPSim.read_parameters(fpa))
    topology, phases["initialize"] = measure(() -> AMAPSim.build_initial_topology(parameters; stage=0))
    model, phases["model"] = measure(() -> AMAPSim.build_model(topology;
        parameters, seed, development_increment=0.0))
    _, phases["growth"] = measure(() -> AMAPSim.advance_to!(model, Float64(stage); outputs=:none))
    rng_before = digest(PSE.model_status(model, topology.plant).rng)
    if geometry
        _, phases["geometry"] = measure(() -> AMAPSim.build_geometry!(topology;
            parameters, rng=Xoshiro(0), internode_sides=8, cap_ends=false))
    end
    digest(PSE.model_status(model, topology.plant).rng) == rng_before ||
        error("geometry changed the architecture RNG")
    observation = observations(topology, model; geometry)
    fingerprints = fingerprint(topology, model, observation["organs"])
    warm = index > 0 && all(iszero(phase["compile_seconds"]) &&
        iszero(phase["recompile_seconds"]) for phase in values(phases))
    totals = Dict(key => sum(phase[key] for phase in values(phases))
        for key in ("seconds", "cpu_seconds", "compile_seconds", "recompile_seconds",
            "allocated_bytes", "allocation_count", "gc_seconds"))
    return Dict{String,Any}("sample" => index, "warm" => warm,
        "phases" => phases, "total" => totals, "fingerprints" => fingerprints,
        "observation" => observation)
end

function run_case(fpa, stage; output, seed=1, samples=5, geometry=true,
    label=basename(fpa), soft_seconds=300.0)
    samples isa Integer && 1 <= samples <= 20 || throw(ArgumentError("samples must be in 1:20"))
    stage isa Real && isfinite(stage) && stage > 0 || throw(ArgumentError("stage must be finite and positive"))
    Sys.isapple() || Sys.islinux() || error("CPU clock scale is only specified for Darwin/Linux")
    ispath(output) && error("output already exists; preserve previous evidence")
    mkpath(dirname(abspath(output)))
    report = Dict{String,Any}("schema_version" => 1, "label" => string(label),
        "input" => abspath(fpa), "input_sha256" => sha(fpa),
        "stage" => Float64(stage), "seed" => seed, "geometry" => geometry,
        "metadata" => Dict("julia" => string(VERSION), "cpu" => Sys.CPU_NAME,
            "machine" => Sys.MACHINE, "threads" => Threads.nthreads(),
            "opt_level" => Int(Base.JLOptions().opt_level), "project" => Base.active_project(),
            "amapsim" => pkgdir(AMAPSim), "pse" => pkgdir(PSE), "mtg" => pkgdir(MTG),
            "cpu_clock" => "C clock(); process CPU across all threads; 1000000 ticks/second",
            "scope" => "Fresh ordinary architecture plus optional analytic geometry instances; native MTG/PSE/site/history overhead retained; no mesh materialization/render/light/physiology/export; observations and full RNG/state fingerprints outside clocks",
            "fingerprint_scope" => "All scientific attributes except geometry object and scene/runtime caches; exact topology/child order; bud/site/branch states; trace; complete event-queue struct; registry; complete RNG serialization; analytic geometry rows. Private PSE execution caches and materialized mesh vertices are excluded."),
        "samples" => Any[], "status" => "running")
    started = time()
    reference = nothing
    for index in 0:samples
        time() - started < soft_seconds || error("soft case deadline exceeded between samples")
        row = sample(fpa, stage, seed, index; geometry)
        expected = (row["fingerprints"], row["observation"])
        reference === nothing ? (reference = expected) :
            expected == reference || error("fresh-state scientific/runtime/geometry/RNG repetition differs")
        row["equal_to_first"] = true
        push!(report["samples"], row)
        checkpoint(report, output)
        @info "Equivalent simulation sample" label stage index warm=row["warm"] seconds=row["total"]["seconds"] counts=row["observation"]["counts"]
    end
    warm = filter(row -> row["warm"], report["samples"])
    isempty(warm) && error("no repetition has zero compilation/recompilation")
    report["warm_summary"] = Dict("sample_count" => length(warm),
        "total_seconds_median" => median(row["total"]["seconds"] for row in warm),
        "total_cpu_seconds_median" => median(row["total"]["cpu_seconds"] for row in warm),
        "growth_seconds_median" => median(row["phases"]["growth"]["seconds"] for row in warm),
        "growth_cpu_seconds_median" => median(row["phases"]["growth"]["cpu_seconds"] for row in warm))
    report["status"] = "complete"; checkpoint(report, output)
    return (label=label, stage=stage, warm_samples=length(warm),
        seconds=report["warm_summary"]["total_seconds_median"],
        counts=last(report["samples"])["observation"]["counts"], output=abspath(output))
end

end
