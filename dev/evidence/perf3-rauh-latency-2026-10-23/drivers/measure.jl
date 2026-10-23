"""Headless incremental Rauh allocation pilot. No child process is launched here.

Uninstrumented timings cover advance_to! only. Setup, full state/RNG checks,
explicit GC, profiling and report I/O are outside those timers. Fresh seed-1
trajectories reproduce the interactive 0:.25:3 grid, without observing geometry.
"""
module RauhLatency
using AMAPSim, LinearAlgebra, TOML, SHA, Profile
import PlantSimEngine as PSE
import MultiScaleTreeGraph as MTG
import PlantGeom
include(joinpath(pkgdir(AMAPSim),"examples","interactive_growth","pipeline-oracle.jl"))
const O = PipelineOracle
const D = O.Diagnostics
const G = D.Growth
const GRID = collect(0.0:0.25:3.0)
const HISTORICAL = "/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-pipeline-2026-10-23-1200s/full2/pipeline.toml"
const FROZEN_METADATA = "/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-geometry-2026-10-22/inputs/frozen-inputs.bin.toml"
metric(t) = Dict{String,Any}("seconds"=>t.time,"compile_seconds"=>t.compile_time,
    "recompile_seconds"=>t.recompile_time,"allocated_bytes"=>t.bytes,
    "allocation_count"=>Base.gc_alloc_count(t.gcstats),"gc_seconds"=>t.gctime)
sha(path) = bytes2hex(sha256(read(path)))
function checkpoint(report, output)
    temporary = output*".partial"
    open(temporary,"w") do io; TOML.print(io,report;sorted=true); end
    mv(temporary,output;force=true)
end
Base.@noinline function check_budget(report, phase)
    (time_ns()-report["boot_ns"])/1e9 < report["hard_seconds"]-8 || error("soft budget before "*phase)
end
Base.@noinline function fresh()
    G.GrowthSession(:rauh;seed=1,max_horizon=3.0,step=0.25,frame_capacity=1,metric_capacity=1)
end
Base.@noinline advance(session, target) = Base.invokelatest(AMAPSim.advance_to!,session.simulation,target)
Base.@noinline function state(session)
    scientific = O.scientific_record(session)
    runtime = O.runtime_record(session)
    Dict{String,Any}("horizon"=>session.live_horizon,
        "source_parameters_rng_step_sha256"=>D.digest(scientific),
        "frozen_source_attributes_sha256"=>O.digest(scientific.attributes),
        "parameter_sha256"=>O.digest(scientific.parameters),
        "canonical_runtime_sha256"=>runtime.sha256,
        "canonical_runtime_fields"=>runtime.field_sha256,
        "simulation_step"=>scientific.simulation_step,
        "architecture_rng_serialized_hex"=>scientific.architecture_rng.serialized_hex,
        "architecture_rng_sha256"=>scientific.architecture_rng.sha256,
        "node_count"=>length(MTG.traverse(session.topology.scene,identity)))
end
Base.@noinline function strict_record(session, historical, frozen, reference=nothing)
    observed = state(session)
    h = session.live_horizon
    expected = historical[h]
    for key in ("source_parameters_rng_step_sha256","frozen_source_attributes_sha256",
        "canonical_runtime_sha256","simulation_step","architecture_rng_serialized_hex",
        "architecture_rng_sha256")
        observed[key] == expected[key] || error("historical exact pipeline mismatch h=$h key=$key")
    end
    observed["architecture_rng_serialized_hex"] == frozen[h]["architecture_rng_serialized_hex"] ||
        error("frozen RNG mismatch h=$h")
    reference === nothing || observed == reference || error("complete before/after checkpoint mismatch h=$h")
    return observed
end
Base.@noinline function trajectory!(report, output, historical, frozen, references, iteration)
    check_budget(report,"trajectory setup")
    setup = @timed Base.invokelatest(fresh)
    session = setup.value
    GC.gc(true)
    rows = Any[]
    try
        for h in GRID
            check_budget(report,"incremental step")
            measured = h == 0.0 ? nothing : @timed Base.invokelatest(advance,session,h)
            session.live_horizon=h
            checked = iteration == 0 || h in (2.0,2.25,2.5)
            record = checked ? Base.invokelatest(strict_record,session,historical,frozen,get(references,h,nothing)) : nothing
            checked && get!(references,h,record)
            timing = measured === nothing ? Dict{String,Any}("seconds"=>0.0,"compile_seconds"=>0.0,
                "recompile_seconds"=>0.0,"allocated_bytes"=>0,"allocation_count"=>0,"gc_seconds"=>0.0) : metric(measured)
            if iteration > 0 && h > 0
                timing["compile_seconds"] == 0 && timing["recompile_seconds"] == 0 ||
                    error("retained warm incremental step compiled h=$h")
            end
            row=Dict{String,Any}("horizon"=>h,"iteration"=>iteration,"timing"=>timing,
                "exact_state_checked"=>checked,"status"=>checked ? "exact_match" : "timed_only")
            checked && (row["exact_state"]=record)
            push!(rows,row)
            push!(report[iteration == 0 ? "priming_steps" : "warm_steps"],last(rows))
            checkpoint(report,output)
        end
    finally
        G.close!(session)
    end
    push!(report["trajectory_setups"],Dict("iteration"=>iteration,"timing"=>metric(setup)))
    println("RAUH_LATENCY_TRAJECTORY label=",report["label"]," iteration=",iteration,
        " checkpoints=",length(rows)," elapsed=",(time_ns()-report["boot_ns"])/1e9);flush(stdout)
end
Base.@noinline function prepared_transition(report)
    check_budget(report,"profile preparation")
    session=fresh()
    for h in GRID
        h == 0 && continue
        h > 2.0 && break
        advance(session,h)
        session.live_horizon=h
    end
    return session
end
Base.@noinline function profile_transition!(report,output_dir,historical,frozen,references)
    # CPU diagnostics already completed in the original child. Reserve the
    # remaining budget for allocation sampling of this candidate.
    cpu_repetitions_requested = report["label"] == "after" ? 0 : 3
    if cpu_repetitions_requested > 0
        Profile.init(n=2_000_000,delay=0.001)
        Profile.clear()
    end
    cpu=Any[]
    for iteration in 1:cpu_repetitions_requested
        session=prepared_transition(report)
        try
            GC.gc(true)
            measured=@timed Profile.@profile Base.invokelatest(advance,session,2.25)
            session.live_horizon=2.25
            record=strict_record(session,historical,frozen,references[2.25])
            push!(cpu,Dict("iteration"=>iteration,"timing_with_sampler"=>metric(measured),
                "exact_state"=>record))
        finally; G.close!(session); end
    end
    for format in (cpu_repetitions_requested > 0 ? (:flat,:tree) : ())
        open(joinpath(output_dir,"cpu-$(format).txt"),"w") do io
            Profile.print(IOContext(io,:displaysize=>(10000,240));format,sortedby=:count,mincount=1,C=false)
        end
    end
    session=prepared_transition(report)
    allocation_rate=0.002
    try
        GC.gc(true)
        Profile.Allocs.clear()
        measured=@timed Profile.Allocs.@profile sample_rate=allocation_rate Base.invokelatest(advance,session,2.25)
        session.live_horizon=2.25
        exact=strict_record(session,historical,frozen,references[2.25])
        allocations=Profile.Allocs.fetch().allocs
        by_frame=Dict{String,Tuple{Int,Int}}()
        by_type=Dict{String,Tuple{Int,Int}}()
        quote_csv(x)="\""*replace(string(x),"\""=>"\"\"")*"\""
        open(joinpath(output_dir,"allocation-samples.csv"),"w") do io
            println(io,"size_bytes,type,selected_source_frame,stack")
            for a in allocations
                selected=filter(f->occursin("/src/",string(f.file)) && any(p->occursin(p,string(f.file)),
                    ("AMAPSim","PlantSimEngine","MultiScaleTreeGraph","PlantGeom")),a.stacktrace)
                frame=isempty(selected) ? "outside_selected_package_sources" : string(first(selected).func," @ ",first(selected).file,":",first(selected).line)
                typename=string(a.type)
                for (table,label) in ((by_frame,frame),(by_type,typename))
                    n,b=get(table,label,(0,0));table[label]=(n+1,b+a.size)
                end
                stack=join((string(f.func," @ ",f.file,":",f.line) for f in a.stacktrace)," | ")
                println(io,join((string(a.size),quote_csv(typename),quote_csv(frame),quote_csv(stack)),","))
            end
        end
        rows(table)=[Dict("label"=>label,"sampled_allocations"=>n,"sampled_bytes"=>b)
            for (label,(n,b)) in sort!(collect(table);by=x->last(x)[2],rev=true)]
        report["profiles"]=Dict("cpu_repetitions"=>cpu,
            "cpu_repetitions_requested"=>cpu_repetitions_requested,"cpu_delay_seconds"=>0.001,
            "allocation_sample_rate"=>allocation_rate,"allocation_sample_count"=>length(allocations),
            "allocation_sampled_bytes"=>sum(a.size for a in allocations;init=0),
            "allocation_timing_with_sampler"=>metric(measured),"allocation_exact_state"=>exact,
            "allocation_frames_top20"=>first(rows(by_frame),min(20,length(by_frame))),
            "allocation_types_top20"=>first(rows(by_type),min(20,length(by_type))),
            "sample_scope"=>"Only h2→2.25; setup and correctness checks excluded; sampled bytes are observed samples, not exact byte attribution")
    finally
        Profile.Allocs.clear();Profile.clear();G.close!(session)
    end
end
Base.@noinline function run(;output_dir,label,baseline="",hard_seconds=210,boot_ns,loading,inclusion)
    mkpath(output_dir)
    output=joinpath(output_dir,"measurements.toml")
    historical_all=TOML.parsefile(HISTORICAL)
    historical_all["status"]=="passed_complete_pipeline" || error("historical full pipeline incomplete")
    historical=Dict{Float64,Any}()
    for row in historical_all["frames"]
        row["profile"] == "rauh" || continue
        entry=row["exact_live_state"]
        h=Float64(entry["horizon"])
        if haskey(historical,h)
            historical[h] == entry || error("historical repetitions differ h=$h")
        else; historical[h]=entry; end
    end
    metadata=TOML.parsefile(FROZEN_METADATA)
    frozen=Dict(Float64(row["horizon"])=>row for row in metadata["snapshots"] if row["profile"]=="rauh")
    sort!(collect(keys(historical)))==GRID==sort!(collect(keys(frozen))) || error("reference checkpoint grid differs")
    references=Dict{Float64,Any}()
    if !isempty(baseline)
        before=TOML.parsefile(baseline)
        # Preserve the failed report: only its complete uninstrumented block is
        # reused. External termination and unchanged-source guards are audited
        # independently; no successful profiling status is synthesized.
        completed_measurements = length(before["priming_steps"]) == 13 &&
            length(before["warm_steps"]) == 65
        known_trailing_stop = before["status"] == "failed" &&
            get(before,"error","") == "soft budget before profile preparation"
        completed_measurements && (before["status"] == "passed" || known_trailing_stop) ||
            error("before measurements incomplete")
        for row in before["priming_steps"]; references[Float64(row["horizon"])]=row["exact_state"]; end
    end
    guarded=D.source_paths(joinpath(@__DIR__,"measure.jl"))
    append!(guarded,[joinpath(@__DIR__,"driver.jl"),joinpath(pkgdir(AMAPSim),"examples","interactive_growth","pipeline-oracle.jl"),HISTORICAL,FROZEN_METADATA])
    guarded=sort!(unique(guarded))
    before_sha=Dict(path=>sha(path) for path in guarded)
    report=Dict{String,Any}("schema_version"=>1,"status"=>"running","label"=>label,
        "boot_ns"=>boot_ns,"hard_seconds"=>hard_seconds,"profile"=>"rauh","seed"=>1,
        "grid"=>GRID,"warm_trajectories"=>5,"warm_exact_state_horizons"=>[2.0,2.25,2.5],"project"=>Base.active_project(),
        "amapsim_source"=>pathof(AMAPSim),"pse_source"=>pathof(PSE),"mtg_source"=>pathof(MTG),
        "plantgeom_source"=>pathof(PlantGeom),"julia_version"=>string(VERSION),
        "threads"=>Threads.nthreads(),"blas_threads"=>BLAS.get_num_threads(),
        "compile_enabled"=>Base.JLOptions().compile_enabled,"opt_level"=>Base.JLOptions().opt_level,
        "inline_enabled"=>Base.JLOptions().can_inline,"package_load"=>loading,"harness_include"=>inclusion,
        "source_sha256_before"=>before_sha,"baseline_report"=>baseline,
        "priming_steps"=>Any[],"warm_steps"=>Any[],"trajectory_setups"=>Any[],
        "historical_report_sha256"=>sha(HISTORICAL),"frozen_metadata_sha256"=>sha(FROZEN_METADATA),
        "timer_scope"=>"Base.invokelatest advance_to!(live simulation,target) only; no geometry or GL",
        "check_scope"=>"all source attributes, parameters, canonical private runtime fields, full serialized RNG and PSE step; historical complete O2 pilot at every checkpoint, plus original/candidate exact fields",
        "untimed_scope"=>["setup","explicit GC before fresh trajectory","diagnostics","profiling","checkpoint IO"])
    checkpoint(report,output)
    try
        for iteration in 0:5
            Base.invokelatest(trajectory!,report,output,historical,frozen,references,iteration)
        end
        Base.invokelatest(profile_transition!,report,output_dir,historical,frozen,references)
        report["source_sha256_after"]=Dict(path=>sha(path) for path in guarded)
        report["source_files_unchanged"]=before_sha==report["source_sha256_after"]
        report["source_files_unchanged"] || error("measured sources or inputs changed during run")
        report["status"]="passed"
    catch err
        report["status"]="failed";report["error"]=sprint(showerror,err);rethrow()
    finally
        report["elapsed_seconds_including_startup"]=(time_ns()-boot_ns)/1e9
        checkpoint(report,output)
    end
    println("RAUH_LATENCY_COMPLETE label=",label," checkpoints=",length(report["priming_steps"])+length(report["warm_steps"]),
        " elapsed=",report["elapsed_seconds_including_startup"]);flush(stdout)
    return report
end
end
