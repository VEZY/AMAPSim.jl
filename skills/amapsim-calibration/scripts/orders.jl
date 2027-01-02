"""Count realised woody orders independently of physiological age and product axes."""
module AxisOrders
using AMAPSim, LinearAlgebra
import AMAPSim: MultiScaleTreeGraph as M, PlantGeom as PG

"""Summarise axes bearing explicit Internodes in a detached woody scene.
The trunk has order 1. Along-order length is the sum of internode lengths.
Lengths in cm. A compound or grouped leaf has one insertion site.
"""
function census(scene)
    byid=Dict(M.node_id(x)=>x for x in M.traverse(scene,identity))
    groups=Dict{Int,Vector{Int}}()
    owner=Dict{Int,Int}()
    for r in geometry_table(scene)
        r.organ_symbol===:Internode || continue
        push!(get!(groups,r.axis_id,Int[]),r.organ_id)
        owner[r.organ_id]=r.axis_id
    end
    counts=Dict(i=>zeros(Int,3) for i in keys(groups))
    for n in values(byid)
        M.symbol(n)===:Leaf || continue
        bearer=n[:BearerInternodeID]
        haskey(owner,bearer) || continue
        a=counts[owner[bearer]]
        a[1]+=1
        PG.has_geometry(n) || continue
        a[2]+=1
        a[3]+=get(M.node_attributes(n),:DisplayedBladeCount,1)
    end
    orders=Dict{Int,Int}()
    records=NamedTuple[]
    for id in sort!(collect(keys(groups)))
        axis=byid[id]
        attr=M.node_attributes(axis)
        parent=get(attr,:BearerAxisID,nothing)
        pid=parent isa Integer ? Int(parent) : 0
        order=pid==0 ? 1 : orders[pid]+1
        orders[id]=order
        # Identifiers increase with emission along a given axis.
        seq=sort!(groups[id])
        first_node=byid[first(seq)]
        last_node=byid[last(seq)]
        base=first_node[:VisualBase]
        tip=last_node[:VisualTip]
        d=tip-base
        len=sum(i->norm(byid[i][:VisualTip]-byid[i][:VisualBase]),seq)
        direct=norm(d)
        sites,visible,blades=counts[id]
        rank=pid==0 ? 0 : Int(attr[:BearerAxisInternodeIndex])
        pa=Int(axis[:InitialPhysiologicalAge])
        push!(records,(;id,parent=pid,order,pa,rank,internodes=length(seq),length_cm=len,
                       x=base[1],y=base[2],z=base[3],tip_x=tip[1],tip_y=tip[2],tip_z=tip[3],
                       elevation=atand(d[3],hypot(d[1],d[2])),azimuth=atand(d[2],d[1]),
                       straightness=len>0 ? direct/len : 0.,sites,visible,blades))
    end
    return records
end
end
