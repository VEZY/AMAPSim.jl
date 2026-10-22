using AMAPSim,TOML
println("Julia=",VERSION," source=",pathof(AMAPSim)," project=",Base.active_project()," opt_level=",Base.JLOptions().opt_level);flush(stdout)
include(joinpath(pkgdir(AMAPSim),"dev","merisier_stage2_state_replay.jl"))
fixtures=joinpath(pkgdir(AMAPSim),"test","fixtures","categorical_profile_replay")
case=only(TOML.parsefile(joinpath(fixtures,"index.toml"))["cases"])
timed=@timed report=AMAPSimMerisierStage2StateReplay.replay_merisier_stage2_state(joinpath(fixtures,case["input"]["path"]),joinpath(fixtures,case["tape"]["path"]),joinpath(fixtures,case["expected"]["path"]))
open(joinpath(@__DIR__,"merisier-report.toml"),"w") do io
 TOML.print(io,report;sorted=true)
end
println("PROFILE_SECONDS=",timed.time," STATUS=",report["status"]," kind=",report["stop_kind"]," events=",report["matched_event_prefix"]," draws=",report["consumed_uniform_count"]," zero_draws=",get(report,"matched_zero_draw_prefix",0)," final_state=",get(report,"final_state_status","unavailable")," first_mismatch=",get(report,"first_mismatch",nothing));flush(stdout)
println("COMPILE_SECONDS=",hasproperty(timed,:compile_time) ? timed.compile_time : missing);flush(stdout)
