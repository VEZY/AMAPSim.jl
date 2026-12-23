using AMAPSim
using LinearAlgebra: cross, dot, norm
using MultiScaleTreeGraph: node_id, traverse
import PlantGeom

include("responses.jl")
import .EnvironmentResponses as ER

# Frozen Rubi architecture. Each foliar program produces a real Leaf.
function coffee_snapshot(; stage=1)
    tree = generate_plant(joinpath(@__DIR__, "..", "coffee", "input", "coffee_demo.fpa");
        product_symbols=Dict("Opposite leaf pairs" => :Leaf), stage, seed=2026)
    build_geometry!(tree)
    rows = geometry_table(tree)
    nodes = Dict(node_id(n) => n for n in traverse(tree.topology.scene, identity))
    stems = [(plant=1, base=[r.base_x, r.base_y, r.base_z] / 100,
              tip=[r.tip_x, r.tip_y, r.tip_z] / 100, radius=max(r.base_width, r.top_width) / 200)
             for r in rows if r.organ_symbol === :Internode]
    # The coffee blade is an open surface. Retain one area-normal vector and
    # centre per triangle to evaluate wind reversal without remeshing.
    patches = NamedTuple{(:centre, :area_normal),Tuple{Vector{Float64},Vector{Float64}}}[]
    gb = PlantGeom.GeometryBasics
    leaves = filter(r -> r.organ_symbol === :Leaf, rows)
    for leaf in leaves
        mesh = PlantGeom.refmesh_to_mesh(nodes[leaf.organ_id])
        xyz = [collect(Float64, point) ./ 100 for point in gb.coordinates(mesh)]
        for face in gb.faces(mesh)
            a, b, c = (xyz[i] for i in face)
            push!(patches, (centre=(a + b + c) / 3, area_normal=cross(b - a, c - a) / 2))
        end
    end
    return (; tree, stems, patches, leaves=length(leaves))
end

"""Sum exposed blade drag and its moment at the stem base. No sheltering."""
function canopy_load(snapshot, velocity)
    origin = first(snapshot.stems).base
    force = zeros(3)
    moment = zeros(3)
    iszero(norm(velocity)) && return (; force, moment)
    wind = ER.unit(velocity)
    for patch in snapshot.patches
        load = ER.drag(velocity, abs(dot(patch.area_normal, wind)))
        force .+= load
        moment .+= cross(patch.centre - origin, load)
    end
    return (; force, moment)
end

function experiment(snapshot=coffee_snapshot())
    # One potential new shoot at the highest woody tip. The second plant is
    # a translated copy. Test contact, separation, then release after contact.
    tip = argmax(segment -> segment.tip[3], snapshot.stems).tip
    bud = (plant=1, point=tip, waits=0, state=:active)
    function neighbour(distance, state)
        offset = [distance, 0.0, 0.0]
        other = [(plant=2, base=s.base + offset, tip=s.tip + offset, radius=s.radius)
                 for s in snapshot.stems]
        only(ER.compete([state], other; gap=0.025, max_wait=3))
    end
    close = neighbour(0.02, bud)
    released = neighbour(2.0, close)
    persistent = neighbour(0.02, neighbour(0.02, close))
    light = [[-1.0,0,1], [1.0,0,1]]
    heading(weights) = ER.turn([0.,0.,1.], light, weights; sensitivity=0.3, max_turn=0.2)
    return (; leaves=snapshot.leaves, stems=length(snapshot.stems),
        turn_degrees=[asind(first(heading(w))) for w in ([4,1], [1,1], [1,4])],
        competition=(close.state, released.state, persistent.state),
        winds=[canopy_load(snapshot, [speed,0.,0.]) for speed in (0.,2.,4.,-2.)])
end

# For independent plants the calendar offset can stay outside AMAPSim.
# Return nothing before emergence, then advance only by local elapsed time.
function cohort!(tree, date, start)
    date < start && return nothing
    age = date - start
    horizon = tree.parameters.initialization.maximum_age
    if age > horizon
        @warn "Cohort age exceeds the FPA simulation horizon" age horizon
    end
    advance_to!(tree.simulation, age)
    build_geometry!(tree)
    return geometry_table(tree)
end

# Preview the first crossing of a horizontal cut on each rising segment.
# This diagnostic deliberately leaves bud queues and the original MTG intact.
function cut_points(stems; date, treatment, height)
    date == treatment || return Vector{Float64}[]
    return [s.base + ((height - s.base[3]) / (s.tip[3] - s.base[3])) * (s.tip - s.base)
            for s in stems if s.base[3] < height <= s.tip[3]]
end

# Toy sapwood bookkeeping. Assume concentric rings of increasing outer
# radii in metres. Only the youngest k increments remain conductive.
function conducting_area(radii, k)
    k isa Integer && k > 0 || throw(DomainError(k))
    all(r -> isfinite(r) && r >= 0, radii) && issorted(radii) ||
        throw(ArgumentError("radii must be finite, nonnegative and nondecreasing"))
    isempty(radii) && return 0.0
    inner = length(radii) > k ? radii[end-k] : 0.0
    return π * (last(radii)^2 - inner^2)
end
