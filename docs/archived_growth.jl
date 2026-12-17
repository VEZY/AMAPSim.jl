# Optional gallery plates. The historical database is separate from the Julia
# checkout. Only the resulting views, not the original files, enter the site.
module ArchivedGrowth
using AMAPSim, MultiScaleTreeGraph, LinearAlgebra
using ..GrowthGallery: V, Organ, blade, render

function organs(plant, skeleton)
    build_geometry!(plant)
    map(geometry_table(plant)) do row
        axis = MultiScaleTreeGraph.get_node(plant.topology.scene, row.axis_id)
        lp = axis[:LateralProductionIndex]
        name = lp isa Integer && lp > 0 ? plant.parameters.lateral_productions[lp].name : ""
        a = V(row.base_x,row.base_y,row.base_z)
        b = V(row.tip_x,row.tip_y,row.tip_z)
        points = V[]
        # Only draw blades for explicitly named leaf and leaflet productions.
        if startswith(name,"feuille") || startswith(name,"foliole")
            direction = normalize(b-a)
            across = cross(direction,V(0,0,1))
            side = norm(across) < 1e-6 ? V(1,0,0) : normalize(across)
            width = norm(b-a) * (startswith(name,"foliole") ? 0.06 : 0.38)
            points = blade(a,b,width,side,cross(side,direction))
        end
        skeleton ? Organ(a,b,0,0,points) : Organ(a,b,row.base_width,row.top_width,points)
    end
end

function generate(dir, database; only_pines=false)
    for (name,t) in (("Coco",2),("eucapf2",16),("fagus",6),("pinmar",4),
                     ("pinoir",3),("CheryTree",4))
        pine = startswith(name,"pin")
        only_pines && !pine && continue
        plant = generate_plant(joinpath(database,name*".fpa");stage=0,seed=1,outputs=:none)
        frames = map(range(0,t;length=5)) do stage
            advance_to!(plant.simulation,stage)
            organs(plant, pine)
        end
        counts = render(frames,dir,name;el=0.28)
        @info name counts
    end
end
end
