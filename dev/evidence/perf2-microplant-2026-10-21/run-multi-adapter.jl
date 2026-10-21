# Kaimon-controlled fresh child; all modules are loaded before timed generation.
using AMAPSim, TOML, SHA, Serialization, LinearAlgebra
import PlantSimEngine as PSE
import MultiScaleTreeGraph as MTG
BLAS.set_num_threads(1)
module MicroAdapterA
    using AMAPSim
    include(joinpath(pkgdir(AMAPSim),"dev","deterministic_replay.jl"))
end
module MicroAdapterB
    using AMAPSim
    include(joinpath(pkgdir(AMAPSim),"dev","deterministic_replay.jl"))
end
module MicroAdapterC
    using AMAPSim
    include(joinpath(pkgdir(AMAPSim),"dev","deterministic_replay.jl"))
end
include(joinpath(pkgdir(AMAPSim),"benchmark","perf1_baseline.jl"))
input = joinpath(pkgdir(AMAPSim),"reference","legacy","cases","replay_microplant_survival.fpa")
directory = ENV["AMAPSIM_MICRO_OUTPUT_DIR"]
mkpath(directory)
output = joinpath(directory,"multi-adapter.toml")
ispath(output) && error("multi-adapter output already exists")
metric(t) = Dict("seconds"=>t.time,"compile_seconds"=>t.compile_time,
    "recompile_seconds"=>t.recompile_time,"allocated_bytes"=>t.bytes,
    "allocation_count"=>Base.gc_alloc_count(t.gcstats),"gc_seconds"=>t.gctime)
report = Dict{String,Any}("status"=>"running","julia"=>string(VERSION),
    "source"=>pathof(AMAPSim),"project"=>Base.active_project(),"threads"=>Threads.nthreads(),
    "blas_threads"=>BLAS.get_num_threads(),"opt_level"=>Base.JLOptions().opt_level,
    "compile_enabled"=>Base.JLOptions().compile_enabled,"inline_enabled"=>Base.JLOptions().can_inline,
    "input_sha256"=>bytes2hex(sha256(read(input))),"all_helpers_loaded_before_first_call"=>true,
    "helper_sha256"=>bytes2hex(sha256(read(joinpath(pkgdir(AMAPSim),"dev","deterministic_replay.jl")))),
    "perf1_sha256"=>bytes2hex(sha256(read(joinpath(pkgdir(AMAPSim),"benchmark","perf1_baseline.jl")))),"calls"=>Any[])
function checkpoint()
    open(output*".partial","w") do io; TOML.print(io,report;sorted=true); end
    mv(output*".partial",output;force=true)
end
checkpoint()
for (name,adapter) in (("A",MicroAdapterA.AMAPSimDeterministicReplay),
    ("B",MicroAdapterB.AMAPSimDeterministicReplay),("C",MicroAdapterC.AMAPSimDeterministicReplay))
    GC.gc()
    println("MULTI_ADAPTER_BEGIN namespace=",name," epoch_seconds=",time());flush(stdout)
    timed = @timed adapter.replay_microplant(input,[0.25])
    run = timed.value
    row = Dict{String,Any}("namespace"=>name,"timing"=>metric(timed))
    push!(report["calls"],row);checkpoint()
    println("MULTI_ADAPTER_GENERATED namespace=",name," timing=",metric(timed));flush(stdout)
    status = PSE.model_status(run.result.model,run.result.topology.plant)
    reference = PSE.refvalue(status,:rng)
    row["actual_rng_type"] = string(typeof(run.rng))
    row["rng_reference_type"] = string(typeof(reference))
    row["rng_reference_value_type"] = string(typeof(reference[]))
    row["status_type"] = string(typeof(status))
    row["status_type_sha256"] = bytes2hex(sha256(row["status_type"]))
    nodes = MTG.traverse(run.result.topology.scene,identity)
    ids = Dict(UInt64(MTG.node_id(node))=>i for (i,node) in enumerate(nodes))
    before = (values=copy(run.rng.values),probability=run.rng.probability,cursor=run.rng.cursor,draws=copy(run.rng.draws))
    payload = (snapshot=AMAPSim.snapshot_table(run.result),events=AMAPSim.event_table(run.result),summary=AMAPSim.summary_table(run.result))
    row["outputs_repr"] = repr(AMAPSimPerf1.canonical(payload,ids))
    row["outputs_sha256"] = bytes2hex(sha256(row["outputs_repr"]))
    row["rng_fields"] = Dict("values"=>before.values,"probability"=>before.probability,"cursor"=>before.cursor,
        "draws"=>[Dict(string(key)=>value for (key,value) in pairs(draw)) for draw in before.draws])
    buffer = IOBuffer();serialize(buffer,copy(run.rng));row["rng_serialized_hex"] = bytes2hex(take!(buffer))
    @assert reference[] === run.rng === status.rng
    @assert before == (values=run.rng.values,probability=run.rng.probability,cursor=run.rng.cursor,draws=run.rng.draws)
    @assert run.rng.cursor == 2 && length(run.events) == 1 && length(run.rng.draws) == 1
    row["extraction_rng_unchanged"] = true
    @assert row["outputs_repr"] == first(report["calls"])["outputs_repr"]
    checkpoint()
end
report["status"] = "complete";checkpoint()
println("MULTI_ADAPTER_COMPLETE");flush(stdout)
