"""An experimental light response of newly formed Rubi internodes."""
module CoffeePhototropism

using AMAPSim
using LinearAlgebra: cross, dot, norm
import PlantSimEngine as PSE
import ArchimedLight as AL
import PlantGeom as PG
import GeometryBasics as GB
import MultiScaleTreeGraph as MTG

include(joinpath(@__DIR__, "..", "environment", "responses.jl"))

module Rubi
include(joinpath(@__DIR__, "..", "coffee", "run.jl"))
end

# East, west, north, south, looking from the apex towards the sky.
const SKY = let c = sqrt(0.5)
    ((c, 0., c), (-c, 0., c), (0., c, c), (0., -c, c))
end
const DT = 1 / 16 # virtual age, shorter than successive woody emissions in Rubi
const PROBE = GB.Mesh(
    GB.Point{3,Float64}[(-0.01,-0.01,0), (0.01,-0.01,0), (0.01,0.01,0), (-0.01,0.01,0)],
    GB.TriangleFace{Int}[(1,2,3), (1,3,4)],
)

function _reconstruct!(tree, adjust_orientation! = nothing)
    # Keep Rubi's insertion, leaf shape, pitch and roll. Its separate upturn
    # distributes a total angle over the entire axis and would rebend old wood.
    AMAPSim._build_geometry!(adjust_orientation!, tree.topology;
        parameters=tree.parameters, cap_ends=true,
        rng=AMAPSim.stochastic_stream(tree.seed, :coffee_geometry),
        organ_prototypes=Dict(:Leaf => Rubi.coffee_leaf_prototype()))
    return tree
end

place!(tree) = Rubi.orient_leaf_laminae!(_reconstruct!(tree))

function coffee(age, x_m; seed=Rubi.CANONICAL_SEED)
    tree = generate_plant(Rubi.coffee_parameters(); stage=age, seed, position=(100 * x_m, 0., 0.))
    Rubi.finalize_coffee!(tree, age)
    return place!(tree)
end

# An active apical Bud shares a Phytomer with its last wood product.
# Distinct AMAPSim simulations can assign the very same ID to two buds.
function apices(tree, plant)
    states = PSE.model_status(tree.model, tree.topology.plant).bud_states
    tips = NamedTuple[]
    # Keep geometry_table's selection and stable order, but only compute
    # coordinates for internodes carrying a live bud.
    for node in AMAPSim._geometry_nodes(tree.topology)
        PG.has_geometry(node) || throw(ArgumentError("organ $(MTG.node_id(node)) has no reconstructed geometry"))
        MTG.symbol(node) === :Internode || continue
        for bud in MTG.children(parent(node))
            MTG.symbol(bud) === :Bud || continue
            id = UInt64(MTG.node_id(bud))
            states[id].ended && continue
            axis = AMAPSim._ancestor_with_symbol(node, :Axis)
            tip_cm = AMAPSim._geometry_coordinates(node, true).tip
            push!(tips, (; plant, bud_id=id, axis_id=MTG.node_id(axis),
                         bearer_id=MTG.node_id(node), tip_cm))
        end
    end
    return tips
end

function probe_position(tip)
    x, y, z = tip.tip_cm
    return (0.01x, 0.01y, 0.01z + 0.005)
end

function light_scene(plants, tips; domain=(-2., -2., 2., 2.))
    # The origin and all plant translations are already in the world meshes.
    # Convert cm to m once, at the entry to the light scene.
    PG.make_scene(; domain) do builder
        serial = 0
        for (index, plant) in enumerate(plants), node in MTG.traverse(plant.topology.plant, identity)
            PG.has_geometry(node) || continue
            serial += 1
            PG.add_object!(builder, PG.refmesh_to_mesh(node);
                group="coffee", type=String(MTG.symbol(node)), id=serial, scale=0.01,
                coffee_plant=index, coffee_organ=MTG.node_id(node))
        end
        for (i, tip) in enumerate(tips)
            PG.add_object!(builder, PROBE; group="apex", type="Bud", id=i,
                at=probe_position(tip))
        end
    end
end

"""Measure incident PAR in W/m² by sky sector for all buds in a common scene."""
function measure(plants, par; pixel_size=0.001)
    length(par) == length(SKY) && all(x -> isfinite(x) && x >= 0, par) ||
        throw(ArgumentError("provide four nonnegative finite PAR fluxes"))
    isfinite(pixel_size) && pixel_size > 0 || throw(ArgumentError("invalid pixel size"))
    tips = [tip for (i, tree) in enumerate(plants) for tip in apices(tree, i)]
    isempty(tips) && return NamedTuple[]
    scene = light_scene(plants, tips)
    # The builder retains the probe ordinal on the root and gives its
    # surface a fresh scene ID. The incident-power array uses the latter.
    ids = Dict(root[:id] => MTG.node_id(only(MTG.children(root)))
        for root in MTG.children(scene.mtg) if root[:group] == "apex")
    length(ids) == length(tips) || error("incomplete bud to sensor mapping")
    areas = PG.node_areas(scene)
    models = AL.models_for(
        "coffee" => ("*" => AL.translucent(par=0., nir=0., transparency=0.),),
        "apex" => ("Bud" => AL.virtual_sensor(),),
    )
    options = AL.LightOptions(; toricity=false, scattering=false,
        pixel_size, cache_pixel_table=false, cache_radiation=false)
    # Separate first-order solves keep the direction of each beam.
    sectors = map(SKY, Tuple(par)) do direction, flux
        iszero(flux) && return zeros(length(tips))
        grid = AL.TurtleGrid([AL.TurtleSector(1, direction, 1., :sky)])
        light = AL.compute_first_order(scene, models, grid,
            AL.DirectionalFluxes([1], [Float64(flux)], [0.]), options)
        [light.incident_power.par[ids[i]] / areas[ids[i]] for i in eachindex(tips)]
    end
    return map(eachindex(tips)) do i
        beams = map(values -> values[i], sectors)
        merge(tips[i], (; par=beams, par_total=sum(beams),
            light_vector=EnvironmentResponses.light_vector(SKY, beams)))
    end
end

# The Rubi FPA is monopodial. PlantGeom composes this world rotation after
# ordinary AMAPSim insertion and bending, before passing the frame to children.
function _turn!(node, tangent, light_vector, sensitivity, max_turn)
    heading = EnvironmentResponses.turn(tangent, light_vector; sensitivity, max_turn)
    normal = cross(tangent, heading)
    sine = norm(normal)
    sine <= eps(Float64) && return 0.0
    attrs = MTG.node_attributes(node)
    (get(attrs, :SympodialTransition, false) === true ||
        !isnothing(get(attrs, :WorldAxisAngle, nothing))) &&
        throw(ArgumentError("the new internode already has an orientation rule"))
    axis = normal / sine
    # Recovering the angle from a saturated heading can round one ulp above the limit.
    angle = min(max_turn, atan(sine, dot(tangent, heading)))
    node[:WorldAxisX], node[:WorldAxisY], node[:WorldAxisZ] = axis
    node[:WorldAxisAngle] = angle
    return angle
end

function _grow!(tree, plant, target, measurements, sensitivity, max_turn, elongation, response;
                finalize! = Rubi.finalize_coffee!)
    # Bud IDs persist through elongation. A branch born inside this interval
    # has no prior measurement and retains its botanical insertion angle.
    sampled = Dict(t.bud_id => t for t in measurements if t.plant == plant)
    # The trace is append-only for this plant. Read only new events instead
    # of normalizing the complete history twice for each interval.
    previous = length(PSE.model_status(tree.model, tree.topology.plant).event_trace)
    advance_to!(tree.simulation, target)
    trace = PSE.model_status(tree.model, tree.topology.plant).event_trace
    increments = NamedTuple[]
    for e in @view trace[previous+1:end]
        get(e, :organ_symbol, nothing) === :Internode || continue
        # A deferred bud may catch up several nodes in one interval. Only its
        # first extension had a sensor. Later ones inherit the rotated frame.
        tip = pop!(sampled, e.bud_id, nothing)
        isnothing(tip) && continue
        signal = response(tip.par_total)
        factor = elongation ? Float64(signal.factor) : 1.0
        isfinite(factor) && factor > 0 || throw(DomainError(factor, "invalid length factor"))
        node = MTG.get_node(tree.topology.scene, e.organ_id)
        potential_cm = node[:Length]
        if elongation
            PG.set_growth_attributes!(node, (
                ElongationFactor=factor, LightVigor=signal.vigor,
                Length=potential_cm * factor,
            ); bump_scene=false)
        end
        push!(increments, (; e, tip, node, potential_cm, factor, vigor=signal.vigor))
    end
    if elongation
        # Maturation can update previously formed internodes as well.
        for node in MTG.traverse(tree.topology.plant, identity)
            MTG.symbol(node) === :Internode || continue
            isnothing(node[:ElongationFactor]) && continue
            PSE.model_status(tree.model, node).Length = node[:Length]
        end
        isempty(increments) || PG.bump_scene_version!(tree.topology.scene)
    end
    finalize!(tree, target)
    if isempty(increments)
        # Older organs can still mature when no measured apex extends.
        place!(tree)
        return NamedTuple[]
    end
    # Measure tangents after bending and radial placement. Read all shoots
    # in the same initial pose before propagating their turns to descendants.
    growth = NamedTuple[]
    rotations = Tuple{MTG.Node,MTG.Node}[]
    function orient_shoots!(positions)
        for (; e, tip, node, potential_cm, factor, vigor) in increments
            rank = AMAPSim._internode_axis_index_value(node)
            shoot = get(positions, (tip.axis_id, rank), nothing)
            !isnothing(shoot) && shoot[:SourceNodeID] == e.organ_id || error("apex changed axis")
            bearer = get(positions, (tip.axis_id, rank - 1), nothing)
            !isnothing(bearer) && bearer[:SourceNodeID] == tip.bearer_id ||
                error("more than one extension at this apex during the interval")
            tangent = collect(AMAPSim._geometry_coordinates(shoot, true).direction)
            angle = _turn!(shoot, tangent, tip.light_vector, sensitivity, max_turn)
            iszero(angle) || push!(rotations, (node, shoot))
            push!(growth, (; plant, bud_id=tip.bud_id, axis_id=tip.axis_id, organ_id=e.organ_id,
                birth=e.time, par=get(tip, :par, nothing), par_total=tip.par_total,
                light_vector=tip.light_vector, vigor, factor, potential_cm, length_cm=node[:Length],
                tangent, angle))
        end
        return !isempty(rotations)
    end
    _reconstruct!(tree, orient_shoots!)
    # Persist only after every bud has been validated and placed.
    for (node, shoot) in rotations
        for key in (:WorldAxisX, :WorldAxisY, :WorldAxisZ, :WorldAxisAngle)
            node[key] = shoot[key]
        end
    end
    Rubi.orient_leaf_laminae!(tree)
    return map(growth, increments) do g, increment
        pose = AMAPSim._geometry_coordinates(increment.node, true)
        merge(g, (heading=collect(pose.direction), tip_cm=pose.tip))
    end
end

"""
    run_example(; steps=8, neighbour_x_m=0.20, sensitivity=0.3, elongation=true)

Grow a stage-1 Rubi coffee tree and its stage-2 neighbour. Both receive
the same incident sky. Set `neighbour_x_m=nothing` for the isolated control
or `sensitivity=0` for ordinary AMAPSim orientations. Set `elongation=false`
to keep potential lengths. The `response` function maps total PAR to a named
tuple with `vigor` and `factor` for one new internode. The four PAR components
in W/m² point east, west, north and south at 45° elevation. Angles are in
radians. Each interval spans 1/16 virtual age unit. No calendar is assumed.
An optional `on_frame(plants, frame)` observer can record the geometry
before the next step mutates the plants.
Supply `light_model(plants, tips, step)` to replace the four-beam fixture.
Each returned tip must include `par_total` in W/m² and `light_vector`.
"""
function run_example(; steps=8, neighbour_x_m=0.20, sensitivity=0.3,
                     max_turn=0.2, par=(100.,100.,100.,100.), pixel_size=0.001,
                     elongation::Bool=true, response=EnvironmentResponses.shoot_response,
                     on_frame=nothing, light_model=nothing)
    steps isa Integer && !(steps isa Bool) && steps > 0 ||
        throw(ArgumentError("steps must be a positive integer"))
    isnothing(neighbour_x_m) || (isfinite(neighbour_x_m) && !iszero(neighbour_x_m)) ||
        throw(ArgumentError("use a nonzero neighbour offset in metres or nothing"))
    isfinite(sensitivity) && sensitivity >= 0 && 0 <= max_turn <= π/2 ||
        throw(ArgumentError("invalid turn sensitivity or limit"))
    first_plant = coffee(1, 0.)
    plants = isnothing(neighbour_x_m) ? (first_plant,) : (first_plant, coffee(2, neighbour_x_m))
    frames = map(1:steps) do step
        # Freeze the entire stand before either tree grows. Rebuild the
        # optical scene next interval from the realised surfaces of both.
        measurements = if isnothing(light_model)
            measure(plants, par; pixel_size)
        else
            tips = [tip for (i, tree) in enumerate(plants) for tip in apices(tree, i)]
            light_model(plants, tips, step)
        end
        ages = map(tree -> tree.requested_stage + step * DT, plants)
        growth = NamedTuple[]
        for (i, tree) in enumerate(plants)
            append!(growth, _grow!(tree, i, ages[i], measurements, sensitivity, max_turn,
                elongation, response))
        end
        frame = (; elapsed=step*DT, sampled_at=ages .- DT, ages, measurements, growth)
        isnothing(on_frame) || on_frame(plants, frame)
        frame
    end
    return (; plants, frames)
end

"""Growth increments of the original terminal bud, in emission order."""
function leader(run, plant=1)
    bud = MTG.node_id(run.plants[plant].topology.bud)
    return [g for frame in run.frames for g in frame.growth
            if g.plant == plant && g.bud_id == bud]
end

end # module
