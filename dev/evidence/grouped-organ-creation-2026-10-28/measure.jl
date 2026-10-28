module OrganRegistryBenchmark
using AMAPSim, PlantSimEngine, MultiScaleTreeGraph, TOML
include(joinpath(pkgdir(AMAPSim),"benchmark/architecture_allocation_profile.jl"))
const A=ArchitectureAllocationProfile
const L=A.L
const OUT=ENV["AMAPSIM_GROUPED_BENCHMARK_OUTPUT"]
mkpath(OUT)
@assert Sys.isapple() "CPU clock conversion in this driver follows the macOS protocol."
const CONTROLS=TOML.parsefile(joinpath(pkgdir(AMAPSim),"dev/evidence/status-assembly-2026-10-27/control-fingerprints.toml"))
const EXPECTED=Dict{Symbol,Any}()
function check(profile,state;continuation=false)
    fp=A.fingerprints(state)
    @assert L._toml(fp)==CONTROLS[continuation ? "continuation" : "main"][string(profile)] "Full state/queue/RNG changed"
    continuation || (EXPECTED[profile]=fp)
    fp
end
function run(label;repetitions=3)
    rows=Any[]
    report=Dict{String,Any}("label"=>label,"julia"=>string(VERSION),"project"=>Base.active_project(),"paths"=>Dict("amap"=>pkgdir(AMAPSim),"pse"=>pkgdir(PlantSimEngine),"mtg"=>pkgdir(MultiScaleTreeGraph)),"rows"=>rows,"complete"=>false)
    save()=open(joinpath(OUT,label*"-measurements.toml"),"w") do io;TOML.print(io,L._toml(report);sorted=true);end
    for (profile,stage) in ((:merisier,6.0),(:rauh,8.0))
        for iteration in 0:repetitions
            state=A.fresh(profile);GC.gc()
            start_cpu=ccall(:clock,Culong,())
            t=@timed Base.invokelatest(A.B.grow!,state,stage)
            cpu=Float64(ccall(:clock,Culong,())-start_cpu)/1_000_000
            fp=check(profile,state)
            row=Dict{String,Any}("profile"=>string(profile),"stage"=>stage,"iteration"=>iteration,"cpu_seconds"=>cpu,"growth"=>L.metric(t),"fingerprint"=>fp,"state_queue_rng_equal"=>true)
            push!(rows,row);save()
            if iteration==0
                Base.invokelatest(A.B.grow!,state,0.25)
                row["continuation_fingerprint"]=check(profile,state;continuation=true)
                row["continuation_equal"]=true;save()
            end
        end
    end
    report["complete"]=true;save()
    [(profile=p,cpu=[r["cpu_seconds"] for r in rows if r["profile"]==p],wall=[r["growth"]["seconds"] for r in rows if r["profile"]==p]) for p in ("merisier","rauh")]
end
end
