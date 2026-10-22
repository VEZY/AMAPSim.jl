const STARTED = time_ns()
using TOML, GLMakie
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/viewer.jl")
const V = AMAPSimGrowthViewer
function probe()
    before = length(GLMakie.ALL_SCREENS)
    v = Base.invokelatest(V.create_viewer; profile=:rauh, visible=false,
        start_renderloop=false, worker=false, max_horizon=0.25)
    made = length(GLMakie.ALL_SCREENS)
    Base.invokelatest(V.close!, v)
    closed = length(GLMakie.ALL_SCREENS)
    closed_open = isopen(v.screen)
    Base.invokelatest(GLMakie.destroy!, v.screen)
    destroyed = length(GLMakie.ALL_SCREENS)
    @assert before == 0 && made == 1 && closed == 1 && !closed_open && destroyed == before
    result=Dict("status"=>"confirmed_retained_screen", "before"=>before,
        "after_creation"=>made,"after_existing_close"=>closed,
        "open_after_close"=>closed_open,"after_destroy"=>destroyed,
        "glmakie_source"=>pathof(GLMakie),"glmakie_version"=>string(Base.pkgversion(GLMakie)),
        "thread_id"=>Threads.threadid(),"seconds"=>(time_ns()-STARTED)/1e9)
    open(joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"baseline-close.toml"),"w") do io
        TOML.print(io,result;sorted=true)
    end
    println("BASELINE_CLOSE_CONFIRMED ",result)
end
probe()
