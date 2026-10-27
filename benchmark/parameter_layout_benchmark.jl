"""Bounded full-growth check of parameter storage. Run only through Kaimon.

A reference file from the original implementation is required. Every sample
checks scientific attributes/topology, the recorded bud/site/branch/event fields,
pending event records, registry and complete RNG state. Scheduler counters and
other private runtime slots are outside this fingerprint. Fingerprints and
explicit GC are outside clocks.
There is no alternate topology, selective status policy or parameter evaluator.
"""
module ParameterLayoutBenchmark
using AMAPSim, TOML, SHA
import PlantSimEngine as PSE
import MultiScaleTreeGraph as MTG
include("mutation_layer_benchmark.jl")
const L=AMAPSimMutationLayers
const REPORT=Dict{String,Any}("cases"=>Any[])
function save(output)
    open(output*".partial","w") do io
        TOML.print(io,L._toml(REPORT);sorted=true)
    end
    mv(output*".partial",output;force=true)
end
function prepare(parameters)
    topology=build_initial_topology(parameters;stage=0)
    model=build_model(topology;parameters,seed=1,development_increment=0.0)
    simulation=PSE.run!(model;steps=0,outputs=:none)
    return (;topology,model,simulation)
end
function grow!(state,stage)
    PSE.model_status(state.model,state.topology.plant).development_increment=Float64(stage)
    PSE.continue!(state.simulation;steps=1)
    return nothing
end
function sample(profile,stage;input_root)
    parsing=@timed read_parameters(joinpath(input_root,getproperty(L.INPUTS,profile)))
    initialization=@timed prepare(parsing.value)
    state=initialization.value
    GC.gc()
    growth=@timed grow!(state,stage)
    phases=Dict{String,Any}("parsing"=>L.metric(parsing),"initialization"=>L.metric(initialization),"growth"=>L.metric(growth))
    for (name,field) in (("seconds",:time),("allocated_bytes",:bytes),("compile_seconds",:compile_time),("recompile_seconds",:recompile_time))
        phases["complete_"*name]=sum(getproperty(phase,field) for phase in (parsing,initialization,growth))
    end
    return (;phases,graph=L.B.scientific_fingerprint(state.topology.scene),
        runtime=L.runtime_fingerprint(state),registry=L.registry_fingerprint(state),
        processed_events=PSE.model_status(state.model,state.topology.plant).processed_events)
end
function check_reference(current,reference)
    @assert current.graph.sha256==reference["scientific"]["sha256"]
    @assert current.graph.node_count==reference["scientific"]["node_count"]
    @assert current.graph.counts==reference["scientific"]["counts"]
    @assert current.runtime.state_sha256==reference["runtime"]["state_sha256"]
    @assert current.runtime.rng_sha256==reference["runtime"]["rng_sha256"]
    @assert current.registry==reference["registry"]
    @assert current.processed_events==reference["processed_events"]
    return nothing
end
function run(;output,reference,input_root=pkgdir(AMAPSim),cases=((:rauh,8.0),(:merisier,6.0)),repetitions=2,label="reference_records")
    controls=TOML.parsefile(reference)["cases"]
    REPORT["environment"]=Dict("julia"=>string(VERSION),"cpu"=>Sys.CPU_NAME,"machine"=>Sys.MACHINE,
        "threads"=>Threads.nthreads(),"opt_level"=>Int(Base.JLOptions().opt_level),
        "amapsim"=>pkgdir(AMAPSim),"pse"=>pkgdir(PSE),"mtg"=>pkgdir(MTG),
        "scope"=>"Normal complete architecture path, native geometry bookkeeping, no mesh/light/physiology; no prototype dependency API or runtime marker; hashes outside clocks",
        "first_observation"=>"Retained separately; warm summaries exclude it and require zero compilation/recompilation")
    for (profile,stage) in cases
        control=only(row for row in controls if row["profile"]==string(profile)&&row["stage"]==stage&&row["variant"]=="current")
        row=Dict{String,Any}("profile"=>string(profile),"stage"=>Float64(stage),"variant"=>label,"measurements"=>Any[])
        push!(REPORT["cases"],row)
        for iteration in 0:repetitions
            @info "parameter layout confirmation" profile stage iteration
            current=sample(profile,stage;input_root)
            check_reference(current,control)
            push!(row["measurements"],current.phases)
            row["scientific"]=current.graph;row["runtime"]=current.runtime;row["registry"]=current.registry
            row["processed_events"]=current.processed_events
            row["measured_state_rng_equal"]=true
            REPORT["phase"]="sample-complete";save(output)
        end
    end
    REPORT["phase"]="complete";save(output)
    return (;cases=length(cases),state_rng_equal=true,output)
end
end
