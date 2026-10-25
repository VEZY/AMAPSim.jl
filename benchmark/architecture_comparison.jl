"""Small architecture-only timing probe, called through Kaimon."""
module ArchitectureOrderOfMagnitude
using AMAPSim, PlantSimEngine, Random, SHA, TOML
import MultiScaleTreeGraph as MTG

const INPUTS = (
    rauh="test/fixtures/rauh_stage2_extended_profile_replay/rauh_stage2/input.fpa",
    merisier="test/fixtures/categorical_profile_replay/merisier_stage2/input.fpa",
)
const ROWS = Dict{String,Any}[]

metric(t) = Dict{String,Any}("seconds"=>t.time,
    "compile_seconds"=>t.compile_time, "recompile_seconds"=>t.recompile_time,
    "allocated_bytes"=>t.bytes, "gc_seconds"=>t.gctime)

function checkpoint(output, metadata)
    temporary = output * ".partial"
    open(temporary, "w") do io
        TOML.print(io, Dict("metadata"=>metadata, "samples"=>ROWS); sorted=true)
    end
    mv(temporary, output; force=true)
end

function measure(f, row, name, output, metadata)
    t = @timed Base.invokelatest(f)
    row[name] = metric(t)
    checkpoint(output, metadata)
    return t.value
end

function counts_and_rng(topology, model)
    nodes = MTG.traverse(topology.scene, identity)
    counts = Dict{String,Int}("nodes"=>length(nodes), "axes"=>0,
        "woody_axes"=>0, "simple_organ_axes"=>0, "internodes"=>0,
        "scaffold_internodes"=>0)
    for node in nodes
        attributes = MTG.node_attributes(node)
        nature = get(attributes, :Nature, nothing)
        if MTG.symbol(node) === :Axis
            counts["axes"] += 1
            counts[nature == 2 ? "simple_organ_axes" : "woody_axes"] += 1
        elseif MTG.symbol(node) === :Internode
            if get(attributes, :RuntimeScaffold, false) === true
                counts["scaffold_internodes"] += 1
            else
                counts["internodes"] += 1
            end
        end
    end
    status = PlantSimEngine.model_status(model, topology.plant)
    counts["processed_events"] = status.processed_events
    counts["recorded_events"] = length(status.event_trace)
    preview = rand(copy(status.rng), UInt64, 8)
    return (; counts, signature=bytes2hex(sha256(repr((counts, preview, status.development_time)))))
end

function sample(profile, stage, index, output, metadata, deadline_file)
    GC.gc()
    open(deadline_file * ".partial", "w") do io
        print(io, time() + 180.0)
    end
    mv(deadline_file * ".partial", deadline_file; force=true)
    row = Dict{String,Any}("profile"=>string(profile), "stage"=>Float64(stage),
        "seed"=>1, "sample"=>index, "status"=>"running")
    push!(ROWS, row)
    checkpoint(output, metadata)
    path = joinpath(pkgdir(AMAPSim), getproperty(INPUTS, profile))
    parameters = measure(() -> read_parameters(path), row, "parse", output, metadata)
    topology = measure(() -> build_initial_topology(parameters; stage=0), row, "initialize", output, metadata)
    model = measure(() -> build_model(topology; parameters, seed=1,
        development_increment=0.0), row, "model", output, metadata)
    measure(() -> advance_to!(model, Float64(stage); outputs=:none), row, "growth", output, metadata)
    observed = counts_and_rng(topology, model)
    row["counts"] = observed.counts
    row["signature"] = observed.signature
    row["status"] = "complete"
    row["warm"] = all(row[phase]["compile_seconds"] == row[phase]["recompile_seconds"] == 0.0
        for phase in ("parse", "initialize", "model", "growth"))
    checkpoint(output, metadata)
    rm(deadline_file; force=true)
    @info "Architecture sample complete" profile stage index growth_seconds=row["growth"]["seconds"] compile_seconds=row["growth"]["compile_seconds"] counts=observed.counts
    return row
end

function environment()
    Dict{String,Any}("julia_version"=>string(VERSION), "machine"=>Sys.MACHINE,
        "cpu"=>Sys.CPU_NAME, "threads"=>Threads.nthreads(),
        "opt_level"=>Int(Base.JLOptions().opt_level),
        "compile_enabled"=>Int(Base.JLOptions().compile_enabled),
        "project"=>Base.active_project(), "amapsim_path"=>pkgdir(AMAPSim),
        "plant_sim_engine_path"=>pkgdir(PlantSimEngine),
        "plant_sim_engine_version"=>string(Base.pkgversion(PlantSimEngine)),
        "inputs"=>Dict(string(profile)=>bytes2hex(sha256(read(joinpath(pkgdir(AMAPSim), path))))
            for (profile,path) in pairs(INPUTS)),
        "scope"=>"Architecture only; ordinary RNG seed1; default event trace/site ledger and native dimension bookkeeping enabled; no explicit geometry reconstruction/light/physiology/exports; final counts and copied RNG preview outside clocks")
end

function run_case(profile, stage; output, deadline_file)
    metadata = environment()
    first = sample(profile, stage, 0, output, metadata, deadline_file)
    expected = first["signature"]
    repeats = first["growth"]["seconds"] > 10 ? 1 : 2
    for index in 1:repeats
        current = sample(profile, stage, index, output, metadata, deadline_file)
        current["signature"] == expected || error("counts or RNG changed between repetitions")
    end
    return [(profile=row["profile"], stage=row["stage"], sample=row["sample"],
        growth_seconds=row["growth"]["seconds"], compile_seconds=row["growth"]["compile_seconds"],
        allocated_bytes=row["growth"]["allocated_bytes"], warm=row["warm"], counts=row["counts"])
        for row in ROWS if row["profile"] == string(profile) && row["stage"] == stage]
end
end
