"""Shared preparation of AMAPSim plants for the light examples."""
module LightGeometry

import MultiScaleTreeGraph as MTG
import PlantGeom

# A plant can be one branch of a shared scene. Keep all radiative edits off
# the live topology, including the temporary seed collar and expanded sizes.
function detached_plant(plant)
    if isdefined(MTG, :copy_subtree)
        return MTG.copy_subtree(plant)
    end
    # Compatibility with MultiScaleTreeGraph 0.16.0 and 0.16.1.
    copy = deepcopy(plant)
    MTG.reparent!(copy, nothing)
    return copy
end

function tag_components!(plant)
    MTG.traverse!(plant) do node
        PlantGeom.has_geometry(node) || return
        node[:type] = MTG.symbol(node) === :Leaf ? "Leaf" : "Internode"
    end
    return plant
end

end
