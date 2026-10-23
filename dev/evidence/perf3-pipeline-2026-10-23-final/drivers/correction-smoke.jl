using AMAPSim, TOML
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/pipeline-oracle.jl")
const O=PipelineOracle
const E=O.Diagnostics.Growth
const OUT=joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"correction-smoke.toml")
report=Dict{String,Any}("status"=>"running","histories"=>Dict{String,Any}[],"observer_equivalence"=>Dict{String,Any}[])
function checkpoint()
    open(OUT,"w") do io; TOML.print(io,report;sorted=true); end
end
Base.@noinline function append_probe!(frames,refs,i,capacity)
    vertices=Float64[i];owners=Int[i]
    f=E.GrowthFrame(:rauh,i/4,1,vertices,owners,1,Dict{String,Any}())
    push!(refs,(vertices=WeakRef(vertices),owners=WeakRef(owners)))
    @assert E.bounded_push!(frames,f,capacity) === f
    return nothing
end
Base.@noinline function history_probe(capacity)
    frames=E.GrowthFrame[];refs=Any[]
    for i in 0:12; append_probe!(frames,refs,i,capacity); end
    @assert [f.horizon for f in frames]==collect(max(0,13-capacity):12)./4
    return frames,refs
end
Base.@noinline function observe_history(frames,refs,capacity)
    GC.gc(true);yield();GC.gc(true)
    retained=[i-1 for (i,r) in enumerate(refs) if r.vertices.value!==nothing || r.owners.value!==nothing]
    @assert retained==collect(max(0,13-capacity):12)
    return Dict("capacity"=>capacity,"length"=>length(frames),"retained_indices"=>retained,"exact_order_and_identity"=>true)
end
for capacity in (1,2,4,16)
    frames,refs=Base.invokelatest(history_probe,capacity)
    push!(report["histories"],Base.invokelatest(observe_history,frames,refs,capacity));checkpoint()
end
for profile in (:rauh,:merisier)
    c=E.GrowthSession(profile;seed=1,max_horizon=0.5,step=0.25,frame_capacity=2,metric_capacity=3)
    try
        for horizon in (0.0,0.5)
            if horizon>0; AMAPSim.advance_to!(c.simulation,horizon);c.live_horizon=horizon; end
            before=O.runtime_record(c)
            old=@timed O.Diagnostics.live_record(c)
            current=@timed O.scientific_record(c)
            expected=(attributes=old.value.attributes,parameters=old.value.parameters,
                architecture_rng=old.value.architecture_rng,simulation_step=old.value.simulation_step)
            @assert isequal(current.value,expected)
            @assert isequal(before,O.runtime_record(c))
            push!(report["observer_equivalence"],Dict("profile"=>string(profile),"horizon"=>horizon,
                "exact_source_parameters_rng_step_projection"=>true,"full_canonical_runtime_unchanged"=>true,
                "old_observation_seconds"=>old.time,"new_observation_seconds"=>current.time))
            checkpoint()
        end
    finally
        E.close!(c)
    end
end
report["status"]="passed_correction_smoke";checkpoint()
println("CORRECTION_SMOKE_COMPLETE")
