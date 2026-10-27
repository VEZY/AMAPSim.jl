function definition_name(sig)
    sig isa Symbol && return sig
    sig isa Expr || return nothing
    sig.head in (:where, :(::)) && return definition_name(sig.args[1])
    sig.head === :call && return sig.args[1]
    nothing
end
function dump_definitions(source,names,target)
    ast=Meta.parseall(read(source,String))
    definitions=Expr[]
    for ex in ast.args
        ex isa Expr && ex.head===:function || continue
        definition_name(ex.args[1]) in names || continue
        push!(definitions,Base.remove_linenums!(deepcopy(ex)))
    end
    open(target,"w") do io
        for ex in definitions;print(io,ex,"\n\n");end
    end
    length(definitions)
end
function prepare_reloads()
    pn=Set((:_lifecycle_object_snapshot,:_record_added_objects!,:_append_object_ancestor_id,:_refresh_object_ancestor_ids!,:_register_object_without_lifecycle!))
    an=Set((:_first_axis_product,:_update_lateral_insertion_angles!))
    counts=(
      pse_before=dump_definitions(joinpath(OUT,"pse-baseline/src/composite_model/registry_topology.jl"),pn,joinpath(OUT,"pse-before.jl")),
      pse_after=dump_definitions("/private/tmp/amapsim-organ-creation-20261027/pse-candidate/src/composite_model/registry_topology.jl",pn,joinpath(OUT,"pse-after.jl")),
      amap_before=dump_definitions(joinpath(OUT,"amap-baseline/src/models/architecture_development.jl"),an,joinpath(OUT,"amap-before.jl")),
      amap_after=dump_definitions("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/src/models/architecture_development.jl",an,joinpath(OUT,"amap-after.jl")))
    @assert counts==(pse_before=4,pse_after=6,amap_before=1,amap_after=2)
    counts
end
function select_arm!(arm)
    geometry=arm in (:dimensions,:combined)
    creation=arm in (:creation,:combined)
    Base.include(AMAPSim,joinpath(OUT,geometry ? "amap-after.jl" : "amap-before.jl"))
    Base.include(PlantSimEngine,joinpath(OUT,creation ? "pse-after.jl" : "pse-before.jl"))
    nothing
end
prepare_reloads()
