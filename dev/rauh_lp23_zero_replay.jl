"""Opt-in comparison of independently captured Rauh LP2/LP3 zero-draw calls."""
module AMAPSimRauhLP23ZeroReplay

using AMAPSim, SHA, TOML
include("rauh_stage2_state_replay.jl")
const StateReplay = AMAPSimRauhStage2StateReplay
const INDEX_SHA = "636f1d9de9d1d1a7e14ba0d126f439a8741d2ee30ede8f85ba0e659c14201a66"

export load_reference, replay_rauh_lp23

function checked_file(base, record)
    relative = record["path"]
    relative isa String && !isabspath(relative) &&
        all(part -> part != "..",splitpath(relative)) ||
        throw(ArgumentError("invalid LP2/LP3 reference path"))
    path = joinpath(base,relative)
    bytes2hex(sha256(read(path))) == record["sha256"] ||
        throw(ArgumentError("LP2/LP3 reference artifact SHA mismatch"))
    return path
end

"""Authenticate the new source-only lane and all of its immutable owners.

The ordered reference observes the same native kernels as the historical
180-entry lane, with LP2/LP3 deterministic calls included at their actual
source positions. It supplies no state or probability to the Julia simulator.
"""
function load_reference(root=joinpath(pkgdir(AMAPSim),"test","fixtures","rauh_lp23_zero_replay"))
    bytes2hex(sha256(read(joinpath(root,"index.toml")))) == INDEX_SHA ||
        throw(ArgumentError("LP2/LP3 native index SHA mismatch"))
    index = TOML.parsefile(joinpath(root,"index.toml"))
    index["schema_version"] == 1 || throw(ArgumentError("invalid LP2/LP3 reference schema"))
    for (table,base) in (("artifacts",root),("dependencies",pkgdir(AMAPSim)),("tools",pkgdir(AMAPSim)))
        for record in values(index[table])
            checked_file(base,record)
        end
    end
    document = TOML.parsefile(joinpath(root,"zero-draws.toml"))
    all(get(document,key,nothing) == wanted for (key,wanted) in
        (("schema_version",1),("uniform_count",414),("event_count",219))) ||
        throw(ArgumentError("LP2/LP3 bounded native horizon differs"))
    rows = document["zero_draws"]
    StateReplay.ZeroDrawObserver(rows;compare_lp23=true)
    count(row -> row["law_kind"] == "binomial_deterministic",rows) == 80 ||
        throw(ArgumentError("historical Cycle135 zero-draw partition differs"))
    categories = filter(row -> row["law_kind"] == "categorical_deterministic",rows)
    count(row -> row["lateral_production_index"] == 1,categories) == 100 ||
        throw(ArgumentError("historical LP1 zero-draw partition differs"))
    all(row -> row["lateral_production_index"] in (1,2,3),categories) &&
        all(lp -> any(row -> row["lateral_production_index"] == lp,categories),(2,3)) ||
        throw(ArgumentError("new zero-draw partition lacks the declared LP2/LP3 scope"))
    return rows
end

"""Replay the unchanged 414-U input with all three zero-draw LPs observed."""
function replay_rauh_lp23(fpa,tape,expected;finalizer=nothing,max_events=512)
    reference = load_reference()
    report = StateReplay.replay_rauh_stage2_state(fpa,tape,expected;
        zero_reference=reference,compare_lp23=true,finalizer,max_events)
    report["lp23_reference_index_sha256"] = INDEX_SHA
    report["lp23_helper_sha256"] = bytes2hex(sha256(read(@__FILE__)))
    return report
end

end # module
