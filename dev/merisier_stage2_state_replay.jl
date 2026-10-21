"""Bounded Merisier zero-draw and physical-state comparison against native C++."""
module AMAPSimMerisierStage2StateReplay

using AMAPSim, SHA, TOML
include("rauh_stage2_state_replay.jl")
include("rauh_stage2_final_state.jl")
const StateReplay = AMAPSimRauhStage2StateReplay
const Final = AMAPSimRauhFinalState
const Replay = StateReplay.Replay
const INDEX_SHA = "34c216590dc4ee2ae9e351ca6c65126e6fcbad71fba2e78e91a0ace2a27aa860"

export load_reference, replay_merisier_stage2_state

function checked_file(base, record)
    relative = record["path"]
    relative isa String && !isabspath(relative) &&
        all(part -> part != "..",splitpath(relative)) ||
        throw(ArgumentError("invalid Merisier reference path"))
    path = joinpath(base,relative)
    bytes2hex(sha256(read(path))) == record["sha256"] ||
        throw(ArgumentError("Merisier reference artifact SHA mismatch"))
    return path
end

"""Authenticate the native-only supplemental observations and frozen owners."""
function load_reference(root=joinpath(pkgdir(AMAPSim),"test","fixtures","merisier_stage2_state_replay"))
    bytes2hex(sha256(read(joinpath(root,"index.toml")))) == INDEX_SHA ||
        throw(ArgumentError("Merisier native index SHA mismatch"))
    index = TOML.parsefile(joinpath(root,"index.toml"))
    index["schema_version"] == 1 || throw(ArgumentError("invalid Merisier reference schema"))
    for (table,base) in (("artifacts",root),("dependencies",pkgdir(AMAPSim)),("tools",pkgdir(AMAPSim)))
        for record in values(index[table])
            checked_file(base,record)
        end
    end
    document = TOML.parsefile(joinpath(root,"zero-draws.toml"))
    all(get(document,key,nothing) == wanted for (key,wanted) in
        (("schema_version",1),("uniform_count",229),("event_count",123))) ||
        throw(ArgumentError("Merisier bounded native horizon differs"))
    rows = document["zero_draws"]
    StateReplay.ZeroDrawObserver(rows;compare_lp23=true)
    count(row -> row["law_kind"] == "binomial_deterministic",rows) == 53 ||
        throw(ArgumentError("native Cycle135 zero-draw partition differs"))
    categories = filter(row -> row["law_kind"] == "categorical_deterministic",rows)
    length(categories) == 55 && all(row -> row["lateral_production_index"] == 1,categories) ||
        throw(ArgumentError("native delayed Markov zero-draw partition differs"))
    final_state = TOML.parsefile(joinpath(root,"final-expected.toml"))
    Final.canonical_reference(final_state) # Reject incomplete native physical records before simulation.
    return (;rows,final_state,index)
end

"""Run the original stage-two engine with the same229U tape; stop at first gap.

Only Cycle135 preformation and delayed Markov1262 shortcuts are observed here.
The reference supplies no branch state, probability or runtime context.
"""
function replay_merisier_stage2_state(fpa,tape,expected;max_events=512)
    reference = load_reference()
    observer = StateReplay.ZeroDrawObserver(reference.rows;compare_lp23=true,
        finalizer=Final.finalizer(reference.final_state))
    report = Replay.replay_residence_profile(fpa,tape,expected;stage=2,seed=1,
        allow_axillary=true,allow_interpolated=true,allow_categorical=true,
        max_uniforms=256,max_events,state_observer=observer)
    report["state_reference_index_sha256"] = INDEX_SHA
    report["state_replay_helper_sha256"] = bytes2hex(sha256(read(@__FILE__)))
    report["zero_draw_helper_sha256"] = bytes2hex(sha256(read(joinpath(@__DIR__,"rauh_stage2_state_replay.jl"))))
    report["zero_draw_scope"] = "Cycle135 preformation and delayed Markov1262; other deterministic mechanisms excluded"
    report["global_parity_claim"] = false
    return report
end

end # module
