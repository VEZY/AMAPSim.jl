using AMAPSim,TOML
println("Julia=",VERSION," source=",pathof(AMAPSim)," project=",Base.active_project());flush(stdout)
include(joinpath(pkgdir(AMAPSim),"dev","residence_profile_replay.jl"))
fixtures=joinpath(pkgdir(AMAPSim),"test","fixtures","rauh_stage2_profile_replay")
index=TOML.parsefile(joinpath(fixtures,"index.toml"))
case=only(filter(row -> row["profile"]=="rauh",index["cases"]))
started=time_ns()
report=AMAPSimResidenceProfileReplay.replay_residence_profile(joinpath(fixtures,case["input"]["path"]),joinpath(fixtures,case["tape"]["path"]),joinpath(fixtures,case["expected"]["path"]);stage=2,allow_axillary=true,allow_rauh=true)
open(joinpath(@__DIR__,"report.toml"),"w") do io
 TOML.print(io,report;sorted=true)
end
println("PROFILE_SECONDS=",(time_ns()-started)/1e9," STATUS=",report["status"]," kind=",report["stop_kind"]," events=",report["matched_event_prefix"]," draws=",report["consumed_uniform_count"]," residences=",report["matched_residence_prefix"]," axillary=",report["matched_axillary_prefix"]," preformation=",get(report,"matched_binomial_prefix",0)," first_mismatch=",get(report,"first_mismatch",nothing));flush(stdout)
