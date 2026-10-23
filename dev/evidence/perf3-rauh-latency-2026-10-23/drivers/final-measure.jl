"""Narrow final candidate: identical 0:.25:2 preparation and timed2→2.25 call.

The whole preparation is fresh for every sample. Full canonical state, every
private field digest, source/parameters, PSE step and complete architecture RNG
match the original measurements at2.0 and2.25. No geometry or GL is loaded.
"""
module RauhTargetLatency
using AMAPSim, LinearAlgebra, TOML, SHA
const R = Main.RauhLatency
const G, O, D = R.G, R.O, R.D
const HORIZONS = [2.0,2.25]
sha(path)=bytes2hex(sha256(read(path)))

Base.@noinline function prepare(report)
    R.check_budget(report,"fresh target preparation")
    session=Base.invokelatest(R.fresh)
    # Match the original warm trajectory's GC and advancement boundaries.
    GC.gc(true)
    for h in R.GRID
        h == 0 && continue
        h > 2.0 && break
        Base.invokelatest(R.advance,session,h)
        session.live_horizon=h
        println("RAUH_TARGET_PREPARATION horizon=",h," elapsed=",(time_ns()-report["boot_ns"])/1e9)
        flush(stdout)
    end
    return session
end

Base.@noinline function sample!(report,output,historical,frozen,references,iteration)
    R.check_budget(report,"fresh target preparation")
    preparation=@timed Base.invokelatest(prepare,report)
    session=preparation.value
    try
        session.live_horizon == 2.0 || error("target preparation did not stop at2.0")
        before=Base.invokelatest(R.strict_record,session,historical,frozen,references[2.0])
        println("RAUH_TARGET_BEFORE_CHECKED iteration=",iteration," elapsed=",(time_ns()-report["boot_ns"])/1e9)
        flush(stdout)
        R.check_budget(report,"target transition")
        # Same two invokelatest boundaries as the original full-grid driver.
        measured=@timed Base.invokelatest(R.advance,session,2.25)
        session.live_horizon=2.25
        after=Base.invokelatest(R.strict_record,session,historical,frozen,references[2.25])
        timing=R.metric(measured)
        if iteration > 0
            timing["compile_seconds"] == timing["recompile_seconds"] == 0 || error("target warm sample compiled")
        end
        row=Dict{String,Any}("iteration"=>iteration,"from_horizon"=>2.0,"horizon"=>2.25,
            "sample_kind"=>iteration == 0 ? "first_target_priming" : "warm_fresh_target",
            "timing"=>timing,"preparation"=>R.metric(preparation),
            "exact_state_before"=>before,"exact_state_after"=>after,"status"=>"exact_match")
        push!(report[iteration == 0 ? "priming_steps" : "warm_steps"],row)
        R.checkpoint(report,output)
        println("RAUH_TARGET_SAMPLE label=",report["label"]," iteration=",iteration,
            " exact=true seconds=",timing["seconds"]," bytes=",timing["allocated_bytes"],
            " elapsed=",(time_ns()-report["boot_ns"])/1e9);flush(stdout)
    finally
        G.close!(session)
    end
end

Base.@noinline function run(;output_dir,label,baseline,hard_seconds,boot_ns,loading,inclusion)
    mkpath(output_dir)
    output=joinpath(output_dir,"measurements.toml")
    original=TOML.parsefile(baseline)
    full_original = length(original["priming_steps"]) == 13 && length(original["warm_steps"]) == 65
    stopped = original["status"] == "failed" && get(original,"error","") == "soft budget before profile preparation"
    full_original && (original["status"] == "passed" || stopped) || error("original complete measurement block unavailable")
    references=Dict(Float64(row["horizon"])=>row["exact_state"] for row in original["priming_steps"])
    history=TOML.parsefile(R.HISTORICAL)
    history["status"] == "passed_complete_pipeline" || error("historical full O2 pilot incomplete")
    historical=Dict{Float64,Any}()
    for row in history["frames"]
        row["profile"] == "rauh" || continue
        entry=row["exact_live_state"]
        h=Float64(entry["horizon"])
        haskey(historical,h) && historical[h] != entry && error("historical repetitions differ")
        historical[h]=entry
    end
    metadata=TOML.parsefile(R.FROZEN_METADATA)
    frozen=Dict(Float64(row["horizon"])=>row for row in metadata["snapshots"] if row["profile"] == "rauh")
    guard=D.source_paths(joinpath(@__DIR__,"final-measure.jl"))
    append!(guard,[joinpath(@__DIR__,"final-driver.jl"),joinpath(@__DIR__,"measure.jl"),
        joinpath(pkgdir(AMAPSim),"examples","interactive_growth","pipeline-oracle.jl"),
        baseline,R.HISTORICAL,R.FROZEN_METADATA])
    guard=sort!(unique(guard))
    source=Dict(path=>sha(path) for path in guard)
    report=Dict{String,Any}("schema_version"=>2,"kind"=>"rauh_narrow_target_latency",
        "status"=>"running","label"=>label,"boot_ns"=>boot_ns,"hard_seconds"=>hard_seconds,
        "profile"=>"rauh","seed"=>1,"grid"=>HORIZONS,"preparation_grid"=>collect(0.0:0.25:2.0),
        "warm_trajectories"=>5,"project"=>Base.active_project(),
        "amapsim_source"=>pathof(AMAPSim),"pse_source"=>pathof(R.PSE),
        "mtg_source"=>pathof(R.MTG),"plantgeom_source"=>pathof(R.PlantGeom),
        "julia_version"=>string(VERSION),"threads"=>Threads.nthreads(),"blas_threads"=>BLAS.get_num_threads(),
        "compile_enabled"=>Base.JLOptions().compile_enabled,"opt_level"=>Base.JLOptions().opt_level,
        "inline_enabled"=>Base.JLOptions().can_inline,"package_load"=>loading,"harness_include"=>inclusion,
        "baseline_report"=>baseline,"baseline_report_sha256"=>sha(baseline),
        "historical_report_sha256"=>sha(R.HISTORICAL),"frozen_metadata_sha256"=>sha(R.FROZEN_METADATA),
        "source_sha256_before"=>source,"priming_steps"=>Any[],"warm_steps"=>Any[],
        "timer_scope"=>"Same Base.invokelatest advance_to!(live simulation,2.25) boundaries as original; fresh incremental0:.25:2 preparation outside timer",
        "check_scope"=>"Full source/parameter/canonical private runtime/full architecture RNG/PSE step at2.0 and2.25 against original measurements and historical O2 pilot",
        "qualification_scope"=>"Rauh h2→2.25 only; no final13-horizon, geometry, rendering or Merisier performance claim",
        "untimed_scope"=>["fresh preparation","explicit full GC after initialization as in original warm trajectory","full state checks","source guards","report IO"])
    R.checkpoint(report,output)
    try
        for iteration in 0:5
            Base.invokelatest(sample!,report,output,historical,frozen,references,iteration)
        end
        report["source_sha256_after"]=Dict(path=>sha(path) for path in guard)
        report["source_files_unchanged"]=source == report["source_sha256_after"]
        report["source_files_unchanged"] || error("final candidate source/input changed during measurements")
        report["status"]="passed"
    catch err
        report["status"]="failed";report["error"]=sprint(showerror,err);rethrow()
    finally
        report["elapsed_seconds_including_startup"]=(time_ns()-boot_ns)/1e9
        R.checkpoint(report,output)
    end
    println("RAUH_TARGET_COMPLETE label=",label," samples=",length(report["warm_steps"]),
        " elapsed=",report["elapsed_seconds_including_startup"]);flush(stdout)
    return report
end
end
