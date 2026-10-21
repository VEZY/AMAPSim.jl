"""PERF-1 measurements of the ordinary engine, without parity instrumentation.

Include through Kaimon, then call `AMAPSimPerf1.run_case(input; output, ...)`.
Use one fresh child per profile for a process-first-case measurement. Package
loading, GC before each repetition, fingerprints and report I/O are outside the
timed phases. A soft budget is checked between phases; the controlling Kaimon
driver must enforce a hard process deadline. No process is launched here.
"""
module AMAPSimPerf1

using AMAPSim, SHA, TOML, Random
import MultiScaleTreeGraph as MTG
import PlantSimEngine as PSE
import PlantGeom
import LinearAlgebra

export run_case, fingerprint

const ATTRIBUTES = (:Nature, :State, :PhysiologicalAge, :BirthTime, :EmissionTime,
    :Order, :GrowthUnitIndex, :CycleIndex, :ZoneIndex, :DevelopmentSiteCount,
    :LegacyGrowthUnitTestIndex, :LegacyCycleTestIndex, :LegacyAxisTestIndex,
    :AxisInternodeIndex, :LateralProductionIndex, :BearerAxisInternodeIndex,
    :Length, :Width, :Thickness, :GeometryPosition, :IndexFromTheoreticalEnd)

struct BudgetStop <: Exception end

sha(path) = bytes2hex(sha256(read(path)))

function positive_integer(value, name; maximum=10)
    value isa Integer && !(value isa Bool) && 1 <= value <= maximum ||
        throw(ArgumentError("$name must be an integer in 1:$maximum"))
    return Int(value)
end

# IDs are remapped from surviving traversal order, then first appearance in the
# trace/ledger (including deleted objects). No botanical outcomes are inferred.
function canonical(value, ids, key="")
    if value === nothing || ismissing(value)
        return string(value)
    elseif value isa AMAPSim.EventID
        return (event_id=value.value,)
    elseif value isa Integer && !(value isa Bool) && key != "process_id" &&
        (key in ("id", "parent_id") || endswith(key,"_id"))
        return iszero(value) ? 0 : get!(ids, UInt64(value)) do
            length(ids)+1
        end
    elseif value isa AbstractDict
        return [string(k)=>canonical(value[k],ids,string(k)) for k in sort!(collect(keys(value));by=string)]
    elseif value isa NamedTuple
        return [string(k)=>canonical(getproperty(value,k),ids,string(k)) for k in keys(value)]
    elseif value isa Tuple || value isa AbstractArray
        itemkey = endswith(key,"_ids") ? key[1:end-1] : ""
        return [canonical(item,ids,itemkey) for item in value]
    elseif value isa Number || value isa AbstractString || value isa Symbol || value isa Enum
        return value
    elseif isstructtype(typeof(value)) && fieldcount(typeof(value)) > 0
        return [(string(k)=>canonical(getfield(value,k),ids,string(k))) for k in fieldnames(typeof(value))]
    end
    throw(ArgumentError("unsupported fingerprint value $(typeof(value))"))
end

function selected_snapshot(nodes)
    return map(nodes) do node
        parent = MTG.parent(node)
        attributes = MTG.node_attributes(node)
        (node_id=MTG.node_id(node),parent_id=parent === nothing ? nothing : MTG.node_id(parent),
            link=MTG.link(node),symbol=MTG.symbol(node),index=MTG.index(node),scale=MTG.scale(node),
            attributes=[(name=string(name),value=get(attributes,name,nothing)) for name in ATTRIBUTES])
    end
end

function fingerprint(topology, model)
    nodes = MTG.traverse(topology.scene,identity)
    ids = Dict(UInt64(MTG.node_id(node))=>i for (i,node) in enumerate(nodes))
    status = PSE.model_status(model,topology.plant)
    # Direct state reads keep the public extraction API cold until its timed phase.
    snapshot = selected_snapshot(nodes)
    events = status.event_trace
    queue = sort!(collect(values(status.event_queue.events));by=AMAPSim.event_priority)
    payload = (snapshot=canonical(snapshot,ids), events=canonical(events,ids),
        development_sites=canonical(status.development_sites,ids),
        branching_sites=[(node=canonical(key,ids,"node_id"),states=canonical(status.branching_site_states[key],ids))
            for key in sort!(collect(keys(status.branching_site_states)))],
        queue=canonical(queue,ids), rng_preview=rand(copy(status.rng),UInt64,16),
        development_time=status.development_time,processed_events=status.processed_events)
    counts = Dict{String,Any}("node_count"=>length(nodes),"event_count"=>length(events),
        "development_site_count"=>length(status.development_sites),"pending_event_count"=>length(queue))
    for node in nodes
        key = "$(MTG.symbol(node))_count"
        counts[key] = get(counts,key,0)+1
    end
    return (;sha256=bytes2hex(sha256(repr(payload))), counts)
end

fingerprint(result::AMAPSim.GeneratedPlant) = fingerprint(result.topology,result.model)

function checkpoint(report, output)
    output === nothing && return
    temporary = output*".partial"
    open(temporary,"w") do io
        TOML.print(io,report;sorted=true)
    end
    mv(temporary,output;force=true)
end

function check_budget(started, budget)
    (time_ns()-started)/1e9 < budget || throw(BudgetStop())
end

function measure!(f, report, phase, iteration, kind, started, budget, output)
    check_budget(started,budget)
    measured = @timed f()
    row = Dict{String,Any}("phase"=>phase,"iteration"=>iteration,"sample_kind"=>kind,
        "evals"=>1,"seconds"=>measured.time,"allocated_bytes"=>measured.bytes,
        "allocation_count"=>Base.gc_alloc_count(measured.gcstats),"gc_seconds"=>measured.gctime,
        "compile_seconds"=>measured.compile_time,"recompile_seconds"=>measured.recompile_time)
    push!(report["measurements"],row)
    checkpoint(report,output)
    return measured.value
end

function source_metadata()
    root = pkgdir(AMAPSim)
    files = [joinpath(root,"Project.toml")]
    for (directory,_,names) in walkdir(joinpath(root,"src"))
        append!(files,[joinpath(directory,name) for name in names if endswith(name,".jl")])
    end
    records = Dict(relpath(path,root)=>sha(path) for path in sort!(files))
    project = Base.active_project()
    manifest = project === nothing ? nothing : joinpath(dirname(project),"Manifest.toml")
    return Dict{String,Any}("package_root"=>root,"source_files"=>records,
        "harness_sha256"=>sha(@__FILE__),"active_project"=>something(project,"unavailable"),
        "active_project_sha256"=>project === nothing ? "unavailable" : sha(project),
        "adjacent_manifest_sha256"=>manifest !== nothing && isfile(manifest) ? sha(manifest) : "unavailable",
        "package_versions"=>Dict(string(nameof(mod))=>string(Base.pkgversion(mod))
            for mod in (AMAPSim,PSE,MTG,PlantGeom)),
        "julia_version"=>string(VERSION),"machine"=>Sys.MACHINE,"cpu"=>Sys.CPU_NAME,
        "threads"=>Threads.nthreads(),"blas_threads"=>LinearAlgebra.BLAS.get_num_threads(),
        "opt_level"=>Int(Base.JLOptions().opt_level),"compile_enabled"=>Int(Base.JLOptions().compile_enabled),
        "inline_enabled"=>Int(Base.JLOptions().can_inline))
end

function pipeline!(report, path, stage, seed, iteration, kind, started, budget, output)
    parameters = measure!(() -> AMAPSim.read_parameters(path),report,"parameter_parsing",iteration,kind,started,budget,output)
    topology = measure!(() -> AMAPSim.build_initial_topology(parameters;stage=0),report,"topology_initialization",iteration,kind,started,budget,output)
    model = measure!(() -> AMAPSim.build_model(topology;development_increment=0.0,parameters,seed),report,"model_construction",iteration,kind,started,budget,output)
    simulation = measure!(() -> AMAPSim.advance_to!(model,stage;outputs=:none),report,"simulation",iteration,kind,started,budget,output)
    topology.plant[:Stage] = stage # Same postcondition as generate_plant.
    before = fingerprint(topology,model)
    tables = measure!(() -> (snapshot=AMAPSim.snapshot_table(topology;attributes=ATTRIBUTES),
        events=AMAPSim.event_table(model),summary=AMAPSim.summary_table(topology)),report,"observation_tables",iteration,kind,started,budget,output)
    manifest = measure!(() -> AMAPSim.run_manifest(model;include_geometry=false),report,"manifest",iteration,kind,started,budget,output)
    after = fingerprint(topology,model)
    before == after || error("observation changed the selected semantic state")
    ids = Dict(UInt64(MTG.node_id(node))=>i for (i,node) in enumerate(MTG.traverse(topology.scene,identity)))
    output_hash = bytes2hex(sha256(repr(canonical((tables,manifest),ids))))
    return (;parameters,topology,model,simulation,fingerprint=after,output_hash,
        retained_bytes=Base.summarysize((topology,model,simulation)))
end

"""Measure one FPA in a Kaimon-controlled child; `samples` counts warm repetitions.

`first_call_label` records whether this is the child's first profile or priming
after another case. `@timed` compilation is reported as a component, without
subtracting it from wall time. All repeats use ordinary StandardSampling/Xoshiro
and a fresh topology/model. Equality is a same-version selected-state check, not
a C++ parity result. Geometry setup is untimed, freshly generated and checked.
"""
function run_case(path::AbstractString;profile=basename(path),stage=2,seed=1,samples=3,
    geometry::Bool=false,geometry_samples=3,budget_seconds=180.0,output=nothing,
    first_call_label="process_first_case")
    stage = AMAPSim._generation_stage(stage)
    seed = AMAPSim._validate_seed(seed,"benchmark seed")
    samples = positive_integer(samples,"samples")
    geometry_samples = positive_integer(geometry_samples,"geometry_samples")
    budget_seconds isa Real && !(budget_seconds isa Bool) && isfinite(budget_seconds) && budget_seconds > 0 ||
        throw(ArgumentError("budget_seconds must be positive and finite"))
    first_call_label in ("process_first_case","priming_after_prior_case") ||
        throw(ArgumentError("invalid first_call_label"))
    path = abspath(path)
    output = output === nothing ? nothing : abspath(output)
    output === nothing || (!ispath(output) && !ispath(output*".partial") && output != path) ||
        throw(ArgumentError("output must be a new report path"))
    report = Dict{String,Any}("schema_version"=>1,"kind"=>"perf1_ordinary_engine_baseline",
        "status"=>"running","profile"=>String(profile),"input_path"=>path,"input_sha256"=>sha(path),
        "stage"=>stage,"seed"=>string(seed),"warm_samples_requested"=>samples,
        "geometry_requested"=>geometry,"soft_budget_seconds"=>Float64(budget_seconds),
        "observation_tables_first_call_unprimed_by_fingerprint"=>true,
        "first_call_label"=>first_call_label,"provenance"=>source_metadata(),
        "measurements"=>Dict{String,Any}[],"repetitions"=>Dict{String,Any}[],
        "exclusions"=>["process_startup_and_package_loading","harness_compilation_and_provenance_collection","gc_before_repetition","fingerprints_and_retained_size","report_io"],
        "fingerprint_scope"=>"selected MTG attributes, event trace, developmental/branching ledgers, queue and copied RNG preview; not all runtime caches",
        "scientific_parity_claim"=>false)
    checkpoint(report,output)
    started = time_ns()
    baseline = nothing
    try
        for iteration in 0:samples
            check_budget(started,budget_seconds)
            GC.gc()
            kind = iteration == 0 ? "first_call" : "warm"
            value = pipeline!(report,path,stage,seed,iteration,kind,started,budget_seconds,output)
            current = (value.fingerprint,value.output_hash)
            baseline === nothing ? (baseline=current) : current == baseline || error("fresh repetitions differ")
            push!(report["repetitions"],Dict("iteration"=>iteration,"sample_kind"=>kind,
                "state_sha256"=>value.fingerprint.sha256,"output_sha256"=>value.output_hash,
                "counts"=>value.fingerprint.counts,"retained_state_bytes"=>value.retained_bytes,
                "observation_nonmutation_checked"=>true,"equal_to_first"=>true))
            checkpoint(report,output)
        end
        if geometry
            geometry_hash = nothing
            for iteration in 0:geometry_samples
                check_budget(started,budget_seconds)
                GC.gc()
                # Setup is intentionally outside geometry timing, never a reused cache.
                result = AMAPSim.generate_plant(path;stage,seed,outputs=:none)
                initial = fingerprint(result.topology,result.model)
                initial == first(baseline) || error("fresh geometry setup differs from simulation baseline")
                kind = iteration == 0 ? "first_geometry_call" : "warm_geometry"
                measure!(() -> AMAPSim.build_geometry!(result;parameters=result.parameters),report,"geometry_construction",iteration,kind,started,budget_seconds,output)
                table = measure!(() -> AMAPSim.geometry_table(result;include_inactive=true,require_geometry=false),report,"geometry_table",iteration,kind,started,budget_seconds,output)
                ids = Dict(UInt64(MTG.node_id(node))=>i for (i,node) in enumerate(MTG.traverse(result.topology.scene,identity)))
                digest = bytes2hex(sha256(repr(canonical(table,ids))))
                geometry_hash === nothing ? (geometry_hash=digest) : digest == geometry_hash || error("fresh geometry results differ")
                report["geometry_table_sha256"] = digest
                report["geometry_table_row_count"] = length(table)
                report["geometry_fingerprint_scope"] = "all geometry_table rows including inactive organs; mesh vertices are not fingerprinted"
                checkpoint(report,output)
            end
        end
        report["status"] = "complete"
    catch error
        report["status"] = error isa BudgetStop ? "budget_exhausted" : "failed"
        error isa BudgetStop || (report["error"] = sprint(showerror,error))
        checkpoint(report,output)
        error isa BudgetStop || rethrow()
    finally
        report["elapsed_seconds_including_untimed_checks"] = (time_ns()-started)/1e9
        checkpoint(report,output)
    end
    return report
end

end # module
