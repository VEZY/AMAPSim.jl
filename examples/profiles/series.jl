# One series.toml per dossier. Run the three passes with the same arguments.
# Use a private local cache. Never deserialize meshes from an untrusted source.
using TOML, SHA
length(ARGS) >= 2 || error("series.jl meshes|render|finish DIR [DIR...]")
const MODE = first(ARGS)
const WORK = abspath(get(ENV, "SERIES_CACHE", joinpath("build","series")))
ENV["PROFILE_MESH_DIR"] = ENV["DESTDIR"] = WORK
include("growth.jl")
if MODE == "meshes"
    include("meshes.jl")
elseif MODE == "render"
    include("studio.jl")
elseif MODE == "finish"
    using CairoMakie, FFMPEG_jll
else
    error("Unknown pass $MODE")
end

function specification(dir)
    spec = joinpath(dir,"series.toml")
    cfg = TOML.parsefile(spec)
    file = joinpath(dir,cfg["profile"])
    id = splitext(basename(file))[1]
    occursin(r"^[A-Za-z0-9_-]+$",id) || error("Use a plain profile name")
    n = cfg["frames"]
    2 <= n <= 999 || error("Choose 2 to 999 frames")
    times = range(cfg["start"],cfg["stop"];length=n)
    ages = times .* get(cfg,"scale",1.0)
    # Isolate configurations, including changes to the development file.
    fpa = joinpath(dirname(file),only(TOML.parsefile(file)["templates"])["architecture"]["source"])
    key = bytes2hex(sha256(vcat(read(spec),read(file),read(fpa))))[1:12]
    name = id * "-" * key
    (;dir,cfg,file,name,n,times,ages)
end

function sample_series(s)
    (;dir,cfg,file,name,times,ages) = s
    part = Symbol(cfg["part"])
    table = profile_series(file,times; ages,seed=cfg["seed"]) do i,p
        scene = haskey(cfg,"foliage_detail") ?
            profile_geometry(p;foliage_detail=Symbol(cfg["foliage_detail"])) : profile_geometry(p)
        d = profile_dimensions(p;scene)
        export_mesh(frame(name,i),p;scene)
        (;d.height_m,width_m=sum(d.widths_m)/length(d.widths_m),d.min_z_m,
           visible=get(d.parts,part,0))
    end
    folder = mkpath(joinpath(dir,"results"))
    open(joinpath(folder,"series.csv"),"w") do io
        println(io,"frame,time,age,sites,events,height_m,mean_width_m,min_z_m,count_",part)
        for r in table
            println(io,join((r.frame,r.time,r.age,r.leaves,r.events,values(r.result)...),','))
        end
    end
    println("Verified direct event and summary parity for ",name)
end
if MODE == "meshes"
    foreach(sample_series ∘ specification, ARGS[2:end])
end

function material_for(style::NamedTuple, part)
    color = get(style.palette,string(part),nothing)
    isnothing(color) && return material_for(style.base,part)
    return Hikari.Diffuse(color=Tuple(Float32.(color)))
end

function render_series(s,backend)
    (;dir,cfg,name,n,times) = s
    view = Tuple(cfg["view"])
    base = Symbol(get(cfg,"material","generic"))
    style = haskey(cfg,"palette") ? (;base,palette=cfg["palette"]) : base
    camera = sequence_camera(name,times,view)
    res = parse(Int,get(ENV,"RES","720"))
    spp = parse(Int,get(ENV,"SPP","18"))
    for i in 1:n
        portrait(frame(name,i),backend,res,spp;view,style,camera)
        flush(stdout)
    end
    tmp = mktempdir(WORK)
    withenv("DESTDIR"=>tmp) do
        portrait(frame(name,n),backend,1080,48;view,style,camera)
        mv(joinpath(tmp,frame(name,n)*".png"),joinpath(dir,"portrait.png");force=true)
    end
end

if MODE == "render"
    backend = Mantle.defaultbackend()
    for dir in ARGS[2:end]
        render_series(specification(dir),backend)
    end
end

function finish_series(s)
    (;dir,cfg,name,n,ages) = s
    db = joinpath(dir,"results","series.csv")
    lines = readlines(db)
    length(lines)==n+1 || error("Unexpected sample count")
    data = reduce(hcat, (parse.(Float64,split(line,',')) for line in lines[2:end]))
    all(isapprox.(data[3,:],ages)) || error("Unexpected age grid")
    fig = Figure(size=(1030,575),backgroundcolor=:white,fontsize=16)
    Label(fig[1,1:2],cfg["title"]*"   /   Développement simulé",fontsize=24,
          font=:bold,halign=:left,color="#143c34")
    xname = get(cfg,"unit","Temps de développement AMAPSim")
    a = Axis(fig[2,1], xlabel=xname,ylabel="Dimension (m)")
    lines!(a,ages,data[6,:],color="#18644d",linewidth=3,label="Hauteur")
    lines!(a,ages,data[7,:],color="#ce7b18",linewidth=3,label="Largeur moyenne")
    ylims!(a,0,maximum(data[6:7,:])*1.15)
    axislegend(a;position=:lt,framevisible=false)
    b = Axis(fig[2,2],xlabel=xname,ylabel=cfg["label"])
    stairs!(b,ages,data[9,:],step=:post,linewidth=3,color="#7b3b22")
    ylims!(b,0,max(1,maximum(data[9,:]))*1.1)
    Label(fig[3,1:2],"Largeur sur 6 vues à 60°   ·   Comptage des organes visibles dans la maquette   ·   Graine $(cfg["seed"])",
          halign=:left,fontsize=15,color="#425751")
    save(joinpath(mkpath(joinpath(dir,"figures")),"growth.png"),fig)
    for i in 1:n
        isfile(joinpath(WORK,frame(name,i)*".png")) || error("Missing frame $i")
    end
    pattern = joinpath(WORK,name*"_%03d.png")
    total = n+15
    mktempdir() do folder
        tmp = joinpath(folder,"movie.mp4")
        run(`$(ffmpeg()) -v error -nostdin -framerate 12 -start_number 1 -i $pattern
             -vf tpad=stop_mode=clone:stop=15 -frames:v $total -c:v libx264 -threads 4 -crf 14
             -pix_fmt yuv420p -movflags +faststart $tmp`)
        check = readchomp(`$(ffprobe()) -v error -count_frames -select_streams v:0 -show_entries stream=nb_read_frames -of csv=p=0 $tmp`)
        parse(Int,check)==total || error("Wrong duration")
        mv(tmp,joinpath(dir,"croissance.mp4");force=true)
    end
    println("Validated $total frames for ",name)
end

if MODE == "finish"
    foreach(finish_series ∘ specification, ARGS[2:end])
end
