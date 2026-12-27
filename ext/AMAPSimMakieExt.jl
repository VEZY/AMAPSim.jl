module AMAPSimMakieExt

import AMAPSim
import AMAPSim: AMAPSimTopology, GeneratedPlant
import PlantGeom
import Makie

include("profile_ground.jl")

"""
    plantviz(plant::ProfiledPlant; ground=false, bending=nothing, geometry_options=NamedTuple(), kwargs...)

Display the current profile view. Set `ground=true` to project the visible
triangles onto a neutral horizontal plane at z = 0. This is a static preview
of a directional shadow. It does not model interception or soil contact.
"""
function PlantGeom.plantviz(plant::AMAPSim.ProfiledPlant;
    bending=nothing, geometry_options::NamedTuple=NamedTuple(), ground::Bool=false, kwargs...)
    tree = AMAPSim.profile_geometry(plant; bending, geometry_options...)
    return _plot_scene(tree; ground, kwargs...)
end

"""
    plantviz(plant::Union{AMAPSimTopology,GeneratedPlant};
             reconstruct_geometry=true, geometry_options=NamedTuple(), ground=false, kwargs...)

Rebuild the geometry with `AMAPSim.build_geometry!` and plot the whole scene.
A generated plant supplies its own parameters. Pass reconstruction keywords in
`geometry_options`, or set `reconstruct_geometry=false` to keep existing meshes.
Set `ground=true` for a neutral floor with a projected shadow.
Other keywords go to PlantGeom's MTG recipe.
"""
function PlantGeom.plantviz(
    plant::Union{AMAPSimTopology,GeneratedPlant};
    reconstruct_geometry::Bool=true,
    geometry_options::NamedTuple=NamedTuple(),
    ground::Bool=false,
    kwargs...,
)
    if reconstruct_geometry
        AMAPSim.build_geometry!(plant; geometry_options...)
    end
    topology = plant isa GeneratedPlant ? plant.topology : plant
    return _plot_scene(topology.scene; ground, kwargs...)
end

end
