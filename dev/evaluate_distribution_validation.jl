"""
Read already extracted distribution observations and evaluate one partition.

This adapter starts no process and does not extract MTG/OPF data. It verifies
the retained TOML source/preflight receipts, their artifact hashes and identity
bindings. Full legacy bundle/runtime authentication and raw-to-metric extraction
remain the pinned upstream producer's responsibility. The currently supported
protocol is a proposal: numerical criteria never confer scientific acceptance.
"""
module DistributionValidationEvaluation

using SHA
using TOML

include("distribution_uncertainty.jl")
using .DistributionUncertainty: evaluate_metric

export load_observations, evaluate_cohorts, write_report, main

const PACKAGE_ROOT = normpath(joinpath(@__DIR__, ".."))
const DEFAULT_PROTOCOL = joinpath(PACKAGE_ROOT, "reference", "legacy", "distributions",
                                 "final-proposal-v1", "protocol.toml")
const ENGINES = ("cpp", "julia")
const PHASES = ("calibration", "holdout")
const METRICS = ("axis_count", "element_count", "growth_unit_count", "zone_count", "growth_cycle_count")
const REQUIRED_METRICS = METRICS[1:4]
const METRIC_SPEC = Dict(
    "axis_count" => ("B", "legacy_mtg_axis_count", "required"),
    "element_count" => ("E", "legacy_mtg_element_count", "required"),
    "growth_unit_count" => ("U", "legacy_mtg_export_growth_unit_count", "required_after_projection_validation"),
    "zone_count" => ("Z", "legacy_mtg_export_zone_count", "required_after_projection_validation"),
    "growth_cycle_count" => ("C", "legacy_mtg_export_growth_cycle_count", "optional_not_confirmatory"),
)
const LEVEL_METRICS = Dict("U" => "growth_unit_count", "C" => "growth_cycle_count", "Z" => "zone_count")
const PROJECTION_RULE = "global_max_children_before_visibility_filter"
const PROJECTION_SCOPE = "unsimplified_topology"

check(condition, message) = condition || throw(ArgumentError(message))
digest(path) = bytes2hex(open(SHA.sha256, path))
sha(value, context) = (check(value isa String && occursin(r"^[0-9a-f]{64}$", value), "$context requires a SHA256 pin"); value)

function integer(value, context)
    check(value isa Integer && !(value isa Bool) && 0 <= value <= typemax(Int), "$context must be a nonnegative integer")
    return Int(value)
end

function keys_exact(table, expected, context)
    check(table isa AbstractDict && Set(keys(table)) == Set(expected), "$context has missing or unknown fields")
    return table
end

function required(table, fields, context)
    check(table isa AbstractDict && all(key -> haskey(table, key), fields), "$context is missing required fields")
    return table
end

function relative_name(name, context)
    check(name isa String && !isempty(name) && !isabspath(name) && !occursin('\\', name), "$context path must be POSIX relative")
    check(all(part -> !(part in ("", ".", "..")), split(name, '/')), "$context path must be normalized and relative")
    return name
end

function artifact(root, record, context)
    keys_exact(record, ("path", "sha256"), context)
    relative = relative_name(record["path"], context)
    expected = sha(record["sha256"], context)
    candidate = realpath(root)
    for part in split(relative, '/')
        candidate = joinpath(candidate, part)
        check(!islink(candidate), "$context does not accept symbolic links")
    end
    check(isfile(candidate), "missing $context file: $relative")
    check(digest(candidate) == expected, "$context SHA256 mismatch: $relative")
    return candidate
end

function read_toml(path)
    check(isfile(path) && !islink(path), "missing or symlinked TOML file: $path")
    try
        return TOML.parsefile(path)
    catch error
        error isa TOML.ParserError || rethrow()
        throw(ArgumentError("invalid TOML: $path"))
    end
end

function tagged(table, kind, context)
    check(get(table, "schema_version", nothing) === 1 && get(table, "kind", nothing) == kind,
          "$context has an unsupported schema or kind")
end

function identity(table, profile, phase, engine, protocol_sha256; seed=nothing)
    for (key, expected) in (("profile_id", profile), ("phase", phase), ("engine", engine),
                            ("protocol_sha256", protocol_sha256))
        check(get(table, key, nothing) == expected, "observation/receipt identity differs: $key")
    end
    isnothing(seed) || check(integer(get(table, "seed", nothing), "receipt seed") == seed, "preflight seed differs")
end

function projection(table)
    check(get(table, "axis_state_contract", nothing) == "raw_only", "observations require raw_only")
    check(get(table, "export_level_projection", nothing) == PROJECTION_RULE &&
          get(table, "export_projection_scope", nothing) == PROJECTION_SCOPE,
          "observations require the explicit unsimplified global projection")
end

function metric_values(row)
    values = keys_exact(get(row, "metrics", nothing), METRICS, "observation metrics")
    levels = keys_exact(get(row, "exported_levels", nothing), keys(LEVEL_METRICS), "exported_levels")
    for name in METRICS
        integer(values[name], "metric $name")
    end
    for (level, name) in LEVEL_METRICS
        check(levels[level] isa Bool, "exported_levels.$level must be boolean")
        check(levels[level] || values[name] == 0, "suppressed $level must have zero exported rows")
    end
    return values, levels
end

function seed_lists(protocol)
    separation = protocol["separation"]
    check(separation["cross_engine_seed_identity_required"] === false, "paired engine sampling is unsupported")
    result = Dict{Tuple{String,String},Vector{Int}}()
    for phase in PHASES, engine in ENGINES
        raw = separation["$(phase)_$(engine)_seeds"]
        check(raw isa AbstractVector && !isempty(raw), "explicit nonempty seed lists are required")
        listed = [integer(seed, "planned seed") for seed in raw]
        check(length(unique(listed)) == length(listed), "duplicate planned seeds")
        count_key = "$(phase)_count_per_profile_per_engine"
        if haskey(separation, count_key)
            check(length(listed) == integer(separation[count_key], count_key), "planned seed count differs")
        end
        result[(phase, engine)] = listed
    end
    combined = vcat(values(result)...)
    check(length(unique(combined)) == length(combined), "engine/partition seed lists must be disjoint")
    reserved = get(get(protocol, "prior_observations", Dict()), "reserved_seeds", Int[])
    reserved = [integer(seed, "reserved seed") for seed in reserved]
    check(isempty(intersect(combined, reserved)), "planned seeds overlap prior exposure reserves")
    return result
end

function validate_protocol(protocol)
    required(protocol, ("schema_version", "status", "execution_allowed", "freeze_allowed", "holdout_generated",
                        "profiles", "assumptions", "methods", "metrics", "projection", "separation", "observation_sources", "reference"), "protocol")
    check(get(protocol, "schema_version", nothing) === 1, "unsupported protocol schema")
    check(get(protocol, "status", nothing) == "final_proposal_pending_review", "this adapter accepts the pending final proposal only")
    check(protocol["execution_allowed"] === false && protocol["freeze_allowed"] === false,
          "this adapter never authorizes execution or freeze")
    check(protocol["holdout_generated"] === false, "proposal must not claim generated holdout")
    profiles = protocol["profiles"]
    check(profiles isa AbstractVector && !isempty(profiles), "profiles are required")
    for profile in profiles
        required(profile, ("id", "stage", "fpa_sha256", "bundle_sha256"), "profile")
        check(profile["id"] isa String && !isempty(profile["id"]), "profile id must be nonempty")
        check(integer(profile["stage"], "profile stage") > 0, "profile stage must be positive")
        sha(profile["fpa_sha256"], "profile FPA")
        sha(profile["bundle_sha256"], "profile bundle")
    end
    check(length(unique(p["id"] for p in profiles)) == length(profiles), "duplicate profiles")
    check(protocol["projection"]["rule"] == PROJECTION_RULE && protocol["projection"]["scope"] == PROJECTION_SCOPE,
          "protocol has a different projection rule or scope")
    metrics = protocol["metrics"]
    check(metrics isa AbstractVector && length(metrics) == length(METRICS) &&
          Set(row["name"] for row in metrics) == Set(METRICS), "protocol metric set differs")
    for row in metrics
        check((row["symbol"], row["julia_summary_field"], row["role"]) == METRIC_SPEC[row["name"]], "protocol metric definition or role differs")
    end
    for name in ("iid_samples", "independent_streams")
        check(protocol["assumptions"][name] isa Bool, "assumption $name must be boolean")
    end
    seed_lists(protocol)
    return protocol
end

function source_receipt(root, reference, protocol, engine)
    path = artifact(root, reference, "source receipt")
    receipt = read_toml(path)
    tagged(receipt, "distribution_source_receipt", "source receipt")
    required(receipt, ("status", "engine", "engine_identity_sha256", "extractor_sha256", "artifacts"), "source receipt")
    check(get(receipt, "status", nothing) == "validated" && receipt["engine"] == engine,
          "source receipt is not validated for this engine")
    expected = protocol["observation_sources"][engine]
    engine_sha = sha(expected["engine_identity_sha256"], "engine identity")
    extractor_sha = sha(expected["extractor_sha256"], "observation extractor (pending extractors block admission)")
    check(receipt["engine_identity_sha256"] == engine_sha && receipt["extractor_sha256"] == extractor_sha,
          "source/extractor identity differs from protocol")
    records = receipt["artifacts"]
    required_role = engine == "cpp" ? "engine_binary" : "julia_source_inventory"
    check(records isa AbstractVector && length(records) == 2 &&
          Set(row["role"] for row in records) == Set((required_role, "extractor")), "source artifact roles are incomplete")
    for row in records
        keys_exact(row, ("role", "path", "sha256"), "source artifact")
        record = Dict("path" => row["path"], "sha256" => row["sha256"])
        target = artifact(dirname(path), record, "source artifact")
        if row["role"] == "extractor"
            check(row["sha256"] == extractor_sha, "extractor artifact differs")
        elseif engine == "cpp"
            check(row["sha256"] == engine_sha == protocol["reference"]["binary_sha256"], "archived engine identity differs")
        else
            check(row["sha256"] == sha(expected["source_inventory_sha256"], "source inventory"), "source inventory artifact differs")
            inventory = read_toml(target)
            tagged(inventory, "julia_source_identity", "Julia source inventory")
            files = inventory["file_sha256"]
            check(files isa AbstractDict && !isempty(files), "source inventory is empty")
            lines = String[]
            for name in sort!(collect(keys(files)))
                relative_name(name, "source inventory")
                push!(lines, name * "\t" * sha(files[name], "source file") * "\n")
            end
            actual = bytes2hex(SHA.sha256(join(lines)))
            check(actual == engine_sha == inventory["engine_identity_sha256"], "canonical Julia source identity differs")
        end
    end
    return reference["sha256"]
end

function expected_repeats(protocol, phase, engine, seed, planned)
    if engine == "cpp"
        check(integer(protocol["reference"]["repeat_count"], "C++ repeat count") == 2, "two C++ captures are required")
        return 2
    end
    return seed in (first(planned), last(planned)) ? 2 : 1
end

function preflight(root, reference, protocol_sha256, profile, phase, engine, seed,
                   source_sha, observed, levels, repeat_count)
    path = artifact(root, reference, "preflight receipt")
    receipt = read_toml(path)
    tagged(receipt, "distribution_preflight_receipt", "preflight receipt")
    required(receipt, ("status", "fpa_sha256", "bundle_sha256", "source_receipt_sha256", "captures"), "preflight receipt")
    check(get(receipt, "status", nothing) == "validated", "preflight did not validate")
    identity(receipt, profile["id"], phase, engine, protocol_sha256; seed)
    check(integer(get(receipt, "stage", nothing), "preflight stage") == profile["stage"], "preflight stage differs")
    projection(receipt)
    if engine == "cpp"
        for key in ("topology_simplification", "geometry_simplification")
            check(integer(get(receipt, key, nothing), key) == 0, "C++ preflight must record explicit unsimplified modes")
        end
    end
    for key in ("fpa_sha256", "bundle_sha256")
        check(receipt[key] == profile[key], "preflight input identity differs: $key")
    end
    check(receipt["source_receipt_sha256"] == source_sha, "preflight source receipt differs")
    checked_metrics, checked_levels = metric_values(receipt)
    check(checked_metrics == observed && checked_levels == levels, "extracted observations differ from preflight")
    captures = receipt["captures"]
    check(captures isa AbstractVector && length(captures) == repeat_count, "wrong number of technical captures")
    ids = String[]
    raw_paths = String[]
    normalized = String[]
    for capture in captures
        required(capture, ("capture_id", "process_exitcode", "termsignal", "harness_exitcode", "raw", "normalized"), "capture")
        id = capture["capture_id"]
        check(id isa String && !isempty(id), "capture_id must be nonempty")
        push!(ids, id)
        exitcode = integer(capture["process_exitcode"], "capture exitcode")
        check(exitcode in (engine == "cpp" ? (0, 1) : (0,)), "capture process failed")
        check(integer(capture["termsignal"], "capture signal") == 0 &&
              integer(capture["harness_exitcode"], "capture harness status") == 0, "capture was interrupted or failed validation")
        push!(raw_paths, artifact(dirname(path), capture["raw"], "raw capture"))
        artifact(dirname(path), capture["normalized"], "normalized capture")
        push!(normalized, capture["normalized"]["sha256"])
    end
    check(length(unique(ids)) == length(ids) && length(unique(raw_paths)) == length(raw_paths), "technical captures reuse an identity or raw file")
    check(length(unique(normalized)) == 1, "technical repeats do not normalize identically")
    return (; ids, raw_paths, repeat_count)
end

function load_observations(path, protocol; protocol_sha256, expected=nothing)
    validate_protocol(protocol)
    data = read_toml(path)
    tagged(data, "distribution_observations", "observations")
    required(data, ("profile_id", "phase", "engine", "fpa_sha256", "bundle_sha256", "source_receipt", "observations"), "observations")
    profile_id, phase, engine = (data[key] for key in ("profile_id", "phase", "engine"))
    check(phase in PHASES && engine in ENGINES, "unknown observation phase or engine")
    check(phase != "holdout", "pending proposal cannot open holdout source/preflight artifacts")
    isnothing(expected) || check((profile_id, phase, engine) == expected, "cohort identity differs from index")
    profiles = filter(p -> p["id"] == profile_id, protocol["profiles"])
    check(length(profiles) == 1, "unknown observation profile")
    profile = only(profiles)
    identity(data, profile_id, phase, engine, protocol_sha256)
    check(integer(get(data, "stage", nothing), "cohort stage") == profile["stage"], "cohort stage differs")
    projection(data)
    for key in ("fpa_sha256", "bundle_sha256")
        check(data[key] == profile[key], "cohort input identity differs: $key")
    end
    root = dirname(abspath(path))
    source_sha = source_receipt(root, data["source_receipt"], protocol, engine)
    planned = seed_lists(protocol)[(phase, engine)]
    rows = data["observations"]
    check(rows isa AbstractVector, "observations must be an array")
    seen = Set{Int}()
    samples = Dict{Int,Any}()
    ids, raw_paths = String[], String[]
    for row in rows
        required(row, ("seed", "preflight_receipt"), "observation")
        seed = integer(row["seed"], "observation seed")
        check(seed in planned && !(seed in seen), "duplicate or unplanned observation seed")
        push!(seen, seed)
        observed, levels = metric_values(row)
        capture = preflight(root, row["preflight_receipt"], protocol_sha256, profile, phase, engine, seed,
                            source_sha, observed, levels, expected_repeats(protocol, phase, engine, seed, planned))
        append!(ids, capture.ids)
        append!(raw_paths, capture.raw_paths)
        samples[seed] = Dict("metrics" => observed, "exported_levels" => levels,
                             "technical_captures" => capture.repeat_count)
    end
    check(seen == Set(planned), "cohort has missing planned observations")
    check(length(unique(ids)) == length(ids) && length(unique(raw_paths)) == length(raw_paths), "cohort reuses captures across plants")
    return Dict{String,Any}("profile_id" => profile_id, "phase" => phase, "engine" => engine,
        "sha256" => digest(path), "samples" => samples, "source_receipt_sha256" => source_sha,
        "capture_ids" => ids, "raw_paths" => raw_paths)
end

function load_observations(path, protocol_path::AbstractString)
    return load_observations(path, read_toml(protocol_path); protocol_sha256=digest(protocol_path))
end

function evaluate_cohorts(protocol_path, index_path; phase=:calibration)
    selected_phase = string(phase)
    check(selected_phase in PHASES, "evaluate calibration or holdout explicitly")
    protocol = validate_protocol(read_toml(protocol_path))
    check(selected_phase != "holdout", "pending proposal cannot open holdout observations or index")
    protocol_sha = digest(protocol_path)
    index = read_toml(index_path)
    tagged(index, "distribution_observation_index", "observation index")
    required(index, ("protocol_sha256", "cohorts"), "observation index")
    check(index["protocol_sha256"] == protocol_sha, "observation index has a different protocol hash")
    planned = seed_lists(protocol)
    expected = Set((p["id"], selected_phase, engine) for p in protocol["profiles"] for engine in ENGINES)
    entries = Dict{Tuple{String,String,String},Any}()
    for row in index["cohorts"]
        keys_exact(row, ("profile_id", "phase", "engine", "path", "sha256"), "cohort index row")
        key = (row["profile_id"], row["phase"], row["engine"])
        check(key[1] in (p["id"] for p in protocol["profiles"]) && key[2] in PHASES && key[3] in ENGINES, "unknown indexed cohort")
        check(!haskey(entries, key), "duplicate indexed cohort")
        relative_name(row["path"], "cohort index")
        sha(row["sha256"], "cohort index")
        entries[key] = row
    end
    selected = Set(key for key in keys(entries) if key[2] == selected_phase)
    check(selected == expected, "index has missing selected cohorts")
    cohorts = Dict{Tuple{String,String,String},Any}()
    all_ids, all_raw = String[], String[]
    for key in sort!(collect(selected))
        entry = entries[key]
        record = Dict("path" => entry["path"], "sha256" => entry["sha256"])
        path = artifact(dirname(abspath(index_path)), record, "selected observations")
        cohort = load_observations(path, protocol; protocol_sha256=protocol_sha, expected=key)
        cohorts[key] = cohort
        append!(all_ids, cohort["capture_ids"])
        append!(all_raw, cohort["raw_paths"])
    end
    check(length(unique(all_ids)) == length(all_ids) && length(unique(all_raw)) == length(all_raw), "selected cohorts reuse capture identities or raw files")
    methods, assumptions = protocol["methods"], protocol["assumptions"]
    results = Dict{String,Any}[]
    for profile in protocol["profiles"]
        cpp = cohorts[(profile["id"], selected_phase, "cpp")]["samples"]
        julia = cohorts[(profile["id"], selected_phase, "julia")]["samples"]
        metric_results = Dict{String,Any}()
        for name in METRICS
            # Each value is one plant. Technical repeats never enter either array.
            cpp_values = [cpp[seed]["metrics"][name] for seed in planned[(selected_phase, "cpp")]]
            julia_values = [julia[seed]["metrics"][name] for seed in planned[(selected_phase, "julia")]]
            metric_results[name] = evaluate_metric(cpp_values, julia_values;
                alpha=methods["alpha_per_equivalence_test"],
                mean_ratio_bounds=(methods["mean_ratio_lower"], methods["mean_ratio_upper"]),
                cdf_margin=methods["max_population_cdf_distance"],
                quantile_ratio_bounds=(methods["quantile_ratio_lower"], methods["quantile_ratio_upper"]),
                probabilities=methods["quantile_probabilities"],
                iid_samples=assumptions["iid_samples"], independent_streams=assumptions["independent_streams"])
        end
        push!(results, Dict("profile_id" => profile["id"], "phase" => selected_phase,
            "n_cpp" => length(cpp), "n_julia" => length(julia), "metrics" => metric_results,
            "criteria_satisfied" => all(metric_results[name]["equivalent"] === true for name in REQUIRED_METRICS),
            "optional_metric" => "growth_cycle_count"))
    end
    return Dict{String,Any}("schema_version" => 1, "kind" => "distribution_validation_report",
        "protocol_sha256" => protocol_sha, "index_sha256" => digest(index_path), "phase" => selected_phase,
        "protocol_status" => protocol["status"], "scientific_acceptance" => false,
        "criteria_satisfied" => all(row["criteria_satisfied"] for row in results),
        "results" => results, "assumptions" => assumptions,
        "status" => "evaluated_pending_human_review", "simulation_started" => false,
        "scope" => "Unpaired, per-partition numerical engineering criteria on already extracted observations; pending proposals never confer scientific acceptance.",
        "limitations" => ["Upstream raw extraction and full bundle/runtime authentication are not repeated here.",
                          "Source inventories identify retained historical sources, not the current checkout or Julia environment.",
                          "C is optional; C by branching order and semantic axis states are not evaluated."])
end

function write_report(path, result; root=PACKAGE_ROOT)
    check(result["scientific_acceptance"] === false && result["simulation_started"] === false, "this writer accepts non-authorizing reports only")
    destination = abspath(path)
    check(!ispath(destination) && !islink(destination), "refusing to overwrite a report or input")
    check(isdir(dirname(destination)), "report parent must exist")
    resolved = joinpath(realpath(dirname(destination)), basename(destination))
    check(first(splitpath(relpath(resolved, realpath(root)))) == "..", "write reports outside the package")
    open(resolved, "w") do io
        TOML.print(io, result; sorted=true)
    end
    return resolved
end

function main(args=ARGS)
    options = Dict("--protocol" => DEFAULT_PROTOCOL, "--phase" => "calibration")
    seen = Set{String}()
    check(iseven(length(args)), "options require values")
    for i in 1:2:length(args)
        option = args[i]
        check(option in ("--protocol", "--index", "--phase", "--output") && !(option in seen), "unknown or repeated option; no execution mode exists")
        push!(seen, option)
        options[option] = args[i + 1]
    end
    check(haskey(options, "--index"), "--index is required")
    result = evaluate_cohorts(options["--protocol"], options["--index"]; phase=options["--phase"])
    haskey(options, "--output") && write_report(options["--output"], result)
    return result
end

end # module

if abspath(PROGRAM_FILE) == @__FILE__
    result = DistributionValidationEvaluation.main()
    @info "Distribution observations evaluated; scientific approval remains blocked" criteria_satisfied=result["criteria_satisfied"] scientific_acceptance=result["scientific_acceptance"]
end
