function legacy_snapshot(model::PlantSimEngine.CompositeModel, object::PlantSimEngine.Object)
    ancestors=get(model.registry.ancestor_ids_by_object,object.id,())
    PlantSimEngine.LifecycleObjectSnapshot(object.id,object.scale,object.kind,object.species,
        object.name,object.parent,Tuple(object.children),Tuple(ancestors),object.geometry)
end
function snapshots_batch(f,model,object,n)
    results=Vector{Any}(undef,n)
    for i in eachindex(results);results[i]=f(model,object);end
    results
end
function snapshot_probe()
    rows=Any[]
    for depth in (3,16,32)
        model=PlantSimEngine.CompositeModel(PlantSimEngine.Object(0))
        object=model.registry.objects[PlantSimEngine.ObjectId(0)]
        for id in 1:depth
            object=PlantSimEngine.register_object!(model,PlantSimEngine.Object(id;parent=object.id))
        end
        old=legacy_snapshot(model,object);new=PlantSimEngine._lifecycle_object_snapshot(model,object)
        @assert all(getfield(old,n)==getfield(new,n) for n in fieldnames(typeof(old)))
        for (name,f) in (("baseline",legacy_snapshot),("candidate",PlantSimEngine._lifecycle_object_snapshot))
            snapshots_batch(f,model,object,4)
            for iteration in 1:3
                GC.gc();t=@timed snapshots_batch(f,model,object,1000)
                push!(rows,merge(Dict("arm"=>name,"depth"=>depth,"iteration"=>iteration),L.metric(t)))
            end
        end
    end
    open(joinpath(OUT,"snapshot-micro.toml"),"w")do io;TOML.print(io,Dict("samples"=>rows));end
    [(r["arm"],r["depth"],r["seconds"],r["allocated_bytes"]) for r in rows if r["iteration"]==3]
end
snapshot_probe()
