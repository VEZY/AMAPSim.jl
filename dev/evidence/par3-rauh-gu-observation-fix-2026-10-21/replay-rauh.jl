using AMAPSim,TOML
println("Julia=",VERSION," source=",pathof(AMAPSim)," project=",Base.active_project());flush(stdout)
include(joinpath(pkgdir(AMAPSim),"dev","rauh_stage2_state_replay.jl"))
include(joinpath(pkgdir(AMAPSim),"dev","rauh_stage2_final_state.jl"))
fixtures=joinpath(pkgdir(AMAPSim),"test","fixtures","rauh_stage2_extended_profile_replay")
index=TOML.parsefile(joinpath(fixtures,"index.toml"));case=only(index["cases"])
final_check=AMAPSimRauhFinalState.finalizer()
timed=@timed report=AMAPSimRauhStage2StateReplay.replay_rauh_stage2_state(joinpath(fixtures,case["input"]["path"]),joinpath(fixtures,case["tape"]["path"]),joinpath(fixtures,case["expected"]["path"]);finalizer=final_check)
open(joinpath(@__DIR__,"rauh-report.toml"),"w") do io
 TOML.print(io,report;sorted=true)
end
println("PROFILE_SECONDS=",timed.time," STATUS=",report["status"]," kind=",report["stop_kind"]," events=",report["matched_event_prefix"]," draws=",report["consumed_uniform_count"]," zero_draws=",get(report,"matched_zero_draw_prefix",0)," final_state=",get(report,"final_state_status","unavailable")," first_mismatch=",get(report,"first_mismatch",nothing));flush(stdout)
println("COMPILE_SECONDS=",hasproperty(timed,:compile_time) ? timed.compile_time : missing," RECOMPILE_SECONDS=",hasproperty(timed,:recompile_time) ? timed.recompile_time : missing);flush(stdout)
