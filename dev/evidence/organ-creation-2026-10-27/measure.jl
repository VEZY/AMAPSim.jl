using AMAPSim,PlantSimEngine,MultiScaleTreeGraph,Serialization,SHA,TOML
const ROOT=pkgdir(AMAPSim)
const OUT=get(ENV,"AMAPSIM_ORGAN_BENCHMARK_OUTPUT",mktempdir())
include(joinpath(ROOT,"benchmark/architecture_allocation_profile.jl"))
const A=ArchitectureAllocationProfile
const L=A.L
const ROWS=Dict{String,Any}("samples"=>Any[])
const EXPECTED=Dict{Symbol,Any}()
const CONTINUED=Dict{Symbol,Any}()
function counts(state)
    d=Dict("nodes"=>0,"axes"=>0,"simple_axes"=>0,"products"=>0)
    for n in MultiScaleTreeGraph.traverse(state.topology.scene,identity;type=typeof(state.topology.scene))
        d["nodes"]+=1
        if symbol(n)==:Axis
            d["axes"]+=1;get(node_attributes(n),:Nature,nothing)==2&&(d["simple_axes"]+=1)
        elseif symbol(n)==:Internode&&get(node_attributes(n),:RuntimeScaffold,false)!==true
            d["products"]+=1
        end
    end
    d["events"]=PlantSimEngine.model_status(state.model,state.topology.plant).processed_events
    d
end
function take_sample(profile,stage;arm,iteration)
    parsing=@timed AMAPSim.read_parameters(joinpath(ROOT,getproperty(L.INPUTS,profile)))
    initialization=@timed A.B.prepare(parsing.value)
    state=initialization.value
    GC.gc();t=@timed Base.invokelatest(A.B.grow!,state,stage)
    fp=A.fingerprints(state)
    expected=get!(EXPECTED,profile,fp);@assert fp==expected
    row=Dict{String,Any}("profile"=>string(profile),"stage"=>stage,"iteration"=>iteration,"arm"=>arm,"growth"=>L.metric(t),"parse"=>L.metric(parsing),"initialize"=>L.metric(initialization),"fingerprint"=>fp,"counts"=>counts(state),"state_queue_rng_equal"=>true)
    push!(ROWS["samples"],row)
    open(joinpath(OUT,arm*"-measurements.toml"),"w") do io;TOML.print(io,L._toml(ROWS);sorted=true);end
    if iteration==0
        A.B.grow!(state,0.25);continued=A.fingerprints(state)
        @assert continued==get!(CONTINUED,profile,continued)
        open(joinpath(OUT,arm*"-controls.jls"),"w") do io;serialize(io,(EXPECTED,CONTINUED));end
    end
    (profile=profile,iteration=iteration,seconds=t.time,compile=t.compile_time,bytes=t.bytes)
end
function load_controls(arm="baseline")
    refs,continuations=open(deserialize,joinpath(OUT,arm*"-controls.jls"))
    merge!(EXPECTED,refs);merge!(CONTINUED,continuations);nothing
end
function first_pass(arm)
    [take_sample(p,s;arm,iteration=0) for(p,s) in ((:merisier,6.0),(:rauh,8.0))]
end
function repeated(arm,iteration)
    [take_sample(p,s;arm,iteration) for(p,s) in ((:merisier,6.0),(:rauh,8.0))]
end
(pse=pkgdir(PlantSimEngine),mtg=pkgdir(MultiScaleTreeGraph),amap=ROOT,julia=string(VERSION),project=Base.active_project())
