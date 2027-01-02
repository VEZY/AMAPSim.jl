# Optional presentation step, independent of both AMAPSim and the renderer.
using FFMPEG_jll
include("growth.jl")

function encode_sequence(name; frames=get(ENV, "DESTDIR",
        get(ENV, "PROFILE_MESH_DIR", joinpath(pwd(),"profile-meshes"))),
        output=joinpath(frames,"$name.mp4"))
    n = length(schedule(name))
    # A juvenile cacao leaf intersects the studio floor in the first poses.
    start = name === :cacao ? 5 : 1
    for i in start:n
        path = joinpath(frames,frame(name,i)*".png")
        isfile(path) || error("Missing frame $path")
    end
    pattern = joinpath(frames,"$(name)_%03d.png")
    total = n + 18
    filter = "trim=end_frame=$(n-start+1),tpad=stop_mode=clone:stop=$(18+start-1)"
    mktempdir() do dir
        tmp = joinpath(dir,"sequence.mp4")
        run(`$(ffmpeg()) -loglevel error -nostdin -framerate 12 -start_number $start -i $pattern
             -vf $filter -frames:v $total -c:v libx264 -threads 4 -crf 15 -pix_fmt yuv420p -movflags +faststart $tmp`)
        count = readchomp(`$(ffprobe()) -v error -select_streams v:0 -show_entries stream=nb_frames -of csv=p=0 $tmp`)
        parse(Int,count) == total || error("Expected $total frames, found $count")
        mv(tmp,output; force=true)
    end
    println(output)
    return start:n
end

if abspath(PROGRAM_FILE) == @__FILE__
    foreach(encode_sequence, isempty(ARGS) ? [:maize] : Symbol.(ARGS))
end
