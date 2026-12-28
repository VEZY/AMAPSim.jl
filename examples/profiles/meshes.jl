# Run from a Julia project containing AMAPSim. Rendering is a separate step.
using AMAPSim, Serialization
import AMAPSim: PlantGeom, MultiScaleTreeGraph as MTG
const GB = PlantGeom.GeometryBasics
const EXAMPLES = (maize=(10,2026), oil=(10,2026), cacao=(10,2026), coffee=(3,2026),
                  pb121=(10,2026))
const CACHE = get(ENV, "PROFILE_MESH_DIR", joinpath(pwd(),"profile-meshes"))
const Points = Vector{NTuple{3,Float32}}
const Faces = Vector{NTuple{3,Int}}
empty_mesh() = (points=Points(), faces=Faces())

# This palette only affects rendering, without consuming simulation draws.
function material(n, crown)
    m = get(MTG.node_attributes(n), :Material, nothing)
    isnothing(m) || return m
    sym = MTG.symbol(n)
    if sym === :Leaflets
        rank = MTG.parent(n)[:Rank]
        return rank <= 3 ? :young : rank > crown-2 ? :dry : rank <= 0.69crown ? :blade : :old
    elseif sym === :Leaf
        return (:blade,:blade,:old,:young,:blade)[mod1(MTG.node_id(n),5)]
    elseif sym === :Rachis
        return :rachis
    elseif sym === :Petiole
        return :petiole
    end
    return :stem
end

function export_mesh(name; profiles=@__DIR__(), stage=EXAMPLES[name][1],
                     seed=EXAMPLES[name][2], destination=CACHE)
    plant = generate_plant(joinpath(profiles,"$name.toml"); stage, seed)
    return export_mesh(name, plant; destination)
end

function export_mesh(name, plant; destination=CACHE, scene=profile_geometry(plant))
    mtg = scene
    pinnate = haskey(plant.profile.models,:rachis)
    factor = pinnate ? 1.0 : 0.01   # Convert native cm to m
    crown = pinnate ? plant.profile.models.shape.crown_size : 0
    meshes = Dict{Symbol,typeof(empty_mesh())}()
    nb = Dict{Symbol,Int}()
    for n in MTG.traverse(mtg, identity)
        PlantGeom.has_geometry(n) || continue
        sym = MTG.symbol(n)
        nb[sym] = get(nb,sym,0)+1
        g = get!(empty_mesh, meshes, material(n, crown))
        m = PlantGeom.refmesh_to_mesh(n)
        offset = length(g.points)
        for p in GB.coordinates(m)
            @assert all(isfinite,p)
            push!(g.points, ntuple(i -> Float32(factor*p[i]),3))
        end
        for f in GB.faces(m)
            @assert length(f) == 3
            push!(g.faces, ntuple(i -> offset + Int(f[i]),3))
        end
    end
    @assert !isempty(meshes)
    for g in values(meshes)
        @assert all(f -> all(i -> 1 <= i <= length(g.points), f), g.faces)
    end
    bounds = [extrema(p[i] for g in values(meshes) for p in g.points) for i in 1:3]
    println(name, " in m ", bounds, " • ", nb, " • ", sum(length(g.faces) for g in values(meshes)), " triangles")
    mkpath(destination)
    serialize(joinpath(destination,"$name.bin"), meshes)
    flush(stdout)
    return bounds
end

if abspath(PROGRAM_FILE) == @__FILE__
    foreach(export_mesh, isempty(ARGS) ? (:maize,:oil,:cacao,:coffee) : Symbol.(ARGS))
end
