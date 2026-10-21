# Start only through Kaimon; the parent enforces the 360-second hard limit.
using TOML, SHA, LinearAlgebra
load_timing = @timed @eval using AMAPSim
import PlantSimEngine as PSE
import MultiScaleTreeGraph as MTG
BLAS.set_num_threads(1)
include_timing = @timed include(joinpath(pkgdir(AMAPSim), "benchmark", "perf2_compilation.jl"))
const Perf = AMAPSimPerf2
const STARTED = time_ns()
const SOFT_BUDGET = 330.0
const PROFILE = ENV["AMAPSIM_PERF2_PROFILE"]
const OUTPUT = ENV["AMAPSIM_PERF2_OUTPUT_DIR"]
mkpath(OUTPUT)

metric(t) = Dict("seconds"=>t.time, "compile_seconds"=>t.compile_time,
    "recompile_seconds"=>t.recompile_time, "allocated_bytes"=>t.bytes,
    "allocation_count"=>Base.gc_alloc_count(t.gcstats), "gc_seconds"=>t.gctime)
remaining() = SOFT_BUDGET - (time_ns()-STARTED)/1e9
function check_budget()
    remaining() > 0 || error("driver soft budget exhausted")
end
function save(name, value)
    open(joinpath(OUTPUT, name), "w") do io
        TOML.print(io, value; sorted=true)
    end
end

# Every field is projected, including all nested mutable vectors. The regular
# PERF-1 fingerprint deliberately selects MTG fields and omits bud_states.
function bud_projection(result)
    nodes = MTG.traverse(result.topology.scene, identity)
    ids = Dict(UInt64(MTG.node_id(node))=>i for (i,node) in enumerate(nodes))
    status = PSE.model_status(result.model, result.topology.plant)
    rows = [(bud_id=Perf.Perf1.canonical(id,ids,"bud_id"),
        fields=Perf.Perf1.canonical(status.bud_states[id],ids))
        for id in sort!(collect(keys(status.bud_states)))]
    return repr(rows)
end

function copy_batch(f::F, states, repetitions) where {F}
    copies = Vector{eltype(states)}(undef, length(states)*repetitions)
    position = 0
    for _ in 1:repetitions, state in states
        position += 1
        copies[position] = f(state)
    end
    return copies
end

function diagnostic(profile, stage)
    check_budget()
    path = joinpath(pkgdir(AMAPSim), first(Perf.INPUTS[profile]))
    result = AMAPSim.generate_plant(path; stage, seed=1, outputs=:none)
    status = PSE.model_status(result.model, result.topology.plant)
    before = Perf.state_record(result)
    projection = bud_projection(result)
    output_sha = Perf.output_hash(result)
    before == Perf.state_record(result) || error("diagnostic output mutated state/RNG")
    projection == bud_projection(result) || error("diagnostic output mutated bud states")
    projection_path = "stage$(stage)-bud-states.txt"
    write(joinpath(OUTPUT,projection_path), projection)
    ids = sort!(collect(keys(status.bud_states)))
    states = [status.bud_states[id] for id in ids]
    isempty(states) && error("copy benchmark requires real retained buds")
    active = isdefined(AMAPSim,:_copy_apical_bud_state) ?
        AMAPSim._copy_apical_bud_state : deepcopy
    methods = (("deepcopy_control",deepcopy),("active_engine_copy",active))
    # Both implementations are warmed outside the timer. Each timed batch
    # returns fresh copies; the source buds are read-only and never reused as
    # a mutating simulation sample.
    for (_,f) in methods
        copy_batch(f,states,1)
    end
    measurements = Any[]
    for iteration in 1:5, (name,f) in methods
        check_budget()
        GC.gc()
        timed = @timed copy_batch(f,states,10)
        copied = timed.value
        length(copied) == length(states)*10 || error("missing copies")
        all(copied[i] !== states[mod1(i,length(states))] for i in eachindex(copied)) ||
            error("copy returned its mutable source")
        push!(measurements,merge(metric(timed),Dict("implementation"=>name,
            "iteration"=>iteration,"copies"=>length(copied),"evals"=>1)))
    end
    before == Perf.state_record(result) || error("copy batch mutated state/RNG")
    projection == bud_projection(result) || error("copy batch mutated source buds")
    return Dict("state"=>before,"output_sha256"=>output_sha,
        "complete_bud_projection_path"=>projection_path,
        "complete_bud_projection_sha256"=>bytes2hex(sha256(projection)),
        "complete_bud_projection_bytes"=>ncodeunits(projection),
        "retained_bud_count"=>length(states),
        "copy_implementation"=>active === deepcopy ? "deepcopy" : "targeted",
        "source_buds_and_rng_unchanged"=>true,"copy_measurements"=>measurements)
end

metadata = Dict{String,Any}("profile"=>PROFILE,"status"=>"running",
    "package_load"=>metric(load_timing),"harness_include"=>metric(include_timing),
    "source"=>pathof(AMAPSim),"project"=>Base.active_project(),
    "julia"=>string(VERSION),"threads"=>Threads.nthreads(),
    "blas_threads"=>BLAS.get_num_threads(),"hard_budget_seconds"=>360,
    "soft_budget_seconds_after_include"=>SOFT_BUDGET,
    "cases"=>Dict{String,Any}())
save("driver-metadata.toml",metadata)
for stage in (2,3)
    check_budget()
    println("BUD_COPY_STAGE_BEGIN profile=",PROFILE," stage=",stage);flush(stdout)
    timed = @timed report = Perf.run_case(PROFILE; stage,seed=1,samples=3,
        engine_phases=true,outputs=true,geometry=false,mesh=false,
        budget_seconds=remaining(),output=joinpath(OUTPUT,"stage$(stage).toml"),
        first_call_label=stage==2 ? "process_first_case" : "priming_after_prior_case",
        package_loading=metric(load_timing))
    report["status"] == "complete" || error("incomplete performance case")
    extra = diagnostic(PROFILE,stage)
    extra["state"] == first(report["public_repetitions"])["state"] ||
        error("extra fresh plant differs from measured plants")
    extra["output_sha256"] == first(report["public_repetitions"])["output_sha256"] ||
        error("extra fresh outputs differ from measured plants")
    save("stage$(stage)-copy.toml",extra)
    metadata["cases"]["stage$(stage)"] = metric(timed)
    save("driver-metadata.toml",metadata)
    println("BUD_COPY_STAGE_COMPLETE profile=",PROFILE," stage=",stage,
        " retained_buds=",extra["retained_bud_count"]," elapsed_seconds=",(time_ns()-STARTED)/1e9)
    flush(stdout)
end
metadata["status"] = "complete"
metadata["elapsed_seconds_after_include"] = (time_ns()-STARTED)/1e9
save("driver-metadata.toml",metadata)
println("BUD_COPY_MEASUREMENTS_COMPLETE");flush(stdout)
