module AMAPSimMakieExt

import AMAPSim
import AMAPSim: AMAPSimTopology, GeneratedPlant
import PlantGeom

"""
    plantviz(plant::Union{AMAPSimTopology,GeneratedPlant};
             reconstruct_geometry=true, geometry_options=NamedTuple(), kwargs...)

Rebuild the geometry with `AMAPSim.build_geometry!` and plot the whole scene.
A generated plant supplies its own parameters. Pass reconstruction keywords in
`geometry_options`, or set `reconstruct_geometry=false` to keep existing meshes.
Other keywords go to PlantGeom's MTG recipe.
"""
function PlantGeom.plantviz(
    plant::Union{AMAPSimTopology,GeneratedPlant};
    reconstruct_geometry::Bool=true,
    geometry_options::NamedTuple=NamedTuple(),
    kwargs...,
)
    if reconstruct_geometry
        AMAPSim.build_geometry!(plant; geometry_options...)
    end
    topology = plant isa GeneratedPlant ? plant.topology : plant
    return PlantGeom.plantviz(topology.scene; kwargs...)
end

end
