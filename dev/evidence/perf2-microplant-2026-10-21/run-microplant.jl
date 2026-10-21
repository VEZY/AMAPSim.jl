using TOML, SHA, Serialization
loaded = @timed @eval using AMAPSim
using LinearAlgebra
BLAS.set_num_threads(1)
included = @timed include(joinpath(pkgdir(AMAPSim), "dev", "deterministic_replay.jl"))
const Replay = AMAPSimDeterministicReplay
import PlantSimEngine as PSE
import MultiScaleTreeGraph as MTG
input = joinpath(pkgdir(AMAPSim), "reference", "legacy", "cases", "replay_microplant_survival.fpa")
output = ENV["AMAPSIM_MICRO_OUTPUT_DIR"]
mkpath(output)
metric(t) = Dict("seconds"=>t.time,"compile_seconds"=>t.compile_time,
    "recompile_seconds"=>t.recompile_time,"allocated_bytes"=>t.bytes,"gc_seconds"=>t.gctime)
report = Dict{String,Any}("status"=>"running", "julia"=>string(VERSION),
    "source"=>pathof(AMAPSim),"project"=>Base.active_project(),
    "compile_enabled"=>Base.JLOptions().compile_enabled,"opt_level"=>Base.JLOptions().opt_level,
    "inline_enabled"=>Base.JLOptions().can_inline,"threads"=>Threads.nthreads(),
    "blas_threads"=>BLAS.get_num_threads(),"input_sha256"=>bytes2hex(sha256(read(input))),
    "package_load"=>metric(loaded),"helper_include"=>metric(included),"calls"=>Any[])
function checkpoint()
    open(joinpath(output,"microplant.toml"),"w") do io
        TOML.print(io,report;sorted=true)
    end
end
checkpoint()
println("MICROPLANT_FIRST_CALL_BEGIN");flush(stdout)
for uniform in (0.25,0.75,0.25,0.75)
    GC.gc()
    timed = @timed Replay.replay_microplant(input,[uniform])
    run = timed.value
    # Record timing before any fingerprint/report helper compilation.
    row = Dict{String,Any}("uniform"=>uniform,"timing"=>metric(timed))
    push!(report["calls"],row);checkpoint()
    println("MICROPLANT_CALL uniform=",uniform," timing=",metric(timed));flush(stdout)
    # No raw random previews: this RNG must reject requests outside its law.
    if !isdefined(Main,:AMAPSimPerf1)
        include(joinpath(pkgdir(AMAPSim),"benchmark","perf1_baseline.jl"))
    end
    status = PSE.model_status(run.result.model,run.result.topology.plant)
    nodes = MTG.traverse(run.result.topology.scene,identity)
    ids = Dict(UInt64(MTG.node_id(node))=>i for (i,node) in enumerate(nodes))
    queue = sort!(collect(values(status.event_queue.events));by=AMAPSim.event_priority)
    payload = (snapshot=AMAPSimPerf1.canonical(AMAPSimPerf1.selected_snapshot(nodes),ids),
        events=AMAPSimPerf1.canonical(status.event_trace,ids),
        development_sites=AMAPSimPerf1.canonical(status.development_sites,ids),
        branching_sites=AMAPSimPerf1.canonical(status.branching_site_states,ids),
        bud_states=AMAPSimPerf1.canonical(status.bud_states,ids),
        queue=AMAPSimPerf1.canonical(queue,ids),development_time=status.development_time,
        processed_events=status.processed_events)
    before = (cursor=run.rng.cursor,values=copy(run.rng.values),draws=copy(run.rng.draws))
    io=IOBuffer();serialize(io,copy(run.rng));bytes=take!(io)
    row["state_repr"]=repr(payload)
    row["state_sha256"]=bytes2hex(sha256(row["state_repr"]))
    row["rng_hex"]=bytes2hex(bytes)
    row["draws_repr"]=repr(run.rng.draws)
    row["cursor"]=run.rng.cursor
    row["node_count"]=length(nodes)
    row["event_count"]=length(run.events)
    public_outputs=(snapshot=AMAPSim.snapshot_table(run.result),
        events=AMAPSim.event_table(run.result),summary=AMAPSim.summary_table(run.result))
    row["outputs_repr"]=repr(AMAPSimPerf1.canonical(public_outputs,ids))
    @assert before == (cursor=run.rng.cursor,values=run.rng.values,draws=run.rng.draws)
    @assert run.rng.cursor==2 && length(run.rng.draws)==1 && length(run.events)==1
    @assert only(run.events).survived == (uniform==0.25)
    row["extraction_rng_unchanged"]=true
    checkpoint()
end
report["status"]="complete";checkpoint()
println("MICROPLANT_COMPLETE");flush(stdout)
