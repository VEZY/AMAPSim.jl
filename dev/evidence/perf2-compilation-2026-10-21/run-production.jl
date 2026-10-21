using TOML
load_timing=@timed @eval using AMAPSim
using LinearAlgebra
BLAS.set_num_threads(1)
include_timing=@timed include(joinpath(pkgdir(AMAPSim),"benchmark","perf2_compilation.jl"))
metric(t)=Dict("seconds"=>t.time,"compile_seconds"=>t.compile_time,"recompile_seconds"=>t.recompile_time,"allocated_bytes"=>t.bytes,"allocation_count"=>Base.gc_alloc_count(t.gcstats),"gc_seconds"=>t.gctime)
profile=ENV["AMAPSIM_PERF2_PROFILE"]
output=ENV["AMAPSIM_PERF2_OUTPUT_DIR"];mkpath(output)
metadata=Dict{String,Any}("profile"=>profile,"package_load"=>metric(load_timing),"harness_include"=>metric(include_timing),"julia"=>string(VERSION),"source"=>pathof(AMAPSim),"project"=>Base.active_project(),"threads"=>Threads.nthreads(),"blas_threads"=>BLAS.get_num_threads(),"cold_scope"=>"new process; existing package caches; no workload warmup", "cases"=>Dict{String,Any}())
for stage in (2,3)
 timed=@timed report=AMAPSimPerf2.run_case(profile;stage,seed=1,samples=5,engine_phases=false,outputs=true,geometry=true,mesh=true,budget_seconds=360.0,output=joinpath(output,"stage$(stage).toml"),first_call_label=stage==2 ? "process_first_case" : "priming_after_prior_case",package_loading=metric(load_timing))
 metadata["cases"]["stage$(stage)"]=metric(timed)
 open(joinpath(output,"driver-metadata.toml"),"w") do io;TOML.print(io,metadata;sorted=true);end
 println("STAGE=",stage," STATUS=",report["status"]," WALL_SECONDS=",timed.time," COMPILE_SECONDS=",timed.compile_time," PUBLIC_REPEATS=",length(report["public_repetitions"])," PHASE_REPEATS=",length(report["phase_repetitions"]));flush(stdout)
 report["status"]=="complete" || error("incomplete compilation baseline")
end
# Cover the short-stage contract too, without calling it a cold measurement.
short=AMAPSim.generate_plant(joinpath(pkgdir(AMAPSim),first(AMAPSimPerf2.INPUTS[profile]));stage=1,seed=1,outputs=:none)
short_record=AMAPSimPerf2.state_record(short)
short_record["output_sha256"]=AMAPSimPerf2.output_hash(short)
short_record["geometry"]=AMAPSimPerf2.optional_geometry(short;mesh=true)
open(joinpath(output,"stage1-state.toml"),"w") do io;TOML.print(io,short_record;sorted=true);end
println("PERF2_DRIVER_COMPLETE");flush(stdout)
