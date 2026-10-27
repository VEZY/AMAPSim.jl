const PSE=PlantSimEngine
Base.include_string(PSE,"const ORGAN_CREATION_PHASES=zeros(Int,3,7)","creation-phase-probe")
function record_phase(i)
    "\n    ORGAN_CREATION_PHASES[1,$i]+=time_ns()-phase_started;ORGAN_CREATION_PHASES[2,$i]+=Base.gc_bytes()-phase_bytes;ORGAN_CREATION_PHASES[3,$i]+=1\n"
end
start_phase="\n    phase_bytes=Base.gc_bytes();phase_started=time_ns()\n"
text=read(joinpath(pkgdir(PSE),"src/composite_model/registry_topology.jl"),String)
lo=findfirst("function add_organ!(",text);hi=findnext("\nfunction _remove_child_link!",text,last(lo));original=text[first(lo):prevind(text,first(hi))]
modified=replace(original,"    _validate_organ_attributes(attributes)"=>start_phase*"    _validate_organ_attributes(attributes)"*record_phase(1),"    parent_id = object_id(model, parent_node)"=>start_phase*"    parent_id = object_id(model, parent_node)","    node = MultiScaleTreeGraph.Node("=>record_phase(2)*start_phase*"    node = MultiScaleTreeGraph.Node(","        attributes,\n    )\n    try"=>"        attributes,\n    )"*record_phase(3)*"\n    try"*start_phase,"        new_object_id = _register_mtg_object_identity!(adapter, node)"=>"        new_object_id = _register_mtg_object_identity!(adapter, node)"*record_phase(4)*start_phase,"        object = Object("=>record_phase(5)*start_phase*"        object = Object(","        registered = register_object!(model, object)"=>record_phase(6)*start_phase*"        registered = register_object!(model, object)"*record_phase(7))
Base.include_string(PSE,modified,"creation-phase-probe")
function phase_probe()
    rows=Any[]
    try
        for (profile,stage) in ((:merisier,6.0),(:rauh,8.0))
            for pass in 0:1
                fill!(PSE.ORGAN_CREATION_PHASES,0);state=A.fresh(profile)
                GC.gc();t=@timed Base.invokelatest(A.B.grow!,state,stage)
                @assert A.fingerprints(state)==EXPECTED[profile]
                push!(rows,Dict("profile"=>string(profile),"pass"=>pass,"full_instrumented"=>L.metric(t),"phases"=>[Dict("name"=>name,"seconds"=>PSE.ORGAN_CREATION_PHASES[1,i]/1e9,"allocated_bytes"=>PSE.ORGAN_CREATION_PHASES[2,i],"calls"=>PSE.ORGAN_CREATION_PHASES[3,i]) for(i,name)in enumerate(("validate_attributes","resolve_parent_and_id","create_mtg_node","register_mtg_identity","assemble_status","construct_object","register_object"))]))
                open(joinpath(OUT,"creation-phases.toml"),"w")do io;TOML.print(io,Dict("rows"=>rows);sorted=true);end
            end
        end
    finally
        Base.include_string(PSE,original,"restore-creation-method")
    end
    [(r["profile"],r["pass"],r["phases"]) for r in rows]
end
phase_probe()
