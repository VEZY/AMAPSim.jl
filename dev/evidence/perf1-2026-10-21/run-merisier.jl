using TOML, SHA
package_load = @timed @eval using AMAPSim
using LinearAlgebra
BLAS.set_num_threads(1)
harness_load = @timed include(joinpath(pkgdir(AMAPSim),"benchmark","perf1_baseline.jl"))
const OUTPUT = get(ENV,"AMAPSIM_PERF1_OUTPUT_DIR","/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf1-2026-10-21/merisier-final")
mkpath(OUTPUT)
metric(t) = Dict("seconds"=>t.time,"bytes"=>t.bytes,"allocation_count"=>Base.gc_alloc_count(t.gcstats),"gc_seconds"=>t.gctime,"compile_seconds"=>t.compile_time,"recompile_seconds"=>t.recompile_time)
meta=Dict{String,Any}("julia"=>string(VERSION),"source"=>pathof(AMAPSim),"project"=>Base.active_project(),"threads"=>Threads.nthreads(),"blas_threads"=>BLAS.get_num_threads(),"package_loading"=>metric(package_load),"harness_loading"=>metric(harness_load),"cold_scope"=>"new process using existing installed package caches, not a cache-free installation", "workloads"=>Dict{String,Any}())
function write_meta()
 open(joinpath(OUTPUT,"driver-metadata.toml"),"w") do io; TOML.print(io,meta;sorted=true); end
end
write_meta()
println("PACKAGE_LOAD_SECONDS=",package_load.time," HARNESS_LOAD_SECONDS=",harness_load.time);flush(stdout)
fpa="/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/test/fixtures/categorical_profile_replay/merisier_stage2/input.fpa"
for stage in (2,1,3)
 path=joinpath(OUTPUT,"stage$(stage).toml")
 timed=@timed report=AMAPSimPerf1.run_case(fpa;profile="merisier",stage,seed=1,samples=5,geometry=true,geometry_samples=3,budget_seconds=300.0,output=path,first_call_label=stage==2 ? "process_first_case" : "priming_after_prior_case")
 meta["workloads"]["stage$(stage)"]=metric(timed);write_meta()
 println("STAGE=",stage," STATUS=",report["status"]," TOTAL_SECONDS=",timed.time," COMPILE_SECONDS=",timed.compile_time," COUNTS=",isempty(report["repetitions"]) ? "none" : first(report["repetitions"])["counts"]);flush(stdout)
 report["status"]=="complete" || error("incomplete performance workload")
end
include(joinpath(pkgdir(AMAPSim),"benchmark","perf1_mesh.jl"))
for stage in (1,2,3)
 report=AMAPSimPerf1Mesh.run_mesh_case(fpa;profile="merisier",stage,seed=1,samples=3,signature=AMAPSimPerf1.fingerprint,output=joinpath(OUTPUT,"mesh-stage$(stage).toml"))
 println("MESH_STAGE=",stage," STATUS=",report["status"]," COUNTS=",first(report["repetitions"])["counts"]);flush(stdout)
end
include(joinpath(pkgdir(AMAPSim),"benchmark","perf1_profile.jl"))
profile_report=AMAPSimPerf1Profile.profile_case(fpa;profile="merisier",stage=2,seed=1,signature=AMAPSimPerf1.fingerprint,output_dir=joinpath(OUTPUT,"profile"))
println("PROFILE_ALLOCATION_SAMPLES=",profile_report["allocation_sample_count"]);flush(stdout)
println("PERF1_DRIVER_COMPLETE");flush(stdout)
