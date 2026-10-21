# Run only in a Kaimon-controlled child (360 s hard deadline).
using TOML, SHA, LinearAlgebra
load_timing = @timed @eval using AMAPSim
import PlantSimEngine as PSE
import MultiScaleTreeGraph as MTG
BLAS.set_num_threads(1)
include_timing = @timed include(joinpath(pkgdir(AMAPSim), "benchmark", "perf2_compilation.jl"))
const Perf = AMAPSimPerf2
const STARTED = time_ns()
const OUTPUT = ENV["AMAPSIM_PERF2_OUTPUT_DIR"]
const PROFILE = ENV["AMAPSIM_PERF2_PROFILE"]
metric(t) = Dict("seconds"=>t.time,"compile_seconds"=>t.compile_time,
    "recompile_seconds"=>t.recompile_time,"allocated_bytes"=>t.bytes,
    "allocation_count"=>Base.gc_alloc_count(t.gcstats),"gc_seconds"=>t.gctime)
function save(name,value)
    open(joinpath(OUTPUT,name),"w") do io
        TOML.print(io,value;sorted=true)
    end
end
metadata = Dict("profile"=>PROFILE,"status"=>"running","package_load"=>metric(load_timing),
    "harness_include"=>metric(include_timing),"julia"=>string(VERSION),
    "source"=>pathof(AMAPSim),"project"=>Base.active_project(),
    "hard_budget_seconds"=>360,"soft_budget_seconds_after_include"=>330,
    "cases"=>Dict{String,Any}())
save("metadata.toml",metadata)
for stage in (2,3)
    remaining = 330.0 - (time_ns()-STARTED)/1e9
    remaining > 0 || error("soft measurement budget exhausted")
    println("MEASURE_BEGIN profile=",PROFILE," stage=",stage);flush(stdout)
    measured = @timed report = Perf.run_case(PROFILE;stage,seed=1,samples=5,
        engine_phases=true,outputs=true,geometry=false,mesh=false,
        budget_seconds=remaining,output=joinpath(OUTPUT,"stage$(stage).toml"),
        first_call_label=stage==2 ? "process_first_case" : "priming_after_prior_case",
        package_loading=metric(load_timing))
    report["status"] == "complete" || error("incomplete measurement")
    # Extra fresh deterministic plant: retain all bud fields outside timers.
    result = AMAPSim.generate_plant(joinpath(pkgdir(AMAPSim),first(Perf.INPUTS[PROFILE]));
        stage,seed=1,outputs=:none)
    before = Perf.state_record(result)
    before == first(report["public_repetitions"])["state"] || error("diagnostic state differs")
    status = PSE.model_status(result.model,result.topology.plant)
    ids = Dict(UInt64(MTG.node_id(n))=>i for (i,n) in enumerate(MTG.traverse(result.topology.scene,identity)))
    projection = repr([(bud_id=Perf.Perf1.canonical(id,ids,"bud_id"),
        fields=Perf.Perf1.canonical(status.bud_states[id],ids))
        for id in sort!(collect(keys(status.bud_states)))])
    write(joinpath(OUTPUT,"stage$(stage)-buds.txt"),projection)
    output_sha = Perf.output_hash(result)
    output_sha == first(report["public_repetitions"])["output_sha256"] || error("diagnostic output differs")
    before == Perf.state_record(result) || error("observation mutated state/RNG")
    save("stage$(stage)-diagnostic.toml",Dict("state"=>before,"output_sha256"=>output_sha,
        "bud_projection_sha256"=>bytes2hex(sha256(projection)),"bud_count"=>length(status.bud_states)))
    metadata["cases"]["stage$(stage)"] = metric(measured)
    save("metadata.toml",metadata)
    println("MEASURE_COMPLETE profile=",PROFILE," stage=",stage);flush(stdout)
end
metadata["status"] = "complete"
save("metadata.toml",metadata)
# Instrumentation is AFTER all uninstrumented timings, on new states.
include(joinpath(pkgdir(AMAPSim),"benchmark","perf1_profile.jl"))
AMAPSimPerf1Profile.profile_case(joinpath(pkgdir(AMAPSim),first(Perf.INPUTS[PROFILE]));
    profile=PROFILE,stage=3,seed=1,signature=Perf.Perf1.fingerprint,
    output_dir=joinpath(OUTPUT,"profile"))
println("DRIVER_COMPLETE");flush(stdout)
