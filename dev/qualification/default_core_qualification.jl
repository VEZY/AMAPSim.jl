"""Default public MTG/PSE qualification; run each source package in its own Julia world.

Actual numeric types/bits, array types/shapes, node/ObjectId values, all MTG
attributes/statuses, event state, RNG and retained outputs are included. Only
private `plan` payloads normalize the old NamedTuple/new record representation.
No whole-object binary Serialization is used.
"""
module DefaultCoreQualification
using AMAPSim, SHA, TOML
import PlantSimEngine as PSE
import MultiScaleTreeGraph as MTG
const ROOT=realpath(pkgdir(AMAPSim))
const PLAN_FIELDS=(
    :reference_age,:starts_growth_unit,:starts_cycle,:growth_unit_sympody,:cycle_sympody,
    :starts_neoformed_zone,:creates_test_site,:zone_kind,:zone_test_index,:realized,
    :cycle_ended,:growth_unit_ended,:axis_ended,:mortality_position,:mortality_death_position,
    :survived,:bud_died,:cycle_tail_test_count,:cycle_tail_survival_test_count,
    :theoretical_growth_unit_test_count,:theoretical_growth_unit_end_time,
    :theoretical_growth_unit_duration,:branch_position,:branching_zone_index,
    :bearer_axis_internode_index,:immediate_branches,:floating_cleanup_lateral_indices,:next_time,
)
label(T)=sprint(show,T;context=(:module=>nothing,:compact=>false))
Base.@nospecializeinfer function tree(@nospecialize(x), key::Symbol=:none)
    if x===nothing || ismissing(x) || x isa Union{Symbol,AbstractString,Char}
        return x
    elseif x isa MTG.Node
        return (node_reference=tree(MTG.node_id(x)),)
    elseif x isa PSE.ObjectId
        return (object_id=tree(x.value),)
    elseif key===:plan
        names=Tuple(propertynames(x))
        names==PLAN_FIELDS || error("unexpected private apical payload schema")
        return (apical_payload=[(name=name,actual_type=label(typeof(getproperty(x,name))),
            value=tree(getproperty(x,name),name)) for name in names],)
    elseif x isa AbstractFloat
        isbitstype(typeof(x)) || error("qualifier requires explicit non-bit floating encoding")
        return (numeric_type=label(typeof(x)),bits=bitstring(x))
    elseif x isa Number
        return (numeric_type=label(typeof(x)),value=x)
    elseif x isa Enum
        return (enum_type=label(typeof(x)),value=Int(x))
    elseif x isa PSE.Status
        return (status=[(name=name,value=tree(getproperty(x,name),name)) for name in sort!(collect(keys(x));by=String)],)
    elseif x isa AbstractDict
        entries=[(key=tree(k),value=tree(v,k isa Symbol ? k : :none)) for (k,v) in x]
        return (key_type=label(keytype(x)),value_type=label(valtype(x)),
            entries=sort!(entries;by=row->repr(row.key)))
    elseif x isa NamedTuple
        return (named_fields=[(name=name,value=tree(getproperty(x,name),name)) for name in keys(x)],)
    elseif x isa Tuple
        return (tuple=Any[tree(value) for value in x],)
    elseif x isa AbstractArray
        return (element_type=label(eltype(x)),shape=size(x),
            values=Any[tree(value) for value in x])
    elseif x isa Ptr
        error("raw pointer encountered in qualification data; explicit admission is required")
    elseif x isa Type
        return (type=label(x),)
    end
    return (record_type=label(typeof(x)),fields=[(name=name,value=tree(getfield(x,name),name))
        for name in fieldnames(typeof(x))])
end
fingerprint_hash(value)=bytes2hex(sha256(repr(value)))
function graph(scene)
    [(id=tree(MTG.node_id(node)),parent=MTG.parent(node)===nothing ? nothing : tree(MTG.node_id(MTG.parent(node))),
        children=tree(MTG.node_id.(MTG.children(node))),link=MTG.link(node),symbol=MTG.symbol(node),
        index=MTG.index(node),scale=MTG.scale(node),attributes=tree(Dict(pairs(MTG.node_attributes(node)))))
        for node in MTG.traverse(scene,identity)]
end
function work(state)
    nodes=MTG.traverse(state.scene,identity)
    plants=collect(PSE.model_objects(state.model;scale=:Plant))
    traces=Any[row for plant in plants for row in plant.status.event_trace]
    return (nodes=length(nodes),objects=length(PSE.model_objects(state.model)),plants=length(plants),
        processed_events=sum(plant.status.processed_events for plant in plants),
        failed_tests=count(row->hasproperty(row,:realized) && !row.realized,traces),
        mortality_events=count(row->hasproperty(row,:bud_died) && row.bud_died,traces),
        cycle_tail_events=count(row->hasproperty(row,:cycle_tail_test_count) && row.cycle_tail_test_count>0,traces),
        sympodial_nodes=count(node->get(MTG.node_attributes(node),:SympodialTransition,false)===true,nodes),
        retained_streams=length(PSE.outputs(state.simulation)),
        retained_samples=sum(length,values(PSE.outputs(state.simulation));init=0))
end
function fingerprint(state)
    objects=sort!(collect(PSE.model_objects(state.model));by=obj->obj.id.value)
    registry=[(id=tree(obj.id),parent=tree(obj.parent),children=tree(obj.children),
        scale=obj.scale,kind=obj.kind,species=obj.species,name=obj.name,
        geometry=tree(PSE.geometry(obj)),status=tree(obj.status)) for obj in objects]
    streams=sort!([(key=tree(key),samples=tree(samples)) for (key,samples) in PSE.outputs(state.simulation)];by=row->repr(row.key))
    rng=[(id=tree(obj.id),state=tree(obj.status.rng)) for obj in objects if obj.scale===:Plant]
    data=(graph=graph(state.scene),registry=registry,streams=streams,
        event_table=tree(AMAPSim.event_table(state.model)),rng=rng)
    return (all=fingerprint_hash(data),graph=fingerprint_hash(data.graph),registry=fingerprint_hash(registry),
        streams=fingerprint_hash(streams),events=fingerprint_hash(data.event_table),rng=fingerprint_hash(rng),data=data)
end
function author(input;copies=1,time_type=Float64,increment=0.5,seed=17)
    copies in (1,4) || error("qualification plant count must be1 or4")
    time_type in (Float32,Float64) || error("qualification clock must be Float32/64")
    parameters=AMAPSim.read_parameters(input)
    topology=AMAPSim.build_initial_topology(parameters;plant_index=1)
    for index in 2:copies
        AMAPSim.add_initial_plant!(topology.scene,parameters;plant_index=index,
            position=(2.0*(index-1),0.0,0.0))
    end
    model=AMAPSim.build_model(topology.scene;parameters,seed,time_type,
        development_increment=time_type(increment))
    return (parameters,topology,scene=topology.scene,model)
end
function prepare(input;copies=1,time_type=Float64,increment=0.5,seed=17,outputs=:all)
    authored=author(input;copies,time_type,increment,seed)
    simulation=PSE.run!(authored.model;steps=0,outputs)
    return merge(authored,(simulation=simulation,))
end
plain(x::Symbol)=String(x)
plain(x::NamedTuple)=Dict(String(k)=>plain(v) for (k,v) in pairs(x))
plain(x::AbstractVector)=map(plain,x)
plain(x)=x
function run_case(input,destination;copies=1,time_type=Float64,increment=0.5,steps=2,seed=17,outputs=:all)
    mkpath(destination)
    state=prepare(input;copies,time_type,increment,seed,outputs)
    rows=NamedTuple[]
    for step in 0:steps
        step==0 || PSE.continue!(state.simulation;steps=1)
        fp=fingerprint(state)
        open(joinpath(destination,"boundary-$step.record"),"w") do io
            print(io,repr(fp.data))
        end
        push!(rows,(step,all=fp.all,graph=fp.graph,registry=fp.registry,
            streams=fp.streams,events=fp.events,rng=fp.rng,
            nodes=length(MTG.traverse(state.scene,identity)),objects=length(PSE.model_objects(state.model))))
        open(joinpath(destination,"progress.toml"),"w") do io
            TOML.print(io,Dict("rows"=>plain(rows),"complete"=>step==steps))
        end
    end
    path=joinpath(destination,"plant.mtg")
    AMAPSim.write_plant(path,state.scene;format=:mtg,overwrite=true)
    readback=AMAPSim.read_plant(path;format=:mtg)
    report=(source_root=ROOT,pse_root=realpath(pkgdir(PSE)),julia_version=string(VERSION),
        input_sha256=bytes2hex(sha256(read(input))),copies,clock=label(time_type),increment,
        steps,seed,outputs,rows,work=work(state),export_sha256=bytes2hex(sha256(read(path))),
        readback_sha256=fingerprint_hash(graph(readback)),comparison="full logical values/types/bits; private plan nominal container only normalized")
    open(joinpath(destination,"result.toml"),"w") do io
        TOML.print(io,plain(report))
    end
    return state
end
end
