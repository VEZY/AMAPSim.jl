_observed_publisher_ids(cfg) =
    Symbol[Symbol("native_properties_",string(i),"_Internode") for i in 1:cfg.nplants]

# The admitted fixture exposes only Internode records. Derive the snapshot
# shape from those maintained native fields, without reading or copying values.
const _geometry_names = (:base,:tip,:frame,:length,:diameter_top,:diameter_bottom)
const _geometry_record = NamedTuple{_geometry_names,Tuple{
    map(name -> fieldtype(F.Native.NativeAMAPPlantEngine.PlantOrgan,name),_geometry_names)...}}

function _observed_organ_ids(model)
    ids=F.OrganId[]
    # This is the same scale-index candidate set as object_ids(scale=:IN).
    # Admit the declared identity before registry lookup and sort its values,
    # avoiding the host query's generic string sort on ObjectId.
    for raw_id in get(model.registry.by_scale,:IN,())
        id=raw_id::F.OrganId
        object=get(model.registry.objects,id,nothing)
        isnothing(object) && continue
        object.scale===:IN || continue
        push!(ids,id)
    end
    return sort!(unique!(ids);by=id->id.value)
end

function _samples(simulation,application,variable,::Type{I},::Type{T}) where {I,T}
    result=NamedTuple{(:id,:step,:value),Tuple{I,Int,T}}[]
    for ((app,id,var),stream) in pairs(PSE.outputs(simulation))
        app===application && var===variable || continue
        typed_stream=stream::Vector{Tuple{Float64,T}}
        for sample in typed_stream
            push!(result,(id=id::I,step=Int(first(sample)),value=last(sample)::T))
        end
    end
    return sort!(result;by=_sample_key)
end
function emit_ordinary(io,simulation,fixture,cfg)
    plants=fixture.plant_ids
    publisher_ids=_observed_publisher_ids(cfg)
    organs=_observed_organ_ids(fixture.model)
    scene=PSE.model_object(fixture.model,:scene)
    _emit(io,(:amap_shared_simulation_snapshot_v2,PSE.current_step(simulation),cfg.outputs===:all,length(plants),length(organs)))
    _emit(io,(:native_architecture,publisher_ids,:length_probe,:qualification_count))
    _emit(io,(scene.id::F.PlantId).value)
    _emit(io,F.PlantId[id::F.PlantId for id in scene.children])
    for raw_id in plants
        id=PSE.ObjectId(raw_id)::F.PlantId
        object=PSE.model_object(fixture.model,id)
        status=something(PSE.model_status(fixture.model,id))
        children=F.OrganId[child::F.OrganId for child in object.children]
        _emit(io,(id.value,status.development_increment,status.native_revision,children))
        _emit_native(io,status._native_pse_state.native.plant)
    end
    for id in organs
        object=PSE.model_object(fixture.model,id)
        status=something(PSE.model_status(fixture.model,id))
        parent=object.parent::F.PlantId
        geometry=PSE.geometry(object)::Union{Nothing,_geometry_record}
        # Narrow before constructing the record so both tuple schemas are concrete.
        if isnothing(geometry)
            _emit(io,(id.value,parent.value,nothing,status.length,status.observed_length,status.qualification_runs))
        else
            record=geometry::_geometry_record
            _emit(io,(id.value,parent.value,record,status.length,status.observed_length,status.qualification_runs))
        end
    end
    _emit(io,_samples(simulation,:native_architecture,:native_revision,F.PlantId,Int))
    for i in eachindex(plants)
        _emit(io,_samples(simulation,publisher_ids[i],:length,F.OrganId,Float32))
    end
    _emit(io,_samples(simulation,:length_probe,:observed_length,F.OrganId,Float32))
    _emit(io,_samples(simulation,:qualification_count,:qualification_runs,F.OrganId,Int))
    nothing
end
