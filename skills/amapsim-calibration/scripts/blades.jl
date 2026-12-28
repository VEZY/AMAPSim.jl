module CalibrationBlades
using AMAPSim
import AMAPSim: MultiScaleTreeGraph as MTG, PlantGeom
export measure_blades

"""
    measure_blades(scene; samples_per_section, scale_m, part=:Leaf)

Measure single-strip blades in a detached scene. Supply the conversion to metres
and the number of vertices across one section, including the centre. Requires
PlantGeom.lamina_metrics. Coordinates must already describe the exposed strip.
Neither the reported expansion nor the distance to the outlet is subtracted again.
Do not pass grouped leaflets or a mesh containing the midrib tube.
"""
function measure_blades(scene; samples_per_section::Integer, scale_m::Real, part=:Leaf)
    isfinite(scale_m) && scale_m > 0 || throw(ArgumentError("Invalid scale in metres"))
    isdefined(PlantGeom, :lamina_metrics) ||
        throw(ArgumentError("Use PlantGeom with lamina_metrics for strip measurements"))
    nodes = filter(n -> MTG.symbol(n) === part && PlantGeom.has_geometry(n),
                   collect(MTG.traverse(scene, identity)))
    return map(nodes) do n
        attrs = MTG.node_attributes(n)
        mesh = PlantGeom.refmesh_to_mesh(n)
        whole = PlantGeom.lamina_metrics(mesh; samples_per_section)
        dry = get(attrs, :Senescence, missing)
        green = ismissing(dry) ? missing : PlantGeom.lamina_metrics(mesh;
            samples_per_section, interval=(0.0, 1.0 - dry)).area * scale_m^2
        (; node_id=MTG.node_id(n), source_id=get(attrs, :SourceID, MTG.node_id(n)),
           length_m=whole.midrib_length * scale_m, area_m2=whole.area * scale_m^2,
           green_area_m2=green, expansion=get(attrs, :Expansion, missing),
           enclosed_m=get(attrs, :EnclosedDepth, missing) * scale_m)
    end
end
end
