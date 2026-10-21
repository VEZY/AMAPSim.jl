"""Opt-in sampled diagnostics; separate from uninstrumented PERF-1 timings."""
module AMAPSimPerf1Profile
using AMAPSim, Profile, TOML

Base.@noinline function prepared(parameters, seed)
    topology = AMAPSim.build_initial_topology(parameters;stage=0)
    model = AMAPSim.build_model(topology;development_increment=0.0,parameters,seed)
    return (;topology,model)
end

Base.@noinline advance_model(model, stage) = Base.invokelatest(AMAPSim.advance_to!,model,stage;outputs=:none)

function finish(state, parameters, simulation, stage, seed)
    state.topology.plant[:Stage] = stage
    return AMAPSim.GeneratedPlant(parameters,state.topology,state.model,simulation,stage,UInt64(seed))
end

function profile_case(path;profile,stage=2,seed=1,signature,output_dir)
    mkpath(output_dir)
    parameters = AMAPSim.read_parameters(path)
    # Same concrete production call, warmed before enabling either sampler.
    state = prepared(parameters,seed)
    simulation = advance_model(state.model,stage)
    baseline = signature(finish(state,parameters,simulation,stage,seed))
    Profile.init(n=2_000_000,delay=0.001)
    Profile.clear()
    cpu_runs = Dict{String,Any}[]
    for iteration in 1:3
        state = prepared(parameters,seed)
        GC.gc()
        measured = @timed Profile.@profile advance_model(state.model,stage)
        signature(finish(state,parameters,measured.value,stage,seed)) == baseline || error("CPU-profile state changed")
        push!(cpu_runs,Dict("iteration"=>iteration,"seconds_with_sampler"=>measured.time,
            "compile_seconds"=>measured.compile_time,"state_equal"=>true))
    end
    for format in (:flat,:tree)
        open(joinpath(output_dir,"cpu-$(format).txt"),"w") do io
            Profile.print(IOContext(io,:displaysize=>(10000,240));format,sortedby=:count,mincount=1,C=false)
        end
    end
    # Allocation sampling is uniform by allocation, not by byte. These are
    # observed samples, never an exact disjoint accounting of allocated bytes.
    state = prepared(parameters,seed)
    GC.gc()
    Profile.Allocs.clear()
    allocation_sample_rate = 0.001
    measured = @timed Profile.Allocs.@profile sample_rate=allocation_sample_rate advance_model(state.model,stage)
    signature(finish(state,parameters,measured.value,stage,seed)) == baseline || error("Allocation-profile state changed")
    allocations = Profile.Allocs.fetch().allocs
    by_frame = Dict{String,Tuple{Int,Int}}()
    by_type = Dict{String,Tuple{Int,Int}}()
    for allocation in allocations
        frames = filter(frame -> occursin("/src/",string(frame.file)) &&
            (occursin("AMAPSim",string(frame.file)) || occursin("PlantSimEngine",string(frame.file)) ||
             occursin("MultiScaleTreeGraph",string(frame.file)) || occursin("PlantGeom",string(frame.file))),allocation.stacktrace)
        frame = isempty(frames) ? "outside_selected_package_sources" : string(first(frames).func," @ ",first(frames).file,":",first(frames).line)
        count,bytes = get(by_frame,frame,(0,0));by_frame[frame] = (count+1,bytes+allocation.size)
        label = first(string(allocation.type),min(length(string(allocation.type)),240))
        count,bytes = get(by_type,label,(0,0));by_type[label] = (count+1,bytes+allocation.size)
    end
    rows(table) = [Dict("label"=>label,"sampled_allocations"=>count,"sampled_bytes"=>bytes)
        for (label,(count,bytes)) in sort!(collect(table);by=item->last(item)[2],rev=true)]
    report = Dict("schema_version"=>1,"kind"=>"sampled_production_simulation_profile",
        "profile"=>profile,"stage"=>stage,"seed"=>seed,"cpu_delay_seconds"=>0.001,
        "cpu_repetitions"=>cpu_runs,"state_sha256"=>baseline.sha256,"state_counts"=>baseline.counts,
        "allocation_sample_rate"=>allocation_sample_rate,"allocation_sample_count"=>length(allocations),
        "allocation_sampled_bytes"=>sum(allocation.size for allocation in allocations;init=0),
        "allocation_profile_seconds"=>measured.time,"allocation_profile_compile_seconds"=>measured.compile_time,
        "allocation_state_equal"=>true,"allocation_frames"=>rows(by_frame),"allocation_types"=>rows(by_type),
        "limitation"=>"CPU inclusive stack counts overlap; sampled allocation sizes are observed samples, not exact totals. Profiler timings are excluded from baseline. A dynamic call barrier avoids recompiling a large inlined runner in the profiler.")
    open(joinpath(output_dir,"profile.toml"),"w") do io;TOML.print(io,report;sorted=true);end
    Profile.Allocs.clear()
    Profile.clear()
    return report
end
end
