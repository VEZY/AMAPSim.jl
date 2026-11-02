"""Ordinary PSE source-port parity against an explicitly supplied untouched checkout.

Both development engines use the same byte-identical package scientific src/
files. No alternative executor or copied botanical equations are involved.
"""
module NativeTypingParity
using AMAPSim, PlantSimEngine, Test, SHA, TOML
const PSE=PlantSimEngine
const PORT=realpath(pkgdir(AMAPSim))
const FINGERPRINT_EPOCH=2

PSE.@process "native_typing_parity_observation" verbose=false
struct ObserveLength <: AbstractNative_Typing_Parity_ObservationModel end
PSE.inputs_(::ObserveLength)=(Length=PSE.Required(Real),)
PSE.outputs_(::ObserveLength)=(length_seen=0.0,)
PSE.run!(::ObserveLength,status,environment,constants,context)=
    (status.length_seen=status.Length; nothing)

# Original and ported development engines live in four synthetic qualification
# namespaces. Remove only those labels; retain scientific module/type names and
# every type parameter, including empty scientific-array element types.
function _array_element_type(T)
    label=sprint(show,T;context=(:module=>nothing,:compact=>false))
    return replace(label,r"(?:Main\.)?(?:NativeTypingUntouched|NativeTypingCandidate|AMAPOrdinaryOriginalControl|AMAPOrdinaryPortedControl)\."=>"")
end

# This is a host qualification tree, not a compiled execution carrier. Avoid
# specializing on the full nested parameter schema merely to compare values.
Base.@nospecializeinfer function snapshot(@nospecialize(x))
    if x isa Union{Symbol,AbstractString,Char,Nothing,Missing}
        return x
    elseif x isa Enum
        return (kind=nameof(typeof(x)),value=Int(x))
    elseif x isa Number
        return (type=typeof(x),value=x,
            bits=x isa AbstractFloat && isbitstype(typeof(x)) ? bitstring(x) : nothing)
    elseif x isa AbstractDict
        return sort!([(key=snapshot(key),value=snapshot(value)) for (key,value) in x];
            by=row->repr(row.key))
    elseif x isa AbstractArray
        numeric_type=eltype(x)<:Number ? eltype(x) : nothing
        return (shape=size(x),element_type=_array_element_type(eltype(x)),
            numeric_type=numeric_type,values=Any[snapshot(value) for value in x])
    elseif x isa Tuple
        return (tuple=Any[snapshot(value) for value in x],)
    elseif x isa Type || x isa Module
        return string(nameof(x))
    end
    return (fields=Pair{Symbol,Any}[name=>snapshot(getfield(x,name))
        for name in fieldnames(typeof(x))],)
end
function botanical_snapshot(model)
    plant=model.plant
    names=filter(!=(:parameters),fieldnames(typeof(plant)))
    (parameters=snapshot(plant.parameters),state=NamedTuple{names}(map(name->snapshot(getfield(plant,name)),names)))
end
function image(root,subdir="src")
    paths=sort!(filter(path->endswith(path,".jl"),
        [joinpath(parent,name) for (parent,_,names) in walkdir(joinpath(root,subdir)) for name in names]))
    [(path=relpath(path,root),sha256=bytes2hex(sha256(read(path)))) for path in paths]
end
function lane(root,name)
    result=Module(name)
    Core.eval(result,:(using AMAPSim,PlantSimEngine))
    Base.include(result,joinpath(root,"dev","native","native.jl"))
    Base.include(result,joinpath(root,"dev","native","pse.jl"))
    return result
end
function scenario(lane,input,copies,increment)
    adapter=lane.NativeAMAPPSE
    ids=copies==1 ? (:plant_1,) : (:plant_1,7,(:plot,1),Symbol("7"))
    plants=map(enumerate(ids)) do (index,id)
        adapter.NativePlant(id,input;seed=17+index,development_increment=increment)
    end
    specs=(PSE.ModelSpec(ObserveLength();name=:length_observer,on=PSE.Many(scale=:IN)),)
    adapter.scenario(Tuple(plants);applications=specs,
        scales=(Axis=:Axis,GrowthUnit=:GU,Internode=:IN,Leaf=:Leaf),properties=(Length=:length,))
end
# Normalize only the private registration dictionary's declared Pair/vector
# storage types. Keep every key and actual ObjectId value, including its value
# type. Scientific arrays retain their existing shape/numeric-type snapshots.
Base.@nospecializeinfer function _registered_snapshot(@nospecialize(state))
    rows=[(key=snapshot(key),object_id_value=snapshot(id.value))
        for (key,id) in state.registered]
    return sort!(rows;by=row->repr(row.key))
end
function fingerprint(sim,lane)
    objects=sort!(collect(PSE.model_objects(sim.model));by=obj->repr(obj.id.value))
    states=map(objects) do obj
        status=isnothing(obj.status) ? nothing : PSE.final_state(sim,obj.id)
        # The runtime backreference contains the ordinary registry itself. Its
        # complete botanical state/RNG are compared separately below. Empty
        # structural roots preserve their lack of runtime status.
        names=isnothing(status) ? () : Tuple(filter(!=(:_native_pse_state),keys(status)))
        values=isnothing(status) ? nothing : NamedTuple{names}(
            map(name->snapshot(getproperty(status,name)),names))
        (id=snapshot(obj.id),parent=snapshot(obj.parent),children=snapshot(obj.children),
            scale=obj.scale,kind=obj.kind,species=obj.species,geometry=snapshot(PSE.geometry(obj)),
            status=values)
    end
    native=map(filter(obj->obj.scale===:Plant,objects)) do obj
        state=lane.NativeAMAPPSE.native_state(sim.model,obj.id)
        (id=snapshot(obj.id),registered=_registered_snapshot(state),
            botanical=botanical_snapshot(state.native),observations=snapshot(lane.NativeAMAP.observations(state.native)))
    end
    streams=sort!([(key=snapshot(key),samples=snapshot(samples))
        for (key,samples) in PSE.outputs(sim)];by=row->repr(row.key))
    (states,native,streams)
end
function run_checks(baseline_root;cases=((:branch46,1,2,:all),(:branch46,4,8,:none),
    (:merisier,1,8,:all),(:merisier,4,8,:none)))
    baseline=realpath(baseline_root)
    baseline==PORT && error("baseline and port must be separate source checkouts")
    before=image(baseline)
    original_native=image(baseline,"dev/native")
    candidate_native=image(PORT,"dev/native")
    isequal(before,image(PORT)) || error("the package scientific src/ files must be byte-identical")
    base=lane(baseline,:NativeTypingUntouched)
    port=lane(PORT,:NativeTypingCandidate)
    return Base.invokelatest(_run_cases,baseline,before,original_native,candidate_native,base,port,cases)
end
function _run_cases(baseline,before,original_native,candidate_native,base,port,cases)
    rows=NamedTuple[]
    @testset "Ordinary AMAP source typing parity" begin
        for (profile,copies,steps,outputs) in cases
            @info "AMAP ordinary source parity" profile copies steps outputs
            input=profile===:branch46 ? joinpath(PORT,"test","fixtures","native_arena","branch46.fpa") :
                joinpath(PORT,"test","fixtures","native_originals","merisier.fpa")
            left=PSE.run!(scenario(base,input,copies,0.5);steps=0,outputs)
            right=PSE.run!(scenario(port,input,copies,0.5);steps=0,outputs)
            a=fingerprint(left,base); b=fingerprint(right,port)
            same=isequal(a,b)
            @test same
            same || error("initial ordinary source fingerprint mismatch")
            digest=bytes2hex(sha256(repr(a)))
            @test digest==bytes2hex(sha256(repr(b)))
            hashes=String[digest]
            for step in 1:steps
                PSE.continue!(left;steps=1);PSE.continue!(right;steps=1)
                a=fingerprint(left,base); b=fingerprint(right,port)
                same=isequal(a,b)
                @test same
                same || error("ordinary source fingerprint mismatch at step $step")
                digest=bytes2hex(sha256(repr(a)))
                @test digest==bytes2hex(sha256(repr(b)))
                push!(hashes,digest)
            end
            object_rows=collect(PSE.model_objects(right.model))
            plants=filter(obj->obj.scale===:Plant,object_rows)
            draws=sum(port.NativeAMAPPSE.native_state(right.model,obj.id).native.plant.rng.draws
                for obj in plants)
            push!(rows,(profile,copies,steps,outputs,objects=length(object_rows),
                internodes=count(obj->obj.scale===:IN,object_rows),rng_draws=draws,
                output_streams=length(PSE.outputs(right)),
                retained_samples=sum(length,values(PSE.outputs(right));init=0),
                per_step_fingerprint_sha256=hashes))
        end
        @test isequal(image(baseline),before)
        @test isequal(image(baseline,"dev/native"),original_native)
        @test isequal(image(PORT,"dev/native"),candidate_native)
    end
    return (baseline,port=PORT,fingerprint_epoch=FINGERPRINT_EPOCH,scientific_src_sha256=bytes2hex(sha256(repr(before))),
        baseline_native_sha256=bytes2hex(sha256(repr(original_native))),
        candidate_native_sha256=bytes2hex(sha256(repr(candidate_native))),cases=rows)
end
end
