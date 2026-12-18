module AMAPSimMakieExt

import AMAPSim
import AMAPSim: AMAPSimTopology, GeneratedPlant, visualize
import MultiScaleTreeGraph
import PlantGeom
using MultiScaleTreeGraph: Node

_visualization_root(topology::AMAPSimTopology) = topology.scene
_visualization_root(result::GeneratedPlant) = result.topology.scene
_visualization_root(node::Node) = MultiScaleTreeGraph.get_root(node)

function _plot_plant(
    plant;
    reconstruct_geometry::Bool=true,
    geometry_options::NamedTuple=NamedTuple(),
    kwargs...,
)
    if reconstruct_geometry
        AMAPSim.build_geometry!(plant; geometry_options...)
    end
    return PlantGeom.plantviz(_visualization_root(plant); kwargs...)
end

"""
    plantviz(plant::Union{AMAPSimTopology,GeneratedPlant};
             reconstruct_geometry=true, geometry_options=NamedTuple(), kwargs...)

Rebuild the geometry with `AMAPSim.build_geometry!` and plot the whole scene.
A generated plant supplies its own parameters. Pass reconstruction keywords in
`geometry_options`, or set `reconstruct_geometry=false` to keep existing meshes.
Other keywords go to PlantGeom's MTG recipe.
"""
function PlantGeom.plantviz(plant::Union{AMAPSimTopology,GeneratedPlant}; kwargs...)
    return _plot_plant(plant; kwargs...)
end

# Older callers could request reconstruction even from a bare MTG node.
# Keep that convention local to visualize. PlantGeom owns the MTG recipe.
visualize(plant::Union{AMAPSimTopology,GeneratedPlant}; kwargs...) =
    PlantGeom.plantviz(plant; kwargs...)
visualize(node::Node; kwargs...) = _plot_plant(node; kwargs...)

end
