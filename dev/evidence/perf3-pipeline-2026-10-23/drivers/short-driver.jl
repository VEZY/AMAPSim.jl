# Bounded O0 lifecycle/oracle diagnostic, not an optimized PERF-3 qualification.
const SHORT_BOOT = time_ns()
using AMAPSim, LinearAlgebra, TOML, SHA
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/validate_pipeline.jl")
const P = AMAPSimPipelineValidation
const M = P.M
const Viewer = P.Viewer
const Oracle = P.Oracle
const SHORT_OUTPUT = joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"short.toml")
const SHORT_CAP = parse(Int,ENV["AMAPSIM_RETRY_HARD_SECONDS"])

Base.@noinline function short_refs(v)
    return (screen=WeakRef(v.screen),controller=WeakRef(v.controller),scene=WeakRef(v.controller.topology.scene))
end
function short_profile!(profile, oracle, report)
    baseline=length(P.GL.ALL_SCREENS)
    creation=@timed Base.invokelatest(Viewer.create_viewer; profile,visible=false,start_renderloop=false,
        worker=false,seed=1,max_horizon=0.5,step=0.25,frame_capacity=2,metric_capacity=3)
    v=creation.value
    result=Dict{String,Any}("profile"=>string(profile),"creation"=>M.metric(creation),"cycles"=>Dict{String,Any}[])
    report["profiles"][string(profile)]=result
    refs=short_refs(v)
    try
        for cycle in 0:2
            sample=Base.invokelatest(P.run_cycle!,v,oracle,profile,cycle,report,SHORT_OUTPUT,SHORT_CAP)
            memory=P.memory_snapshot(v.controller)
            lifetimes=P.pipeline_buffer_lifetimes(sample.buffers,v.controller.frame_capacity)
            retired=filter(r->r["retired"],lifetimes)
            row=sample.record
            row["memory_after_cycle"]=memory
            row["buffer_lifetimes_after_gc"]=lifetimes
            row["retired_buffers"]=Dict{String,Any}[
                Dict("index"=>i,"vertices_collected"=>!r["vertices_retained"],"owners_collected"=>!r["owners_retained"])
                for (i,r) in enumerate(retired)]
            row["previous_live_scene_collected"]=P.pipeline_weakref_collected(sample.previous_scene)
            push!(result["cycles"],row)
            M.checkpoint(report,SHORT_OUTPUT)
            P.require(all(r["vertices_collected"]&&r["owners_collected"] for r in row["retired_buffers"]),"short real-frame eviction")
            P.require(row["previous_live_scene_collected"],"short reset live scene")
        end
    finally
        Base.invokelatest(Viewer.close!,v)
        result["cleanup"]=Dict("controller_closed"=>v.controller.closed,"listeners_cleared"=>isempty(v.listeners),
            "frames_cleared"=>isempty(v.controller.frames),"metrics_cleared"=>isempty(v.controller.metrics),
            "screen_destroyed"=>v.screen_destroyed[],"screen_registry_restored"=>length(P.GL.ALL_SCREENS)==baseline)
        M.checkpoint(report,SHORT_OUTPUT)
    end
    return refs
end
function short_run()
    paths=[joinpath(dirname(pathof(AMAPSim)),"..","examples","interactive_growth",n) for n in
        ("validate_pipeline.jl","pipeline-controls.jl","pipeline-oracle.jl","engine.jl","viewer.jl","measure.jl","Project.toml","Manifest.toml")]
    hashes=Dict(abspath(p)=>bytes2hex(sha256(read(p))) for p in paths)
    report=Dict{String,Any}("status"=>"running","scope"=>"O0/noinline, horizons 0:0.25:0.5, priming plus two reset cycles per profile; exact source/runtime/RNG/display oracles and controls, not optimized timing or horizon-3 memory qualification",
        "julia_version"=>string(VERSION),"opt_level"=>Int(Base.JLOptions().opt_level),"inline_enabled"=>Int(Base.JLOptions().can_inline),
        "threads"=>Threads.nthreads(),"active_project"=>Base.active_project(),"frames"=>Dict{String,Any}[],"profiles"=>Dict{String,Any}(),
        "source_sha256_before"=>hashes)
    M.checkpoint(report,SHORT_OUTPUT)
    oracle=nothing
    try
        prepared=@timed Oracle.create_oracle(
            "/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-geometry-2026-10-22/inputs/frozen-inputs.bin",
            "/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-view-2026-10-22/comparison/comparison.toml")
        oracle=prepared.value
        report["oracle_preparation"]=M.metric(prepared)
        for profile in (:rauh,:merisier)
            refs=Base.invokelatest(short_profile!,profile,oracle,report)
            memory=P.memory_snapshot()
            report["profiles"][string(profile)]["post_scope_memory"]=memory
            report["profiles"][string(profile)]["post_scope_collection"]=Dict(
                "controller_collected"=>P.pipeline_weakref_collected(refs.controller),"initial_scene_collected"=>P.pipeline_weakref_collected(refs.scene),
                "screen_collected"=>P.pipeline_weakref_collected(refs.screen))
            M.checkpoint(report,SHORT_OUTPUT)
        end
        report["controls"]=Base.invokelatest(P.validate_pipeline_controls,Viewer,joinpath(dirname(SHORT_OUTPUT),"controls.toml"))
        report["warm_positive_horizon_summaries"]=P.summaries(report["frames"])
        report["status"]="passed_short_diagnostic"
    catch exception
        report["status"]="failed"
        report["error"]=sprint(showerror,exception,catch_backtrace())
        rethrow()
    finally
        if oracle!==nothing
            Oracle.close_oracle!(oracle)
            report["oracle"]=Oracle.oracle_summary(oracle)
        end
        report["source_sha256_after"]=Dict(p=>bytes2hex(sha256(read(p))) for p in keys(hashes))
        report["source_files_unchanged"]=report["source_sha256_before"]==report["source_sha256_after"]
        report["elapsed_seconds_including_imports"]=(time_ns()-SHORT_BOOT)/1e9
        M.checkpoint(report,SHORT_OUTPUT)
    end
    println("SHORT_DIAGNOSTIC_COMPLETE frames=",length(report["frames"])," status=",report["status"])
end
short_run()
