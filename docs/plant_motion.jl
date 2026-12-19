"""Regenerate the gallery's stage sequences in the root environment."""
module PlantMotion
using AMAPSim, Base64, LinearAlgebra, PlantGeom
include("growth.jl")
include("archived_growth.jl")
using .GrowthGallery: V, Organ, Triangle, triangles, GB

# Opening stages correspond to the existing growth plates. Maritime pine
# has an invalid cycle distribution beyond stage 4 in this database.
const ARCHIVE = (("Coco",2,4), ("eucapf2",16,40), ("fagus",6,10), ("pinmar",4,4),
                 ("pinoir",3,8), ("CheryTree",4,6))

# Each coffee blade is individually shaped. Sample the teaching grid at
# 15 stations on five rails, or eight on three rails for dense late crowns.
function coffee_blade(o, dense)
    length(o.points) == 29 * 11 && o.faces[1] == (1,2,13) ||
        error("Review sampling of the coffee grid")
    rows = dense ? (0:4:28) : (0:2:28)
    rails = dense ? (1,6,11) : (1,4,6,8,11)
    n = length(rails)
    points = [o.points[11*i+j] for i in rows for j in rails]
    faces = Triangle[]
    for i in 0:length(rows)-2, j in 1:n-1
        k = n*i+j
        push!(faces, (k,k+1,k+n+1), (k,k+n+1,k+n))
    end
    points, faces
end

# A coconut leaflet has several connected drawings. Give them one common
# guide so the same point on two sections receives the same displacement.
function leaflet_guides(organs)
    parts = filter(o -> o.kind === :leaf, organs)
    next = Dict(o.base => o.tip for o in parts)
    ends = Set(values(next))
    length(next) == length(ends) == length(parts) || error("Branching leaflet sections")
    guides = Dict{V,Tuple{V,V}}()
    for start in keys(next)
        start in ends && continue
        tip = start
        while haskey(next, tip)
            tip = next[tip]
        end
        p = start
        while p != tip
            guides[p] = (start,tip)
            p = next[p]
        end
    end
    length(guides) == length(parts) || error("Cyclic leaflet sections")
    guides
end

# Reuse one PlantGeom tube and one illustrative PF1 blade. All other
# historical drawings keep their placed vertices and shared face lists.
function templates(name)
    tube = PlantGeom.extrude_tube_mesh([(0.,0.,0.),(1.,0.,0.)];
        n_sides=8, cap_ends=true, torsion=false)
    shapes = Dict(:stem => (V.(GB.coordinates(tube)), triangles(tube)))
    if name == "eucapf2"
        shapes[:leaf] = (V.(GB.coordinates(ArchivedGrowth.blade)), ArchivedGrowth.blade_faces)
    end
    shapes
end

function frame(io, name, stage, organs, shapes)
    @assert iszero(first(organs).base)
    height = maximum(o -> o.tip[3], organs)
    extent(o) = max(maximum(abs,o.base), maximum(abs,o.tip), o.bottom, o.top,
                    maximum(p -> maximum(abs,p), o.points; init=0.))
    scale = maximum(extent, organs)
    @assert isfinite(scale) && scale >= height > 0
    guides = name == "Coco" ? leaflet_guides(organs) : nothing
    groups = Dict{Tuple{Symbol,Int,Vector{Triangle}},IOBuffer}()
    minimum_width = height * (startswith(name, "pin") ? 0.003 : 0.0014)
    for o in organs
        shared = haskey(shapes, o.kind)
        points,faces = if shared
            shapes[o.kind]
        elseif name == "coffee" && o.kind === :leaf
            coffee_blade(o, stage > 3)
        else
            o.points, o.faces
        end
        a,b = o.kind === :leaf && !isnothing(guides) ? guides[o.base] : (o.base,o.tip)
        bytes = get!(IOBuffer, groups, (o.kind,length(points),faces))
        # Signed little-endian 16-bit coordinates. The viewer restores each
        # frame's physical scale before fitting the camera for playback.
        emit(x) = write(bytes, htol(round(Int16, x * (30000 / scale))))
        for vertex in (a,b), x in vertex
            emit(x)
        end
        if shared
            for width in (o.bottom, o.top)
                emit(o.kind === :leaf ? 0.38 * norm(b-a) : max(minimum_width, width))
            end
        else
            for vertex in points, x in vertex
                emit(x)
            end
        end
    end
    print(io, "{\"stage\":",stage,",\"scale\":",scale,",\"groups\":[")
    for (i,key) in enumerate(sort!(collect(keys(groups))))
        kind,n,faces = key
        i == 1 || print(io, ",")
        print(io, "{\"kind\":\"", kind, "\",\"size\":", n, ",\"faces\":[")
        join(io, (j-1 for tri in faces for j in tri), ",")
        print(io, "],\"xyz\":\"", base64encode(take!(groups[key])), "\"}")
    end
    print(io, "]}")
end

function sequence(snapshot, dir, name, opening, stages)
    shapes = templates(name)
    io = IOBuffer()
    print(io, "document.currentScript.plant={\"opening\":",opening,",\"templates\":{")
    for (i,kind) in enumerate(sort!(collect(keys(shapes))))
        i == 1 || print(io, ",")
        print(io, "\"",kind,"\":[")
        join(io, (round(Int, x*10000) for point in first(shapes[kind]) for x in point), ",")
        print(io, "]")
    end
    print(io, "},\"frames\":[")
    for (i, stage) in enumerate(stages)
        i == 1 || print(io, ",")
        organs = snapshot(stage)
        frame(io, name, stage, organs, shapes)
        @info name stage count=length(organs)
    end
    println(io, "]};")
    write(joinpath(dir, name * ".js"), take!(io))
end

function generate(database=nothing; dir=joinpath(@__DIR__, "src/assets/motion"))
    mkpath(dir)
    sequence(dir, "coffee", 3, 1:6) do t
        GrowthGallery.coffee(Float64(t))
    end
    # Live Wasm profiles only need a single offline fallback.
    fixture = joinpath(pkgdir(AMAPSim), "test/fixtures/native_originals")
    for (name,file,t) in ((:merisier,"merisier.fpa",6),(:rauh,"mod_Rauh.fpa",4))
        sequence(dir, string(name), t, t:t) do stage
            last(GrowthGallery.historical(joinpath(fixture,file),name,range(0,stage;length=25)))
        end
    end
    isnothing(database) && return
    for (name,opening,limit) in ARCHIVE
        plant = generate_plant(joinpath(database,name*".fpa");stage=0,seed=1,outputs=:none)
        sequence(dir, name, opening, 1:limit) do t
            advance_to!(plant.simulation,t)
            ArchivedGrowth.organs(plant, startswith(name,"pin"))
        end
    end
end
end
