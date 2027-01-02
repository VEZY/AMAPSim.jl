# Render one evolving individual with a fixed camera. The two steps use
# separate Julia projects. See README.md for commands and assumptions.
function schedule(name)
    name === :maize && return [range(1.0,7.4; length=65); range(7.46,9.8; length=40); range(9.81,10.0; length=20)]
    # One plastochron per frame keeps the age of the emerging frond stable.
    name === :oil && return [10.0 - i*(10/145.35) for i in 124:-1:0]
    name === :cacao && return range(0.6,10.0; length=125)
    name === :coffee && return range(0.5,3.0; length=125)
    throw(ArgumentError("Choose maize, oil, cacao or coffee"))
end
frame(name,i) = string(name,"_",lpad(string(i),3,'0'))
table(name) = name === :maize ? "growth.csv" : "$(name)_growth.csv"

function simulate_sequence(name)
    times = schedule(name)
    file = joinpath(@__DIR__, "$name.toml")
    plant = generate_plant(file; seed=2026)
    mkpath(CACHE)
    open(joinpath(CACHE,table(name)),"w") do io
        println(io,"frame,time,emitted_leaves,events")
        for (i,t) in enumerate(times)
            advance_to!(plant,t)
            export_mesh(frame(name,i), plant)
            println(io,join((i,t,only(summary_table(plant)).leaf_count,length(event_table(plant))),','))
            flush(io)
        end
    end
    reference = generate_plant(file; seed=2026,stage=Int(last(times)))
    @assert isequal(event_table(plant),event_table(reference))
    @assert isequal(summary_table(plant),summary_table(reference))
    println("Verified direct event and summary parity for ",name)
end

# Read one mesh at a time. Only the extremal vertices along the camera
# axes and the normals of the perspective frustum can affect the framing.
function sequence_camera(name, times, view)
    az = deg2rad(parse(Float32,get(ENV,"AZ",string(view[1]))))
    el = deg2rad(parse(Float32,get(ENV,"EL",string(view[2]))))
    x = Vec3f(cos(az),sin(az),0)
    y = Vec3f(-sin(az),cos(az),0)
    z = Vec3f(0,0,1)
    v = sin(el)*y + cos(el)*z
    d = -cos(el)*y + sin(el)*z
    q = d*(0.428f0*FIELD/DISTANCE)
    directions = (x,-x,v,-v,d,-d,q+x,q-x,q+v,q-v)
    best = fill(-Inf32,length(directions))
    points = fill(Vec3f(0,0,0),length(directions))
    low = 0f0
    function accumulate!(best,points,groups,dirs,previous)
        lowest = previous
        for g in values(groups), p in g.points
            lowest = min(lowest,p[3])
            p[3] < -1f-6 && continue
            for (j,axis) in enumerate(dirs)
                score = dot(axis,Vec3f(p))
                if score > best[j]
                    best[j],points[j] = score,Vec3f(p)
                end
            end
        end
        return lowest
    end
    for i in eachindex(times)
        groups = deserialize(joinpath(CACHE,frame(name,i)*".bin"))
        low = accumulate!(best,points,groups,directions,low)
    end
    @assert all(isfinite,best)
    println(name, "  min z (m) = ", low)
    return framing(name, (support=(;points),), view)
end

function render_sequence(name,backend; first_frame=1)
    times = schedule(name)
    first_frame in eachindex(times) || throw(ArgumentError("Invalid first frame: $first_frame"))
    res = parse(Int,get(ENV,"RES","672"))
    spp = parse(Int,get(ENV,"SPP","16"))
    view = VIEWS[name]
    camera = sequence_camera(name,times,view)
    for i in first_frame:lastindex(times)
        portrait(frame(name,i),backend,res,spp; view, style=name, camera)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    names = length(ARGS) < 2 ? [:maize] : Symbol.(ARGS[2:end])
    if get(ARGS,1,"") == "meshes"
        include("meshes.jl")
        foreach(simulate_sequence,names)
    elseif get(ARGS,1,"") == "render"
        include("studio.jl")
        let backend = Mantle.defaultbackend(), start = parse(Int,get(ENV,"FIRST_FRAME","1"))
            for (i,name) in enumerate(names)
                render_sequence(name,backend; first_frame=i==1 ? start : 1)
            end
        end
    else
        error("Use growth.jl meshes [species...] and then growth.jl render [species...]")
    end
end
