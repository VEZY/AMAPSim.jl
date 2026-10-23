using TOML
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/engine.jl")
const E=AMAPSimInteractiveGrowth
Base.@noinline function history_append!(frames, refs, i)
    vertices=Float64[i]
    owners=Int[i]
    f=E.GrowthFrame(:rauh,i/4,1,vertices,owners,1,Dict{String,Any}())
    push!(refs,(vertices=WeakRef(vertices),owners=WeakRef(owners)))
    E.bounded_push!(frames,f,2)
    return nothing
end
Base.@noinline function history_build()
    frames=E.GrowthFrame[]
    refs=Any[]
    for i in 0:12
        history_append!(frames,refs,i)
    end
    return frames,refs
end
frames,refs=Base.invokelatest(history_build)
GC.gc(true);yield();GC.gc(true)
rows=[Dict("index"=>i-1,"vertices_retained"=>r.vertices.value!==nothing,"owners_retained"=>r.owners.value!==nothing) for (i,r) in enumerate(refs)]
report=Dict("scope"=>"pure GrowthFrame bounded history, no GL or biology","retained_indices"=>[r["index"] for r in rows if r["owners_retained"]],"length"=>length(frames),"rows"=>rows)
open(joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"history-probe.toml"),"w") do io
    TOML.print(io,report;sorted=true)
end
println("HISTORY_PROBE ",report["retained_indices"])
