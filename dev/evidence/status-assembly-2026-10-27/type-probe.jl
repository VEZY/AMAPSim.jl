@noinline partial_status_type(names)=PlantSimEngine.Status{names}
@noinline concrete_name_carrier(names)=Val(names)
function fill_types!(output,names,f)
    for i in eachindex(output)
        output[i]=f(names)
    end
    nothing
end
function type_probe()
    names=(:node,:length,:width,:age)
    output=Vector{Any}(undef,3000)
    fill_types!(output,names,partial_status_type)
    old=@allocated fill_types!(output,names,partial_status_type)
    partial_kind=string(typeof(output[1]))
    fill_types!(output,names,concrete_name_carrier)
    new=@allocated fill_types!(output,names,concrete_name_carrier)
    report=Dict("iterations"=>length(output),"partial_type_allocated_bytes"=>old,"name_carrier_allocated_bytes"=>new,"partial_kind"=>partial_kind)
    open(joinpath(OUT,"type-application.toml"),"w") do io;TOML.print(io,report);end
    report
end
type_probe()
