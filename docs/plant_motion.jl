"""Regenerate the optional final-stage gallery scenes in the root environment."""
module PlantMotion
using AMAPSim, Base64, LinearAlgebra, PlantGeom
include("growth.jl")
include("archived_growth.jl")
using .GrowthGallery: V, Organ, Triangle, triangles, GB

function snapshots(database=nothing)
    fixture = joinpath(pkgdir(AMAPSim), "test/fixtures/native_originals")
    plants = Dict("coffee" => GrowthGallery.coffee(3.0))
    for (name,file,last) in ((:merisier,"merisier.fpa",6),(:rauh,"mod_Rauh.fpa",4))
        plants[string(name)] = GrowthGallery.historical(joinpath(fixture,file),name,range(0,last;length=25))[end]
    end
    isnothing(database) && return plants
    for (name,t) in (("Coco",2),("eucapf2",16),("fagus",6),("pinmar",4),
                     ("pinoir",3),("CheryTree",4))
        plant = generate_plant(joinpath(database,name*".fpa");stage=0,seed=1,outputs=:none)
        for stage in range(0,t;length=5)
            advance_to!(plant.simulation,stage)
        end
        plants[name] = ArchivedGrowth.organs(plant, startswith(name,"pin"))
    end
    plants
end

# A mature coffee has 613 individually shaped blades. Sample the teaching
# mesh at 15 stations across five rails, including both margins and midrib.
function coffee_blade(o)
    length(o.points) == 29 * 11 && o.faces[1] == (1,2,13) ||
        error("Review sampling of the coffee grid")
    points = [o.points[11*i+j] for i in 0:2:28 for j in (1,4,6,8,11)]
    faces = Triangle[]
    for i in 0:13, j in 1:4
        k = 5*i+j
        push!(faces, (k,k+1,k+6), (k,k+6,k+5))
    end
    points, faces
end

function tube(o, minimum_width)
    # The PlantGeom tube's unit section spans -0.5 to 0.5. Keep even the
    # centreline-only pine shoots visible at the gallery's initial scale.
    widths = max.(minimum_width, [o.bottom,o.top])
    geometry = PlantGeom.ExtrudedTubeGeometry([Tuple(o.base),Tuple(o.tip)];
        n_sides=8, radii=widths, torsion=false, cap_ends=true)
    mesh = PlantGeom.geometry_to_mesh(geometry)
    V.(GB.coordinates(mesh)), triangles(mesh)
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

function encode(name, organs)
    # Group repeated tessellations. Each record contains the guide endpoints
    # and the placed vertices, in signed little-endian 16-bit XYZ triples.
    # The simulated root is (0,0,0) for all nine profiles.
    @assert iszero(first(organs).base)
    height = maximum(o.tip[3] for o in organs)
    groups = Dict{Tuple{Symbol,Int,Vector{Triangle}},IOBuffer}()
    guides = name == "Coco" ? leaflet_guides(organs) : nothing
    for o in organs
        points,faces = if o.kind === :stem
            tube(o, height * (startswith(name, "pin") ? 0.003 : 0.0014))
        elseif name == "coffee" && o.kind === :leaf
            coffee_blade(o)
        else
            o.points, o.faces
        end
        a,b = o.kind === :leaf && !isnothing(guides) ? guides[o.base] : (o.base,o.tip)
        bytes = get!(IOBuffer, groups, (o.kind,length(points),faces))
        for vertices in ((a,b), points), vertex in vertices, x in vertex
            write(bytes, htol(round(Int16, x * (30000 / height))))
        end
    end
    # Use a script-local payload so a site opened from disk needs no fetch.
    io = IOBuffer()
    print(io, "document.currentScript.plant=[")
    for (i,key) in enumerate(sort!(collect(keys(groups))))
        kind,n,faces = key
        i == 1 || print(io, ",")
        print(io, "{\"kind\":\"", kind, "\",\"size\":", n, ",\"faces\":[")
        join(io, (j-1 for tri in faces for j in tri), ",")
        print(io, "],\"xyz\":\"", base64encode(take!(groups[key])), "\"}")
    end
    println(io, "];")
    take!(io)
end

function generate(plants=snapshots(); dir=joinpath(@__DIR__, "src/assets/motion"))
    mkpath(dir)
    for (name,organs) in plants
        bytes = encode(name, organs)
        write(joinpath(dir, name * ".js"), bytes)
        @info name organs=length(organs) bytes=length(bytes)
    end
end
end
