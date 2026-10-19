"""
Offline preparation of the proposed Rauh/Merisier distribution study.

This module imports no model, starts no process, and reads no ensemble outputs.
It validates a deliberately non-executable proposal and can write a TOML plan.
Run/include it through Kaimon, as required for Julia work in this repository.
"""
module DistributionValidationPreparation

using SHA
using TOML

export prepare_plan, validate_proposal, write_plan, dkw_penalty, main

const PACKAGE_ROOT = normpath(joinpath(@__DIR__, ".."))
const DEFAULT_PROTOCOL = joinpath(
    PACKAGE_ROOT, "reference", "legacy", "distributions", "proposed-v1", "protocol.toml",
)
const PROJECTION_RULE = "global_max_children_before_visibility_filter"
const PROJECTION_SCOPE = "unsimplified_topology"
const METRICS = Dict(
    "axis_count" => ("B", "legacy_mtg_axis_count", "required"),
    "element_count" => ("E", "legacy_mtg_element_count", "required"),
    "growth_unit_count" => ("U", "legacy_mtg_export_growth_unit_count", "required_after_projection_validation"),
    "zone_count" => ("Z", "legacy_mtg_export_zone_count", "required_after_projection_validation"),
    "growth_cycle_count" => ("C", "legacy_mtg_export_growth_cycle_count", "optional_not_confirmatory"),
)
const TOOL_PATHS = Set("reference/legacy/docker/" * name for name in (
    "run_case.py", "run_case.sh", "summarize_mtg.py", "audit_ensemble_provenance.py",
    "compare_ensembles.py", "compare_structures.py",
))
const FREEZE_GATES = Set((
    "source_and_projection_pinned", "uncertainty_evaluator_implemented_validated_pinned",
    "external_prior_seed_exposure_reviewed", "margins_and_budget_reviewed",
))

fail(message) = throw(ArgumentError(message))
check(condition, message) = condition || fail(message)
file_sha256(path) = bytes2hex(open(SHA.sha256, path))

function integer(value, context)
    check(value isa Integer && !(value isa Bool) && value >= 0, "$context must be a nonnegative integer")
    return Int(value)
end

function seeds(value, context; minimum=0)
    check(value isa AbstractVector, "$context must be an explicit array")
    result = [integer(item, "$context item") for item in value]
    check(length(result) >= minimum, "$context has too few seeds")
    check(length(unique(result)) == length(result), "$context contains duplicate seeds")
    return result
end

function pinned_file(root, relative, digest)
    check(relative isa String && !isempty(relative) && !isabspath(relative), "pin path must be repository relative")
    check(digest isa String && occursin(r"^[0-9a-f]{64}$", digest), "invalid SHA256 pin for $relative")
    candidate = normpath(joinpath(root, relative))
    check(isfile(candidate), "missing pinned file: $relative")
    resolved = realpath(candidate)
    inside = relpath(resolved, realpath(root))
    check(first(splitpath(inside)) != "..", "pin escapes repository: $relative")
    check(file_sha256(resolved) == digest, "SHA256 mismatch: $relative")
    return resolved
end

function observed_seeds(value)
    result = Int[]
    if value isa AbstractDict
        for (key, item) in value
            if key == "seed" || endswith(key, "_seed")
                if item isa Integer && !(item isa Bool)
                    push!(result, integer(item, key))
                elseif item isa String && !isempty(item) && isascii(item) && all(isdigit, item)
                    push!(result, parse(Int, item))
                end
            elseif endswith(key, "_seeds") && item isa AbstractVector
                for seed in item
                    if seed isa Integer && !(seed isa Bool)
                        push!(result, integer(seed, key))
                    elseif seed isa String && !isempty(seed) && isascii(seed) && all(isdigit, seed)
                        push!(result, parse(Int, seed))
                    end
                end
            end
            append!(result, observed_seeds(item))
        end
    elseif value isa AbstractVector
        for item in value
            append!(result, observed_seeds(item))
        end
    end
    return sort!(unique!(result))
end

"""Joint two-engine penalty from two one-sample DKW bounds and a union bound.

Only planning arithmetic; this function evaluates neither data nor equivalence.
"""
function dkw_penalty(n_cpp, n_julia; alpha=0.05)
    nc = integer(n_cpp, "n_cpp")
    nj = integer(n_julia, "n_julia")
    check(nc > 0 && nj > 0, "sample sizes must be positive")
    check(alpha isa Real && !(alpha isa Bool) && isfinite(alpha) && 0 < alpha < 1, "alpha must lie in (0,1)")
    return sqrt(log(4 / alpha) / (2nc)) + sqrt(log(4 / alpha) / (2nj))
end

function validate_proposal(proposal; root=PACKAGE_ROOT, protocol_sha256="not_supplied", mode=:plan)
    check(mode in (:plan, :check), "only plan/check modes exist; execution and freeze are forbidden")
    check(proposal["schema_version"] === 1, "unsupported schema")
    check(proposal["status"] == "proposed_not_frozen", "planner accepts proposed_not_frozen only")
    for key in ("execution_allowed", "freeze_allowed", "holdout_generated")
        check(proposal[key] === false, "$key must be false")
    end
    separation = proposal["separation"]
    check(separation["cross_engine_seed_identity_required"] === false, "paired engine sampling is not supported")
    partitions = Dict((phase, engine) => seeds(
        separation["$(phase)_$(engine)_seeds"], "$(phase)_$(engine)_seeds"; minimum=2,
    ) for phase in ("calibration", "holdout") for engine in ("cpp", "julia"))
    for engine in ("cpp", "julia")
        check(length(partitions[("calibration", engine)]) == integer(separation["calibration_count_per_profile_per_engine"], "calibration count") == 32, "proposal requires 32 calibration seeds per engine")
        check(length(partitions[("holdout", engine)]) == integer(separation["holdout_count_per_profile_per_engine"], "holdout count") == 512, "proposal requires 512 holdout seeds per engine")
    end
    planned_seeds = vcat(values(partitions)...)
    check(length(unique(planned_seeds)) == length(planned_seeds), "phase/engine seed lists must all be disjoint")

    prior = proposal["prior_observations"]
    check(prior["external_exposure_review_completed"] === false, "external exposure review remains a freeze blocker in this draft")
    reserved = seeds(prior["reserved_seeds"], "reserved_seeds")
    known = seeds(prior["manual_reserved_seeds"], "manual_reserved_seeds")
    history_paths = Set{String}()
    check(!isempty(prior["files"]), "bounded prior-observation inventory is required")
    for row in prior["files"]
        path = row["path"]
        check(!(path in history_paths), "duplicate history pin: $path")
        push!(history_paths, path)
        actual = observed_seeds(TOML.parsefile(pinned_file(root, path, row["sha256"])))
        declared = seeds(row["seeds"], "$path seeds")
        check(sort(declared) == actual, "prior seed inventory mismatch: $path")
        append!(known, actual)
    end
    check(sort(reserved) == sort(unique(known)), "reserved_seeds must equal inventoried and manual reserves")
    check(isempty(intersect(planned_seeds, reserved)), "planned seeds overlap previously reserved seeds")

    reference = proposal["reference"]
    check(reference["engine"] == "archived-linux-amd64-gaspp", "source and archived engine cohorts cannot be pooled")
    contract = TOML.parsefile(pinned_file(root, reference["contract_path"], reference["contract_sha256"]))
    for (key, original) in (
        "binary_sha256" => "reference_binary_sha256", "image_id" => "reference_image_id",
        "runtime_sha256" => "reference_runtime_sha256", "producer_sha256" => "producer_sha256",
        "wrapper_sha256" => "wrapper_sha256",
    )
        check(reference[key] == contract[original], "historical reference pin differs: $key")
    end
    for key in ("topology_simplification", "geometry_simplification")
        check(integer(reference[key], key) == 0, "$key must explicitly be zero")
    end
    check(reference["output_modes"] == ["linetree", "opf", "mtg"], "output modes differ from pinned closure")
    check(integer(reference["repeat_count"], "repeat_count") == 2, "both legacy captures are required")

    tools_seen = Set{String}()
    for pin in proposal["tool_pins"]
        check(!(pin["path"] in tools_seen), "duplicate tool pin")
        push!(tools_seen, pin["path"])
        pinned_file(root, pin["path"], pin["sha256"])
        if endswith(pin["path"], "/run_case.py")
            check(pin["sha256"] == reference["producer_sha256"], "producer identity mismatch")
        elseif endswith(pin["path"], "/run_case.sh")
            check(pin["sha256"] == reference["wrapper_sha256"], "wrapper identity mismatch")
        end
    end
    check(tools_seen == TOOL_PATHS, "incomplete or unsupported tool inventory")

    profiles = proposal["profiles"]
    check(length(profiles) == 2 && Set(p["id"] for p in profiles) == Set(("rauh_age14", "merisier_age20")), "both fixed profiles are required")
    for profile in profiles
        template = TOML.parsefile(pinned_file(root, profile["template_path"], profile["template_sha256"]))
        matching = filter(c -> c["case_name"] == profile["contract_case_name"], contract["cases"])
        check(length(matching) == 1, "profile not uniquely declared by historical contract")
        original = only(matching)
        check(profile["parameter_changes_allowed"] === false, "parameter changes are forbidden")
        check(integer(profile["stage"], "stage") == template["age"] == original["stage"], "stage differs from fixed profile")
        check(template["case_name"] == original["case_name"], "template case differs")
        for key in ("fpa_sha256", "bundle_sha256")
            check(profile[key] == original[key], "profile $key differs from fixed contract")
        end
        check(profile["template_sha256"] == original["definition_sha256"], "template pin differs from historical definition")
        for key in ("topology_simplification", "geometry_simplification")
            check(integer(template[key], key) == 0, "template is not explicitly unsimplified")
        end
        check(template["output_modes"] == reference["output_modes"], "template output modes differ")
    end

    gates = proposal["freeze_gates"]
    check(length(gates) == length(FREEZE_GATES) && Set(g["id"] for g in gates) == FREEZE_GATES, "freeze gates incomplete")
    for gate in gates
        check(gate["resolved"] isa Bool, "freeze gate state must be Boolean")
        if gate["id"] != "source_and_projection_pinned"
            check(gate["resolved"] === false, "non-source freeze gates remain unresolved in this proposal")
        end
    end
    source_ready = only(g["resolved"] for g in gates if g["id"] == "source_and_projection_pinned")
    projection = proposal["projection"]
    check(projection["rule"] == PROJECTION_RULE && projection["scope"] == PROJECTION_SCOPE, "wrong observation projection contract")
    check(projection["source_paths"] == ["src/outputs/tables.jl", "src/outputs/manifest.jl"], "unexpected provisional source inventory")
    check(projection["source_commit"] == "pending" || occursin(r"^[0-9a-f]{40}$", projection["source_commit"]), "source commit must be pending or a full commit digest")
    source_pins = projection["source_file_sha256"]
    check(Set(keys(source_pins)) == Set(projection["source_paths"]), "projection source pins incomplete")
    for (path, digest) in source_pins
        pinned_file(root, path, digest)
    end
    historical_context = Dict{String,Any}[]
    if projection["validation_receipt_sha256"] != "pending"
        receipt = TOML.parsefile(pinned_file(root, projection["validation_receipt_path"], projection["validation_receipt_sha256"]))
        check(receipt["completed"] === true, "projection validation receipt is not completed")
        for (path, digest) in receipt["file_sha256"]
            check(!startswith(path, "reference/legacy/distributions/"), "projection receipt must not depend on this distribution proposal")
            if path == "test/Manifest-v1.13.toml"
                # This ignored file records the original run's Julia environment.
                # A fresh clone or another supported Julia version need not have it.
                # Keep the historical hash, without treating a local copy as evidence.
                check(digest isa String && occursin(r"^[0-9a-f]{64}$", digest), "invalid historical environment digest")
                push!(historical_context, Dict(
                    "path" => path, "sha256" => digest, "required_locally" => false,
                    "verification" => "pinned_receipt_context_not_a_local_identity_requirement",
                ))
                continue
            end
            pinned_file(root, path, digest)
        end
        for (path, digest) in source_pins
            check(get(receipt["file_sha256"], path, nothing) == digest, "projection receipt/source pin mismatch")
        end
    else
        check(!source_ready, "source gate cannot resolve without a pinned validation receipt")
    end
    check(!source_ready || projection["source_commit"] != "pending", "source gate cannot resolve without a source commit")
    live_sources = [Dict("path" => path, "sha256" => source_pins[path], "pin_status" => (source_ready ? "pinned_source_and_receipt" : "pinned_files_gate_unresolved")) for path in projection["source_paths"]]
    metric_names = String[]
    for metric in proposal["metrics"]
        name = metric["name"]
        check(haskey(METRICS, name) && !(name in metric_names), "unsupported or duplicate metric")
        push!(metric_names, name)
        check((metric["symbol"], metric["julia_summary_field"], metric["role"]) == METRICS[name], "metric count basis or role differs: $name")
        check(metric["checks"] == ["mean_ratio", "population_cdf_distance", "quantile_ratios"], "metric gates differ")
    end
    check(Set(metric_names) == Set(keys(METRICS)), "missing metric declaration")
    methods = proposal["methods"]
    check(methods["margins_reviewed"] === false, "margin review remains pending")
    check(methods["uncertainty_implementation_sha256"] == "pending" && methods["uncertainty_validation_receipt_sha256"] == "pending", "future evaluator requires a separate frozen protocol")
    for (key, expected) in (
        "confidence_level_per_metric" => 0.95, "alpha_per_equivalence_test" => 0.05,
        "mean_ratio_lower" => 0.95, "mean_ratio_upper" => 1.05,
        "quantile_ratio_lower" => 0.9, "quantile_ratio_upper" => 1.1,
        "max_population_cdf_distance" => 0.2,
    )
        value = methods[key]
        check(value isa Real && !(value isa Bool) && isfinite(value) && value == expected, "proposed method value differs: $key")
    end
    check(methods["quantile_probabilities"] == [0.1, 0.5, 0.9], "quantile probabilities differ")
    budget = proposal["budget"]
    check(budget["approved"] === false, "resource review remains pending")
    n = length(profiles) * (length(partitions[("calibration", "cpp")]) + length(partitions[("holdout", "cpp")]))
    expected_budget = Dict("profile_count" => 2, "logical_samples_per_engine" => n,
        "legacy_invocations" => 2n, "julia_primary_invocations" => n,
        "julia_extra_repeat_invocations" => 8, "planned_total_invocations" => 3n + 8)
    for (key, expected) in expected_budget
        check(integer(budget[key], key) == expected, "budget arithmetic differs: $key")
    end

    cohorts = Dict{String,Any}[]
    jobs = Dict{String,Any}[]
    for profile in profiles, phase in ("calibration", "holdout"), engine in ("cpp", "julia")
        seed_list = partitions[(phase, engine)]
        repeated = engine == "julia" ? [first(seed_list), last(seed_list)] : copy(seed_list)
        push!(cohorts, Dict(
            "profile" => profile["id"], "stage" => profile["stage"], "phase" => phase,
            "engine" => engine, "seeds" => copy(seed_list), "repeat_seeds" => repeated,
            "execution_allowed" => false,
        ))
        for seed in seed_list
            push!(jobs, Dict(
                "profile" => profile["id"], "stage" => profile["stage"], "phase" => phase,
                "engine" => engine, "seed" => seed,
                "repeat_count" => (seed in repeated ? 2 : 1), "execution_allowed" => false,
            ))
        end
    end
    check(sum(job["repeat_count"] for job in jobs) == expected_budget["planned_total_invocations"], "job plan budget differs")
    return Dict{String,Any}(
        "schema_version" => 1, "protocol_id" => proposal["protocol_id"],
        "protocol_sha256" => protocol_sha256, "status" => "valid_proposal_execution_blocked",
        "execution_allowed" => false, "freeze_allowed" => false, "results_evaluated" => false,
        "prior_metadata_files_verified" => length(history_paths), "reserved_seeds" => sort(reserved),
        "blockers" => sort!([g["id"] for g in gates if !g["resolved"]]), "budget" => expected_budget,
        "cohorts" => cohorts, "jobs" => jobs, "current_source_observations" => live_sources,
        "historical_run_context" => historical_context,
        "dkw_planning" => [Dict("n_per_engine" => count, "uncertainty_penalty" => dkw_penalty(count, count)) for count in (128, 256, 512, 1024)],
        "limitations" => ["No live private bundle/runtime authentication", "No simulation or ensemble output read", "No uncertainty evaluator or acceptance result", "Bounded prior metadata inventory; external exposure review pending"],
    )
end

function prepare_plan(protocol_path=DEFAULT_PROTOCOL; root=PACKAGE_ROOT, mode=:plan)
    return validate_proposal(TOML.parsefile(protocol_path); root, mode, protocol_sha256=file_sha256(protocol_path))
end

function write_plan(path, plan; root=PACKAGE_ROOT)
    check(plan["execution_allowed"] === false && plan["freeze_allowed"] === false && plan["results_evaluated"] === false, "only blocked plans may be written")
    destination = abspath(path)
    check(!ispath(destination) && !islink(destination), "refusing to overwrite an existing path")
    check(isdir(dirname(destination)), "output parent must already exist")
    # Resolve the existing parent before testing containment, including symlinks.
    resolved = joinpath(realpath(dirname(destination)), basename(destination))
    package_root = realpath(root)
    relative = relpath(resolved, package_root)
    inside = first(splitpath(relative)) != ".."
    check(!inside, "write the derived plan outside the package to preserve source and fixtures")
    open(resolved, "w") do io
        TOML.print(io, plan; sorted=true)
    end
    return resolved
end

function main(args=ARGS)
    protocol = DEFAULT_PROTOCOL
    mode = :plan
    output = nothing
    index = 1
    while index <= length(args)
        option = args[index]
        check(option in ("--protocol", "--mode", "--output"), "unknown option $option; execution/freeze are not supported")
        check(index < length(args), "missing value for $option")
        value = args[index + 1]
        if option == "--protocol"
            protocol = value
        elseif option == "--mode"
            check(value in ("plan", "check"), "only plan/check modes exist")
            mode = Symbol(value)
        else
            output = value
        end
        index += 2
    end
    check(mode != :check || isnothing(output), "check mode does not write output")
    plan = prepare_plan(protocol; mode)
    if !isnothing(output)
        write_plan(output, plan)
    end
    return plan
end

end # module

if abspath(PROGRAM_FILE) == @__FILE__
    result = DistributionValidationPreparation.main()
    @info "Distribution proposal checked; execution remains blocked" status=result["status"] blockers=result["blockers"]
end
