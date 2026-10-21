"""PERF-2: public generation first-call/warm measurements, through Kaimon only.

The caller measures `using AMAPSim` before including this file and passes its
metrics as `package_loading`. Use a fresh child per profile/revision. This file
never launches processes. Julia >= 1.11 is required for compilation counters.
"""
module AMAPSimPerf2

using AMAPSim, SHA, TOML, Serialization
import MultiScaleTreeGraph as MTG
import PlantSimEngine as PSE
import PlantGeom

const PARENT_SHA = "711cca312491bd87315e3395de797121d0523e96fe476aab63abdc6dc2a3b9d4"
const PARENT_PATH = joinpath(@__DIR__,"perf1_baseline.jl")
bytes2hex(sha256(read(PARENT_PATH))) == PARENT_SHA || error("PERF-1 fingerprint owner changed")
include(PARENT_PATH)
const Perf1 = AMAPSimPerf1
const INPUTS = Dict(
    "rauh" => ("test/fixtures/rauh_stage2_extended_profile_replay/rauh_stage2/input.fpa",
        "d6579b1543f80fe5be360996e776699c2397776dca85a3a574a3e0d7e903ff56"),
    "merisier" => ("test/fixtures/categorical_profile_replay/merisier_stage2/input.fpa",
        "cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a"))

export run_case, state_record, rng_record

function rng_record(rng)
    buffer = IOBuffer()
    Serialization.serialize(buffer,copy(rng))
    bytes = take!(buffer)
    return Dict{String,Any}("type"=>string(typeof(rng)),"julia_version"=>string(VERSION),
        "encoding"=>"Julia Serialization of copy(rng), hex; same Julia version comparison only",
        "serialized_hex"=>bytes2hex(bytes),"sha256"=>bytes2hex(sha256(bytes)),"byte_count"=>length(bytes))
end

function state_record(result)
    fingerprint = Perf1.fingerprint(result)
    status = PSE.model_status(result.model,result.topology.plant)
    return Dict{String,Any}("state_sha256"=>fingerprint.sha256,"counts"=>fingerprint.counts,
        "rng_state"=>rng_record(status.rng))
end

function output_hash(result)
    tables = (snapshot=AMAPSim.snapshot_table(result.topology;attributes=Perf1.ATTRIBUTES),
        events=AMAPSim.event_table(result.model),summary=AMAPSim.summary_table(result.topology))
    manifest = AMAPSim.run_manifest(result.model;include_geometry=false)
    ids = Dict(UInt64(MTG.node_id(node))=>i for (i,node) in enumerate(MTG.traverse(result.topology.scene,identity)))
    return bytes2hex(sha256(repr(Perf1.canonical((tables,manifest),ids))))
end

function optional_geometry(result;mesh=false)
    AMAPSim.build_geometry!(result;parameters=result.parameters)
    ids = Dict(UInt64(MTG.node_id(node))=>i for (i,node) in enumerate(MTG.traverse(result.topology.scene,identity)))
    table = AMAPSim.geometry_table(result;include_inactive=true,require_geometry=false)
    record = Dict{String,Any}("geometry_table_sha256"=>bytes2hex(sha256(repr(Perf1.canonical(table,ids)))),
        "geometry_table_row_count"=>length(table))
    if mesh
        merged,owners = PlantGeom.build_merged_mesh_with_map(result.topology.plant)
        vertices = collect(PlantGeom.GeometryBasics.coordinates(merged))
        faces = collect(PlantGeom.GeometryBasics.faces(merged))
        local_owners = [ids[UInt64(id)] for id in owners]
        length(local_owners) == length(faces) || error("mesh owner map differs from face count")
        record["mesh_sha256"] = bytes2hex(sha256(repr((vertices,faces,local_owners))))
        record["vertex_count"] = length(vertices)
        record["triangle_count"] = length(faces)
    end
    return record
end

function public_sample!(report,path,stage,seed,iteration,outputs,geometry,mesh,started,budget,output)
    kind = iteration == 0 ? "first_public_call" : "warm_public"
    result = Perf1.measure!(() -> AMAPSim.generate_plant(path;stage,seed,outputs=:none),
        report,"public_generate_plant",iteration,kind,started,budget,output)
    before = state_record(result)
    observation = outputs ? Dict("output_sha256"=>output_hash(result)) : Dict{String,Any}()
    after = state_record(result)
    before == after || error("public output extraction changed selected state or exact RNG state")
    entry = Dict{String,Any}("iteration"=>iteration,"sample_kind"=>kind,"state"=>before,
        "output_nonmutation_checked"=>true,"output_extraction_requested"=>outputs,
        "retained_state_bytes"=>Base.summarysize((result.topology,result.model,result.simulation)))
    merge!(entry,observation)
    if geometry
        entry["geometry"] = optional_geometry(result;mesh)
        entry["post_geometry_state"] = state_record(result)
        entry["post_geometry_state"]["rng_state"] == before["rng_state"] ||
            error("geometry changed the architecture RNG state")
    end
    return entry
end

function phase_sample!(report,path,stage,seed,iteration,started,budget,output)
    kind = iteration == 0 ? "phase_first_after_public_priming" : "warm_phase"
    result = Perf1.pipeline!(report,path,stage,seed,iteration,kind,started,budget,output)
    status = PSE.model_status(result.model,result.topology.plant)
    state = Dict{String,Any}("state_sha256"=>result.fingerprint.sha256,
        "counts"=>result.fingerprint.counts,"rng_state"=>rng_record(status.rng))
    return Dict{String,Any}("iteration"=>iteration,"sample_kind"=>kind,"state"=>state,
        "output_sha256"=>result.output_hash,"retained_state_bytes"=>result.retained_bytes,
        "output_nonmutation_checked"=>true)
end

function equality_fields(entry)
    # Timing, sample labels and summarysize are not semantic equality fields.
    return Dict(key=>entry[key] for key in ("state","output_sha256","geometry","post_geometry_state") if haskey(entry,key))
end

"""Measure a pinned profile at stage 2 or 3, seed 1, on independent fresh states.

`samples=5` means five warm calls after the first public API call. Optional
phase measurements follow public priming and must not be called process-cold.
Outputs, geometry/mesh, fingerprints, exact RNG serialization, retained size,
GC and checkpoint I/O are outside the public generation timer. No timings are
obtained by subtracting compilation from total wall time. The caller enforces
a hard process deadline; this harness checks a soft budget between operations.
"""
function run_case(profile::AbstractString;stage=2,seed=1,samples=5,engine_phases=true,
    outputs=true,geometry=false,mesh=false,budget_seconds=180.0,output=nothing,
    first_call_label="process_first_case",package_loading=nothing)
    VERSION >= v"1.11" || throw(ArgumentError("PERF-2 requires Julia >= 1.11 compilation counters"))
    haskey(INPUTS,profile) || throw(ArgumentError("profile must be rauh or merisier"))
    stage = AMAPSim._generation_stage(stage)
    stage in (2,3) || throw(ArgumentError("PERF-2 scope is stages 2 and 3"))
    seed = AMAPSim._validate_seed(seed,"benchmark seed")
    seed == 1 || throw(ArgumentError("PERF-2 scope is seed 1"))
    samples = Perf1.positive_integer(samples,"samples")
    all(value isa Bool for value in (engine_phases,outputs,geometry,mesh)) || throw(ArgumentError("feature switches must be Bool"))
    mesh && !geometry && throw(ArgumentError("mesh requires geometry=true"))
    first_call_label in ("process_first_case","priming_after_prior_case") || throw(ArgumentError("invalid first_call_label"))
    package_loading === nothing || package_loading isa AbstractDict || throw(ArgumentError("package_loading must be measured metrics or nothing"))
    budget_seconds isa Real && !(budget_seconds isa Bool) && isfinite(budget_seconds) && budget_seconds > 0 ||
        throw(ArgumentError("budget_seconds must be positive and finite"))
    relative,input_sha = INPUTS[profile]
    path = joinpath(pkgdir(AMAPSim),relative)
    Perf1.sha(path) == input_sha || error("pinned performance input changed")
    output = output === nothing ? nothing : abspath(output)
    output === nothing || (!ispath(output) && !ispath(output*".partial")) || throw(ArgumentError("output must be new"))
    provenance = Perf1.source_metadata()
    provenance["harness_sha256"] = Perf1.sha(@__FILE__)
    provenance["parent_harness_sha256"] = PARENT_SHA
    report = Dict{String,Any}("schema_version"=>1,"kind"=>"perf2_public_generation_compilation",
        "status"=>"running","profile"=>String(profile),"stage"=>stage,"seed"=>1,
        "input_path"=>relative,"input_sha256"=>input_sha,"provenance"=>provenance,
        "first_call_label"=>first_call_label,"warm_samples_requested"=>samples,
        "engine_phases_requested"=>engine_phases,"outputs_requested"=>outputs,
        "geometry_requested"=>geometry,"mesh_requested"=>mesh,
        "measurements"=>Dict{String,Any}[],"public_repetitions"=>Dict{String,Any}[],
        "phase_repetitions"=>Dict{String,Any}[],"soft_budget_seconds"=>Float64(budget_seconds),
        "package_loading_status"=>package_loading === nothing ? "not_supplied" : "caller_measured_before_harness_include",
        "public_timer_scope"=>"generate_plant(path;stage,seed,outputs=:none), including FPA parsing; ordinary engine",
        "phase_timer_scope"=>"PERF-1 phases on fresh states AFTER public priming",
        "untimed_scope"=>["GC_before_repetition","fingerprints","exact_copied_RNG_serialization",
            "retained_size","public_output_extraction","optional_geometry_and_mesh","checkpoint_IO"],
        "scientific_parity_claim"=>false)
    package_loading === nothing || (report["package_loading"] = deepcopy(package_loading))
    Perf1.checkpoint(report,output)
    started = time_ns()
    baseline = nothing
    try
        for iteration in 0:samples
            Perf1.check_budget(started,budget_seconds)
            GC.gc()
            entry = public_sample!(report,path,stage,seed,iteration,outputs,geometry,mesh,started,budget_seconds,output)
            equality = equality_fields(entry)
            baseline === nothing ? (baseline=equality) : equality == baseline || error("fresh public results differ")
            entry["equal_to_first"] = true
            push!(report["public_repetitions"],entry)
            Perf1.checkpoint(report,output)
        end
        if engine_phases
            for iteration in 0:samples
                Perf1.check_budget(started,budget_seconds)
                GC.gc()
                entry = phase_sample!(report,path,stage,seed,iteration,started,budget_seconds,output)
                entry["state"] == baseline["state"] || error("phased engine differs from public generation")
                outputs && entry["output_sha256"] != baseline["output_sha256"] && error("phased/public outputs differ")
                entry["equal_to_public"] = true
                push!(report["phase_repetitions"],entry)
                Perf1.checkpoint(report,output)
            end
        end
        report["status"] = "complete"
    catch error
        report["status"] = error isa Perf1.BudgetStop ? "budget_exhausted" : "failed"
        error isa Perf1.BudgetStop || (report["error"] = sprint(showerror,error))
        Perf1.checkpoint(report,output)
        error isa Perf1.BudgetStop || rethrow()
    finally
        report["elapsed_seconds_including_untimed_checks"] = (time_ns()-started)/1e9
        Perf1.checkpoint(report,output)
    end
    return report
end

end # module
