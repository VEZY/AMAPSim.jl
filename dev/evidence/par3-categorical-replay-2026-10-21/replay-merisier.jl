using AMAPSim,TOML
println("Julia=",VERSION," source=",pathof(AMAPSim)," project=",Base.active_project());flush(stdout)
include(joinpath(pkgdir(AMAPSim),"dev","residence_profile_replay.jl"))
fixtures=joinpath(pkgdir(AMAPSim),"test","fixtures","categorical_profile_replay")
index=TOML.parsefile(joinpath(fixtures,"index.toml"))
case=only(filter(row -> row["profile"]=="merisier",index["cases"]))
started=time_ns()
report=AMAPSimResidenceProfileReplay.replay_residence_profile(joinpath(fixtures,case["input"]["path"]),joinpath(fixtures,case["tape"]["path"]),joinpath(fixtures,case["expected"]["path"]);stage=2,allow_axillary=true,allow_interpolated=true,allow_categorical=true)
open(joinpath(@__DIR__,"report.toml"),"w") do io
 TOML.print(io,report;sorted=true)
end
println("PROFILE_SECONDS=",(time_ns()-started)/1e9," STATUS=",report["status"]," kind=",report["stop_kind"]," events=",report["matched_event_prefix"]," draws=",report["consumed_uniform_count"]," residences=",report["matched_residence_prefix"]," axillary=",report["matched_axillary_prefix"]," categorical=",get(report,"matched_categorical_prefix",0)," first_mismatch=",get(report,"first_mismatch",nothing));flush(stdout)
