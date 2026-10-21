using TOML
load_timing=@timed @eval using AMAPSim
using LinearAlgebra
BLAS.set_num_threads(1)
root=pkgdir(AMAPSim)
fixtures=joinpath(root,"test","fixtures","rauh_stage2_extended_profile_replay")
case=only(TOML.parsefile(joinpath(fixtures,"index.toml"))["cases"])
fpa=joinpath(fixtures,case["input"]["path"])
println("PACKAGE_LOAD_SECONDS=",load_timing.time);flush(stdout)
timed=@timed result=AMAPSim.generate_plant(fpa;stage=2,seed=1,outputs=:none)
println("FIRST_GENERATION_SECONDS=",timed.time," COMPILE_SECONDS=",timed.compile_time," BYTES=",timed.bytes);flush(stdout)
using SHA
include(joinpath(root,"benchmark","perf1_baseline.jl"))
state=AMAPSimPerf1.fingerprint(result)
report=Dict("seconds"=>timed.time,"compile_seconds"=>timed.compile_time,"bytes"=>timed.bytes,"state_sha256"=>state.sha256,"counts"=>state.counts)
open("/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf2-compilation-2026-10-21/trace-before/report.toml","w") do io;TOML.print(io,report;sorted=true);end
println("TRACE_BEFORE_COMPLETE");flush(stdout)
