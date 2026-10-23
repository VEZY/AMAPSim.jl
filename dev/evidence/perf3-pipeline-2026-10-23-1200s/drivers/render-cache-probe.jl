const STARTED=time_ns()
using TOML
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/viewer.jl")
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/pipeline-controls.jl")
const V=AMAPSimGrowthViewer
const E=V.Engine
const GL=V.GLMakie
const GB=V.GB
Base.@noinline function publish_groups!(v,refs)
    for i in 0:12
        x=Float32(i<5 ? 1 : i<9 ? 2 : 3)
        vertices=GB.Point3f[GB.Point3f(x,0,0),GB.Point3f(x+1,0,0),GB.Point3f(x,1,0)]
        f=E.GrowthFrame(:rauh,i/4,v.controller.generation,GB.Mesh(vertices,GB.GLTriangleFace[GB.GLTriangleFace(1,2,3)]),Int[i],1,deepcopy(v.published_frame[].metrics))
        push!(refs,pipeline_frame_weakrefs(GB,f))
        E.bounded_push!(v.controller.frames,f,2)
        E.bounded_push!(v.controller.metrics,f.metrics,16)
        V.publish!(v,f);GL.colorbuffer(v.screen)
    end
    return nothing
end
Base.@noinline function inspect(v,refs)
    pipeline_control_gc()
    positions=v.plot[:positions][]
    shader=v.plot[:positions_transformed_f32c][]
    current=GB.coordinates(v.published_frame[].mesh)
    rows=[Dict("index"=>i-1,"vertices_retained"=>r.vertices.value!==nothing,"owners_retained"=>r.owners.value!==nothing,
        "is_plot_positions"=>r.vertices.value===positions,"is_shader_positions"=>r.vertices.value===shader,
        "equal_current_positions"=>r.vertices.value!==nothing && isequal(r.vertices.value,current)) for (i,r) in enumerate(refs)]
    return Dict("rows"=>rows,"plot_positions_equal_current"=>isequal(positions,current),"plot_shader_same_object"=>positions===shader)
end
Base.@noinline function reset_probe!(v)
    E.reset!(v.controller)
    f=E.capture!(v.controller);V.publish!(v,f);GL.colorbuffer(v.screen)
    return nothing
end
Base.@noinline function probe_scope(report)
    v=V.create_viewer(;profile=:rauh,visible=false,start_renderloop=false,worker=false,max_horizon=3.0,step=0.25,frame_capacity=2,metric_capacity=16)
    refs=Any[]
    try
        publish_groups!(v,refs)
        report["before_reset"]=inspect(v,refs)
        Base.invokelatest(reset_probe!,v)
        report["after_reset"]=inspect(v,refs)
    finally
        V.close!(v)
    end
    return nothing
end
report=Dict{String,Any}("status"=>"running","scope"=>"synthetic equal-coordinate frames through the real publisher/readback; no biological advancement")
Base.invokelatest(probe_scope,report)
a=report["before_reset"];b=report["after_reset"]
@assert [r["index"] for r in a["rows"] if r["vertices_retained"]]==[9,11,12]
@assert [r["index"] for r in a["rows"] if r["owners_retained"]]==[11,12]
@assert a["rows"][10]["is_plot_positions"] && a["rows"][10]["is_shader_positions"] && a["plot_positions_equal_current"]
@assert all(!r["vertices_retained"] && !r["owners_retained"] for r in b["rows"])
report["status"]="passed_bounded_render_cache"
report["elapsed_seconds_including_imports"]=(time_ns()-STARTED)/1e9
open(joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"render-cache-probe.toml"),"w") do io;TOML.print(io,report;sorted=true);end
println("RENDER_CACHE_PROBE passed seconds=",report["elapsed_seconds_including_imports"])
