module BranchingReference
using AMAPSim
import JSON

const ASSETS = joinpath(@__DIR__, "..", "src", "assets")

# Independent oracle. Invoke the public simulation on actual files, with no
# dependency on the reduced kernel, its time loop, or its representation.
function reference(stage, order, immediate, length_cm, angle, divergence, young)
    name = order == 0 ? "axis" : immediate == 1 ? "immediate" :
           order == 2 ? "tertiary" : "delayed"
    p = AMAPSim.read_parameters(joinpath(ASSETS, "tree-$name.fpa"))
    # Run the four checkpoints unmodified. Override only edited parameters.
    if order == 2 && immediate == 1
        p.axis.topology.maximum_branching_order_nature_zero.values[1] = order
    end
    if order != 0 && divergence != 180
        only(p.lateral_productions).global_parameters.phyllotaxy_angle.values[1] =
            divergence * AMAPSim.LEGACY_DEGREE_TO_RADIAN
    end
    geometry = p.axis.geometry
    length_cm == 1 || (geometry.initial_organ_length.values[1] = length_cm)
    if angle != 60
        geometry.initial_organ_insertion_angle.values[2] = angle * AMAPSim.LEGACY_DEGREE_TO_RADIAN
    end
    young == 10000 || (geometry.young_modulus.values[1] = young)
    return snapshot(p, name, (stage, order, immediate, length_cm, angle, divergence, young))
end

function snapshot(p, name, input)
    tree = generate_plant(p; stage=first(input), seed=1, outputs=:none)
    build_geometry!(tree)
    nodes = snapshot_table(tree; attributes=(:Order, :BirthTime, :BearerAxisID, :BearerAxisInternodeIndex))
    axes = [(; id=r.node_id, parent=something(r.attr_BearerAxisID, 0),
             bearer=something(r.attr_BearerAxisInternodeIndex, 0), order=r.attr_Order,
             birth=something(r.attr_BirthTime, 0.0)) for r in nodes if r.symbol == :Axis]
    segments = [(; axis=r.axis_id, rank=r.axis_internode_index,
                 base=(r.base_x, r.base_y, r.base_z), tip=(r.tip_x, r.tip_y, r.tip_z),
                 bottom=r.base_width, top=r.top_width)
                for r in geometry_table(tree)]
    return (; input, name, axes, segments)
end

function generate(path)
    cases = []
    for (order, immediate) in ((0,0), (1,0), (1,1), (2,0), (2,1))
        for stage in 0:12
            push!(cases, reference(stage, order, immediate, 1.0, 60., 180., 10000.))
        end
        for stage in (3, 8, 12), edits in ((0.5, 20., 90., 100.), (2., 80., 180., 10000.),
                                      (1.3, 43., 137.5, 500.), (1., 60., 120., 100.))
            push!(cases, reference(stage, order, immediate, edits...))
        end
    end
    # Exercise the actual download without overriding any of its settings.
    fitted = AMAPSim.read_parameters(joinpath(ASSETS, "tree-fitted.fpa"))
    push!(cases, snapshot(fitted, "fitted", (3, 2, 0, 1.4, 48., 180., 10000.)))
    open(io -> JSON.json(io, cases), path, "w")
    return length(cases)
end

end
