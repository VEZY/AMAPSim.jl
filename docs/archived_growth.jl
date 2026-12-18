# Optional gallery plates. The historical database is separate from the Julia
# checkout. Only the resulting views, not the original files, enter the site.
module ArchivedGrowth
using AMAPSim, MultiScaleTreeGraph, LinearAlgebra, PlantGeom
using ..GrowthGallery: V, Organ, triangles, render

# For files without a verified drawing table, use an illustrative blade.
const blade = PlantGeom.reference_mesh(:broadleaf; length=1.0, width=1.0).mesh
const blade_faces = triangles(blade; reflected=true)

function organs(plant, skeleton)
    build_geometry!(plant)
    profile = AMAPSim._drawing_profile(plant.parameters)
    map(geometry_table(plant)) do row
        axis = MultiScaleTreeGraph.get_node(plant.topology.scene, row.axis_id)
        lp = axis[:LateralProductionIndex]
        name = lp isa Integer && lp > 0 ? plant.parameters.lateral_productions[lp].name : ""
        a = V(row.base_x,row.base_y,row.base_z)
        b = V(row.tip_x,row.tip_y,row.tip_z)
        bottom,top = skeleton ? (0,0) : (row.base_width,row.top_width)
        node = MultiScaleTreeGraph.get_node(plant.topology.scene, row.organ_id)
        drawing = get(AMAPSim._DRAWING_NAMES, node[:GeometryPrototype], nothing)
        if drawing !== nothing
            mesh = PlantGeom.refmesh_to_mesh(node)
            points = V.(PlantGeom.GeometryBasics.coordinates(mesh))
            return Organ(a,b,bottom,top,points,triangles(mesh),drawing.kind)
        end
        if isnothing(profile) && !iszero(norm(b-a)) &&
                (startswith(name,"feuille") || startswith(name,"foliole"))
            direction = normalize(b-a)
            across = cross(direction,V(0,0,1))
            side = norm(across) < 1e-6 ? V(1,0,0) : normalize(across)
            width = norm(b-a) * (startswith(name,"foliole") ? 0.06 : 0.38)
            points = [a + x*(b-a) + width*y*side for (x,y,_) in PlantGeom.GeometryBasics.coordinates(blade)]
            return Organ(a,b,bottom,top,points,blade_faces,:leaf)
        end
        Organ(a,b,bottom,top)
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
        # A higher view separates the two sides of the young palm frond.
        az, el = name == "Coco" ? (5.30, 1.08) : (0.65, 0.28)
        counts = render(frames,dir,name; az, el)
        @info name counts
    end
end
end
