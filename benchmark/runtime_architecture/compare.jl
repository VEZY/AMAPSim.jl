"""Controlled full AMAPSim backend comparison. Execute only through Kaimon.

All variants retain the ordinary FPA laws, event queue, geometry-observation
cadence and scientific outputs. The arena uses experimental upstream branches.
"""
module RuntimeArchitectureComparison
using AMAPSim, SHA, Serialization, TOML
import PlantSimEngine as PSE
import MultiScaleTreeGraph as MTG
if !isdefined(Main,:ArchitectureArenaPrototype)
    Base.include(Main,joinpath(@__DIR__,"arena.jl"))
end
const Arena=Main.ArchitectureArenaPrototype
include(joinpath(@__DIR__,"..","mutation_layer_benchmark.jl"))
const L=AMAPSimMutationLayers
const B=L.B
const REPORT=Dict{String,Any}("cases"=>Any[])
const REFERENCE=Dict{Tuple{Symbol,Float64},Any}()
const VARIANTS=(:current,:indexed,:shared,:arena)
mutable struct ArchitectureRuntime{N}
    root::N
    variant::Symbol
end
metric(t)=L.metric(t)
function save(output)
    open(output*".partial","w") do io;TOML.print(io,L._toml(REPORT);sorted=true);end
    mv(output*".partial",output;force=true)
end
function scientific(root)
    nodes=sort!(MTG.traverse(root,identity;type=typeof(root));by=MTG.node_id)
    io=IOBuffer();ctx=SHA.SHA2_256_CTX();counts=Dict{String,Int}()
    for node in nodes
        serialize(io,B._scientific_row(node));SHA.update!(ctx,take!(io))
        key=string(MTG.symbol(node));counts[key]=get(counts,key,0)+1
    end
    return (;sha256=bytes2hex(SHA.digest!(ctx)),node_count=length(nodes),counts)
end
function install_runtime!(model,plant,variant)
    old=PSE.model_status(model,plant)
    runtime=ArchitectureRuntime(plant,variant)
    refs=merge(getfield(old,:vars),(architecture_runtime=Ref(runtime),))
    PSE._replace_model_object_status!(model,PSE.object_id(model,plant),PSE.Status(refs))
    @assert PSE.model_status(model,plant).architecture_runtime===runtime
    return nothing
end
function prepare(parameters,variant)
    topology=build_initial_topology(parameters;stage=0)
    variant===:arena&&(topology=Arena.convert_topology(topology))
    factory=variant in (:shared,:arena) ? Arena.shared_status : nothing
    model=build_model(topology;parameters,seed=1,development_increment=0.0,
        indexed_axis_planning=variant!==:current,status_factory=factory)
    if variant in (:shared,:arena)
        # Initial imports use the ordinary AMAPSim initializer. Rebind only
        # fields that exactly match source attrs; private runtime cells and
        # explicit overlays retain their original refs. Each sample owns its
        # graph, so these aliases never join independent simulations.
        for object in PSE.model_objects(model)
            node=PSE.source_node(model,object);old=object.status
            old isa PSE.Status||continue
            attrs=MTG.node_attributes(node);names=propertynames(old)
            cells=map(names) do key
                value=old[key]
                if key!==:node&&haskey(attrs,key)&&attrs[key]===value
                    MTG.attribute_ref(node,key,value===nothing ? Any : typeof(value))
                else
                    PSE.refvalue(old,key)
                end
            end
            PSE._replace_model_object_status!(model,object.id,PSE.Status(NamedTuple{names}(cells)))
        end
    end
    install_runtime!(model,topology.plant,variant)
    simulation=PSE.run!(model;steps=0,outputs=:none)
    return (;topology,model,simulation)
end
function grow!(state,stage)
    PSE.model_status(state.model,state.topology.plant).development_increment=Float64(stage)
    PSE.continue!(state.simulation;steps=1)
    return nothing
end
function one_sample(profile,stage,variant;prepare_parameters=identity,prepare_state=prepare,input_root=pkgdir(AMAPSim))
    parsing=@timed read_parameters(joinpath(input_root,getproperty(L.INPUTS,profile)))
    compiled=@timed prepare_parameters(parsing.value)
    initialized=@timed prepare_state(compiled.value,variant);state=initialized.value
    GC.gc();growth=@timed grow!(state,stage)
    projection=@timed (variant===:arena ? Arena.materialize(state.topology.scene) : state.topology.scene)
    graph=scientific(state.topology.scene);projected=scientific(projection.value)
    @assert graph==projected
    runtime=L.runtime_fingerprint(state);registry=L.registry_fingerprint(state)
    status=PSE.model_status(state.model,state.topology.plant)
    @assert status.architecture_runtime.root===state.topology.plant
    phases=Dict{String,Any}("parsing"=>metric(parsing),"runtime_parameters"=>metric(compiled),"initialization"=>metric(initialized),"growth"=>metric(growth),"ordinary_mtg_projection"=>metric(projection))
    phases["complete_seconds"]=parsing.time+compiled.time+initialized.time+growth.time+projection.time
    phases["complete_allocated_bytes"]=parsing.bytes+compiled.bytes+initialized.bytes+growth.bytes+projection.bytes
    phases["complete_compile_seconds"]=parsing.compile_time+compiled.compile_time+initialized.compile_time+growth.compile_time+projection.compile_time
    phases["complete_recompile_seconds"]=parsing.recompile_time+compiled.recompile_time+initialized.recompile_time+growth.recompile_time+projection.recompile_time
    return (;phases,graph,runtime,registry,processed_events=status.processed_events)
end
function run_case(profile,stage,variant;output,repetitions=3,prepare_parameters=identity,prepare_state=prepare,input_root=pkgdir(AMAPSim),label=string(variant))
    variant in VARIANTS||error("unknown backend")
    key=(profile,Float64(stage))
    haskey(REFERENCE,key)||(variant===:current&&label=="current")||
        throw(ArgumentError("run the current control first for this profile and stage"))
    REPORT["environment"]=Dict("julia"=>string(VERSION),"amapsim"=>pkgdir(AMAPSim),"pse"=>pkgdir(PSE),"mtg"=>pkgdir(MTG),"opt_level"=>Int(Base.JLOptions().opt_level),"threads"=>Threads.nthreads())
    row=Dict{String,Any}("profile"=>string(profile),"stage"=>Float64(stage),"variant"=>label,"measurements"=>Any[])
    push!(REPORT["cases"],row);REPORT["phase"]="starting-"*label;save(output)
    for i in 0:repetitions
        @info "architecture comparison" profile stage variant=label iteration=i
        current=one_sample(profile,stage,variant;prepare_parameters,prepare_state,input_root)
        reference=get!(REFERENCE,key) do;current;end
        @assert (current.graph,current.runtime,current.registry,current.processed_events)==(reference.graph,reference.runtime,reference.registry,reference.processed_events)
        push!(row["measurements"],current.phases)
        row["scientific_equal"]=true;row["complete_state_rng_equal"]=true;row["projection_equal"]=true
        row["scientific"]=current.graph;row["runtime"]=current.runtime;row["registry"]=current.registry;row["processed_events"]=current.processed_events
        REPORT["phase"]="sample-complete-"*label*"-"*string(i);save(output)
    end
    REPORT["phase"]="case-complete";save(output)
    return (profile,stage,variant=label,nodes=row["scientific"].node_count,state_rng_equal=true,observations=length(row["measurements"]))
end
end
