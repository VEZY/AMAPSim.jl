# A fixed camera and one evolving plant. Slow down near the ear and tassel.
const TIMES = [range(1.0,7.4; length=65); range(7.46,9.8; length=40); range(9.81,10.0; length=20)]
frame(i) = "maize_" * lpad(string(i),3,'0')

if ARGS == ["meshes"]
    include("meshes.jl")
    let plant = generate_plant(joinpath(@__DIR__,"maize.toml"); seed=2026)
        mkpath(CACHE)
        open(joinpath(CACHE,"growth.csv"),"w") do io
            println(io,"frame,time,emitted_leaves,events")
            for (i,t) in enumerate(TIMES)
                advance_to!(plant,t)
                export_mesh(frame(i), plant)
                println(io,join((i,t,only(summary_table(plant)).leaf_count,length(event_table(plant))),','))
            end
        end
        reference = generate_plant(joinpath(@__DIR__,"maize.toml"); seed=2026,stage=10)
        @assert isequal(event_table(plant),event_table(reference))
    end
elseif ARGS == ["render"]
    include("studio.jl")
    let backend = Mantle.defaultbackend()
        res = parse(Int,get(ENV,"RES","672"))
        spp = parse(Int,get(ENV,"SPP","16"))
        view = VIEWS.maize
        final = deserialize(joinpath(CACHE,frame(length(TIMES))*".bin"))
        camera = framing(:maize,final,view)
        for i in eachindex(TIMES)
            portrait(frame(i), backend, res, spp; view, style=:maize, camera)
        end
    end
else
    error("Use growth.jl meshes in the simulation project, then growth.jl render in the RayMakie project")
end
