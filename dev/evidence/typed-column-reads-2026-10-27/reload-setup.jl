function definition_name(sig)
 sig isa Expr || return string(sig)
 sig.head in (:where, :(::)) && return definition_name(sig.args[1])
 sig.head===:call && return string(sig.args[1])
 string(sig)
end
function dump_read_definitions(source,target)
 ast=Meta.parseall(read(source,String));selected=Expr[]
 names=Set(("_get_column_value","_get_column_value_or_error","_get_value","_get_typed_numeric","Base.getindex","Base.get"))
 for ex in ast.args
  ex isa Expr || continue
  core=ex
  if core.head===:macrocall
   candidates=filter(x->x isa Expr && x.head===:function,core.args)
   isempty(candidates) && continue
   core=last(candidates)
  end
  core.head in (:function, :(=)) || continue
  sig=core.args[1];name=definition_name(sig)
  name in names || continue
  startswith(name,"Base.") && !occursin("ColumnarAttrs",string(sig)) && continue
  push!(selected,deepcopy(ex))
 end
 open(target,"w")do io
  for ex in selected;print(io,ex,"\n\n");end
 end
 [(definition_name((ex.head===:macrocall ? last(ex.args) : ex).args[1])) for ex in selected]
end
before=dump_read_definitions(joinpath(OUT,"mtg-baseline/src/types/Attributes.jl"),joinpath(OUT,"mtg-before.jl"))
after=dump_read_definitions("/private/tmp/amapsim-organ-creation-20261027/mtg-candidate/src/types/Attributes.jl",joinpath(OUT,"mtg-after.jl"))
@assert length(before)==6 && length(after)==8
(before=before,after=after)
