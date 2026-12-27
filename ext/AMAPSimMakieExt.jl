module AMAPSimMakieExt

import AMAPSim
import AMAPSim: AMAPSimTopology, GeneratedPlant
import PlantGeom

function _plot_scene(tree; ground, kwargs...)
    # Keep ordinary views compatible with PlantGeom versions predating this option.
    ground === false && return PlantGeom.plantviz(tree; kwargs...)
    ground === true || ground === :auto ||
        throw(ArgumentError("ground must be false, :auto or true"))
    return PlantGeom.plantviz(tree; ground=:auto, kwargs...)
end

"""
    plantviz(plant::ProfiledPlant; ground=false, bending=nothing, geometry_options=NamedTuple(), kwargs...)

Display the current profile view. With `ground=:auto` (or `true`), PlantGeom
projects a shadow onto the ground from `add_ground!` in the displayed tree.
If there is no ground, PlantGeom supplies a display plane at z = 0.
The default `false` preserves existing geometry and requests no shadow.
To view a ground added to a detached profile scene, plot its `scene.mtg`
directly. Each call on the plant builds a new view.
"""
function PlantGeom.plantviz(plant::AMAPSim.ProfiledPlant;
    bending=nothing, geometry_options::NamedTuple=NamedTuple(), ground=false, kwargs...)
    tree = AMAPSim.profile_geometry(plant; bending, geometry_options...)
    return _plot_scene(tree; ground, kwargs...)
end

"""
    plantviz(plant::Union{AMAPSimTopology,GeneratedPlant};
             reconstruct_geometry=true, geometry_options=NamedTuple(), ground=false, kwargs...)

Rebuild the geometry with `AMAPSim.build_geometry!` and plot the whole scene.
A generated plant supplies its own parameters. Pass reconstruction keywords in
`geometry_options`, or set `reconstruct_geometry=false` to keep existing meshes.
Set `ground=:auto` (or `true`) for PlantGeom to project a shadow on an existing
`add_ground!` surface or supply a display plane when the scene has none.
Other keywords go to PlantGeom's MTG recipe.
"""
function PlantGeom.plantviz(
    plant::Union{AMAPSimTopology,GeneratedPlant};
    reconstruct_geometry::Bool=true,
    geometry_options::NamedTuple=NamedTuple(),
    ground=false,
    kwargs...,
)
    if reconstruct_geometry
        AMAPSim.build_geometry!(plant; geometry_options...)
    end
    topology = plant isa GeneratedPlant ? plant.topology : plant
    return _plot_scene(topology.scene; ground, kwargs...)
end

end
