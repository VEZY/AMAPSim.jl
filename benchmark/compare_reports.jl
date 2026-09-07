module AMAPSimBenchmarkComparison

using SHA
using TOML

const REPORT_SCHEMA_VERSION = 1
const BUDGET_SCHEMA_VERSION = 2
const COMPARISON_SCHEMA_VERSION = 2

const REPORT_KEYS = Set([
    "schema_version",
    "metadata",
    "sources",
    "parameters",
    "workloads",
    "benchmarks",
])
const BUDGET_KEYS = Set([
    "schema_version",
    "baseline_report_sha256",
    "review_reference",
    "comparability",
    "benchmarks",
])
const COMPARABILITY_KEYS = Set(["require_clean_sources", "source_transitions"])
const SOURCE_TRANSITION_KEYS = Set(["baseline_revision", "candidate_revision"])
const LIMITS = Dict(
    "max_time_ratio" => (metric="time_ns", kind=:ratio),
    "max_memory_ratio" => (metric="memory_bytes", kind=:ratio),
    "max_allocations_ratio" => (metric="allocations", kind=:ratio),
    "max_time_ns" => (metric="time_ns", kind=:absolute),
    "max_memory_bytes" => (metric="memory_bytes", kind=:absolute),
    "max_allocations" => (metric="allocations", kind=:absolute),
)
const COMPARABLE_METADATA = [
    "julia_version",
    "kernel",
    "architecture",
    "cpu",
    "threads",
    "plantsimengine_version",
    "development_increment",
    "random_seed",
    "retained_outputs",
    "steps",
    "plants",
    "queue_events",
    "seconds",
    "samples",
    "coffee_leaf_enabled",
    "manifest_sha256",
]
const SOURCE_NAMES = (
    "AMAPSim",
    "MultiScaleTreeGraph",
    "PlantGeom",
    "PlantSimEngine",
)
const BENCHMARK_MEASUREMENTS = Set(["time_ns", "memory_bytes", "allocations"])

_is_schema_version(value, expected) =
    value isa Integer && !(value isa Bool) && value == expected

_is_finite_real(value) = value isa Real && !(value isa Bool) && isfinite(value)

_is_sha256(value) =
    value isa AbstractString && occursin(r"^[0-9a-f]{64}$", value)

_is_git_revision(value) =
    value isa AbstractString && occursin(r"^[0-9a-f]{40}$", value)

function _require_table(value, context::AbstractString)
    value isa AbstractDict || throw(ArgumentError("$context must be a table"))
    return value
end

function _require_exact_keys(table, expected, context::AbstractString)
    actual = Set(String.(keys(table)))
    missing = sort!(collect(setdiff(expected, actual)))
    unknown = sort!(collect(setdiff(actual, expected)))
    isempty(missing) ||
        throw(ArgumentError("$context is missing keys: $(join(missing, ", "))"))
    isempty(unknown) ||
        throw(ArgumentError("$context has unknown keys: $(join(unknown, ", "))"))
    return table
end

function _parse_toml_snapshot(bytes::Vector{UInt8}, context::AbstractString)
    sha256 = bytes2hex(SHA.sha256(bytes))
    try
        return (document=TOML.parse(String(bytes)), sha256=sha256)
    catch error
        message = sprint(showerror, error)
        throw(ArgumentError("could not parse $context: $message"))
    end
end

function _read_toml_snapshot(path::AbstractString, context::AbstractString)
    isfile(path) || throw(ArgumentError("$context does not exist: $(abspath(path))"))
    bytes = try
        read(path)
    catch error
        message = sprint(showerror, error)
        throw(ArgumentError("could not read $context $(abspath(path)): $message"))
    end
    return _parse_toml_snapshot(bytes, "$context $(abspath(path))")
end

function _validate_report(report, context::AbstractString)
    _require_table(report, context)
    _require_exact_keys(report, REPORT_KEYS, context)
    _is_schema_version(report["schema_version"], REPORT_SCHEMA_VERSION) || throw(
        ArgumentError(
            "$context schema_version must be $REPORT_SCHEMA_VERSION, " *
            "got $(repr(report["schema_version"]))",
        ),
    )
    for key in ("metadata", "sources", "parameters", "workloads", "benchmarks")
        _require_table(report[key], "$context.$key")
    end
    isempty(report["benchmarks"]) &&
        throw(ArgumentError("$context.benchmarks must not be empty"))
    for (name, measurements) in report["benchmarks"]
        _require_table(measurements, "$context.benchmarks.$name")
        _require_exact_keys(
            measurements,
            BENCHMARK_MEASUREMENTS,
            "$context.benchmarks.$name",
        )
        for metric in ("time_ns", "memory_bytes", "allocations")
            value = measurements[metric]
            if metric == "time_ns"
                _is_finite_real(value) && value >= 0 || throw(
                    ArgumentError(
                        "$context.benchmarks.$name.$metric must be finite and nonnegative",
                    ),
                )
            else
                value isa Integer && !(value isa Bool) && value >= 0 || throw(
                    ArgumentError(
                        "$context.benchmarks.$name.$metric must be a nonnegative integer",
                    ),
                )
            end
        end
    end
    return report
end

function _validate_budget(budget)
    _require_table(budget, "budget")
    _require_exact_keys(budget, BUDGET_KEYS, "budget")
    _is_schema_version(budget["schema_version"], BUDGET_SCHEMA_VERSION) || throw(
        ArgumentError(
            "budget schema_version must be $BUDGET_SCHEMA_VERSION, " *
            "got $(repr(budget["schema_version"]))",
        ),
    )
    baseline_sha256 = budget["baseline_report_sha256"]
    _is_sha256(baseline_sha256) || throw(
        ArgumentError("budget.baseline_report_sha256 must be a lowercase SHA-256 digest"),
    )
    review_reference = budget["review_reference"]
    review_reference isa AbstractString && !isempty(strip(review_reference)) ||
        throw(ArgumentError("budget.review_reference must be a nonempty string"))

    comparability = _require_table(budget["comparability"], "budget.comparability")
    _require_exact_keys(comparability, COMPARABILITY_KEYS, "budget.comparability")
    comparability["require_clean_sources"] isa Bool || throw(
        ArgumentError("budget.comparability.require_clean_sources must be true or false"),
    )
    source_transitions = _require_table(
        comparability["source_transitions"],
        "budget.comparability.source_transitions",
    )
    unknown_sources = sort!(collect(
        setdiff(Set(String.(keys(source_transitions))), Set(SOURCE_NAMES)),
    ))
    isempty(unknown_sources) || throw(
        ArgumentError(
            "budget.comparability.source_transitions has unknown sources: " *
            join(unknown_sources, ", "),
        ),
    )
    for (package, transition) in source_transitions
        context = "budget.comparability.source_transitions.$package"
        _require_table(transition, context)
        _require_exact_keys(transition, SOURCE_TRANSITION_KEYS, context)
        baseline_revision = transition["baseline_revision"]
        candidate_revision = transition["candidate_revision"]
        _is_git_revision(baseline_revision) || throw(
            ArgumentError("$context.baseline_revision must be a lowercase Git hash"),
        )
        _is_git_revision(candidate_revision) || throw(
            ArgumentError("$context.candidate_revision must be a lowercase Git hash"),
        )
        baseline_revision != candidate_revision || throw(
            ArgumentError("$context must declare two different revisions"),
        )
    end

    benchmarks = _require_table(budget["benchmarks"], "budget.benchmarks")
    isempty(benchmarks) && throw(ArgumentError("budget.benchmarks must not be empty"))
    allowed_limits = Set(keys(LIMITS))
    for (name, limits) in benchmarks
        _require_table(limits, "budget.benchmarks.$name")
        isempty(limits) &&
            throw(ArgumentError("budget.benchmarks.$name must declare at least one limit"))
        unknown = sort!(collect(setdiff(Set(String.(keys(limits))), allowed_limits)))
        isempty(unknown) || throw(
            ArgumentError(
                "budget.benchmarks.$name has unknown limits: $(join(unknown, ", "))",
            ),
        )
        for (limit_name, value) in limits
            specification = LIMITS[limit_name]
            if specification.kind === :ratio
                _is_finite_real(value) && value > 0 || throw(
                    ArgumentError(
                        "budget.benchmarks.$name.$limit_name must be positive and finite",
                    ),
                )
            else
                _is_finite_real(value) && value >= 0 || throw(
                    ArgumentError(
                        "budget.benchmarks.$name.$limit_name must be finite and nonnegative",
                    ),
                )
            end
        end
    end
    return budget
end

function _parameter_provenance(parameters, context::AbstractString)
    provenance = Dict{String,Dict{String,Any}}()
    for (name, metadata) in parameters
        _require_table(metadata, "$context.parameters.$name")
        haskey(metadata, "sha256") ||
            throw(ArgumentError("$context.parameters.$name is missing sha256"))
        digest = metadata["sha256"]
        _is_sha256(digest) || throw(
            ArgumentError(
                "$context.parameters.$name.sha256 must be a lowercase SHA-256 digest",
            ),
        )
        portable_metadata = Dict{String,Any}()
        for (key, value) in metadata
            portable_key = String(key)
            portable_key == "path" && continue
            portable_metadata[portable_key] = value
        end
        provenance[String(name)] = portable_metadata
    end
    return provenance
end

function _source_signature(source, context::AbstractString)
    _require_table(source, context)
    signature = Dict{String,Any}()
    for key in ("version", "revision", "state")
        haskey(source, key) || throw(ArgumentError("$context is missing $key"))
        source[key] isa AbstractString ||
            throw(ArgumentError("$context.$key must be a string"))
        signature[key] = source[key]
    end
    signature["state"] in ("clean", "dirty", "unavailable") || throw(
        ArgumentError(
            "$context.state must be clean, dirty, or unavailable, got $(repr(signature["state"]))",
        ),
    )
    if signature["state"] == "unavailable"
        signature["revision"] == "unavailable" || throw(
            ArgumentError("$context unavailable state requires an unavailable revision"),
        )
    else
        _is_git_revision(signature["revision"]) || throw(
            ArgumentError("$context revision must be a lowercase 40-character Git hash"),
        )
    end
    return signature
end

function _require_comparable(baseline, candidate, comparability)
    for key in COMPARABLE_METADATA
        haskey(baseline["metadata"], key) ||
            throw(ArgumentError("baseline.metadata is missing $key"))
        haskey(candidate["metadata"], key) ||
            throw(ArgumentError("candidate.metadata is missing $key"))
        baseline["metadata"][key] == candidate["metadata"][key] || throw(
            ArgumentError(
                "reports are not comparable: metadata.$key differs " *
                "($(repr(baseline["metadata"][key])) != " *
                "$(repr(candidate["metadata"][key])))",
            ),
        )
    end
    _is_sha256(baseline["metadata"]["manifest_sha256"]) ||
        throw(ArgumentError("baseline.metadata.manifest_sha256 is not a SHA-256 digest"))
    _is_sha256(candidate["metadata"]["manifest_sha256"]) ||
        throw(ArgumentError("candidate.metadata.manifest_sha256 is not a SHA-256 digest"))

    _parameter_provenance(baseline["parameters"], "baseline") ==
    _parameter_provenance(candidate["parameters"], "candidate") ||
        throw(
            ArgumentError(
                "reports are not comparable: parameter names, SHA-256 digests, " *
                "or effective provenance differ",
            ),
        )
    baseline["workloads"] == candidate["workloads"] ||
        throw(ArgumentError("reports are not comparable: deterministic workloads differ"))
    Set(keys(baseline["benchmarks"])) == Set(keys(candidate["benchmarks"])) ||
        throw(ArgumentError("reports are not comparable: benchmark names differ"))

    source_transitions = comparability["source_transitions"]
    transition_evidence = Dict{String,Any}()
    signatures = Dict{String,Any}()
    for package in SOURCE_NAMES
        haskey(baseline["sources"], package) ||
            throw(ArgumentError("baseline.sources is missing $package"))
        haskey(candidate["sources"], package) ||
            throw(ArgumentError("candidate.sources is missing $package"))
        baseline_signature =
            _source_signature(baseline["sources"][package], "baseline.sources.$package")
        candidate_signature =
            _source_signature(candidate["sources"][package], "candidate.sources.$package")
        signatures[package] = (baseline_signature, candidate_signature)

        if !haskey(source_transitions, package)
            baseline_signature == candidate_signature || throw(
                ArgumentError(
                    "reports are not comparable: undeclared $package source transition",
                ),
            )
            continue
        end

        transition = source_transitions[package]
        baseline_signature["version"] == candidate_signature["version"] || throw(
            ArgumentError(
                "reports are not comparable: declared $package source transition " *
                "changes package version",
            ),
        )
        transition_sources_are_clean =
            baseline_signature["state"] == "clean" &&
            candidate_signature["state"] == "clean"
        transition_sources_are_clean || throw(
            ArgumentError(
                "reports are not comparable: declared $package source transition " *
                "requires clean baseline and candidate sources",
            ),
        )
        baseline_signature["revision"] == transition["baseline_revision"] || throw(
            ArgumentError(
                "baseline.sources.$package.revision does not match the reviewed transition",
            ),
        )
        candidate_signature["revision"] == transition["candidate_revision"] || throw(
            ArgumentError(
                "candidate.sources.$package.revision does not match the reviewed transition",
            ),
        )
        transition_evidence[package] = Dict(
            "baseline" => baseline_signature,
            "candidate" => candidate_signature,
        )
    end

    if comparability["require_clean_sources"]
        for (label, signature_index) in (("baseline", 1), ("candidate", 2))
            for package in SOURCE_NAMES
                signature = signatures[package][signature_index]
                signature["state"] == "clean" || throw(
                    ArgumentError(
                        "$label.sources.$package must be clean, got $(repr(signature["state"]))",
                    ),
                )
            end
        end
    end
    return transition_evidence
end

function _limit_result(limit_name, limit, baseline_measurements, candidate_measurements)
    specification = LIMITS[limit_name]
    baseline_value = baseline_measurements[specification.metric]
    candidate_value = candidate_measurements[specification.metric]
    maximum_allowed = specification.kind === :ratio ? baseline_value * limit : limit
    result = Dict{String,Any}(
        "metric" => specification.metric,
        "baseline" => baseline_value,
        "candidate" => candidate_value,
        "limit" => limit,
        "maximum_allowed" => maximum_allowed,
        "passed" => candidate_value <= maximum_allowed,
    )
    if specification.kind === :ratio && baseline_value > 0
        result["observed_ratio"] = candidate_value / baseline_value
    end
    return result
end

"""
    compare_reports(baseline, candidate, budget; baseline_sha256,
                    candidate_sha256, budget_sha256)

Internal helper for already parsed documents and trusted SHA-256 metadata. It
does not bind those digests to the supplied dictionaries. Use
`compare_report_files` or `main` when producing comparison evidence from files;
those entry points hash and parse one in-memory snapshot of each input.
"""
function compare_reports(
    baseline,
    candidate,
    budget;
    baseline_sha256,
    candidate_sha256,
    budget_sha256,
)
    _validate_report(baseline, "baseline")
    _validate_report(candidate, "candidate")
    _validate_budget(budget)
    budget["baseline_report_sha256"] == baseline_sha256 || throw(
        ArgumentError(
            "baseline report SHA-256 does not match the reviewed budget: $baseline_sha256",
        ),
    )
    _is_sha256(candidate_sha256) ||
        throw(ArgumentError("candidate report SHA-256 is not a lowercase digest"))
    _is_sha256(budget_sha256) ||
        throw(ArgumentError("budget SHA-256 is not a lowercase digest"))
    source_transitions = _require_comparable(
        baseline,
        candidate,
        budget["comparability"],
    )

    benchmark_results = Dict{String,Any}()
    all_passed = true
    for name in sort!(collect(keys(budget["benchmarks"])); by=String)
        haskey(baseline["benchmarks"], name) ||
            throw(ArgumentError("reviewed benchmark is missing from baseline: $name"))
        haskey(candidate["benchmarks"], name) ||
            throw(ArgumentError("reviewed benchmark is missing from candidate: $name"))
        checks = Dict{String,Any}()
        for limit_name in sort!(collect(keys(budget["benchmarks"][name])); by=String)
            result = _limit_result(
                limit_name,
                budget["benchmarks"][name][limit_name],
                baseline["benchmarks"][name],
                candidate["benchmarks"][name],
            )
            checks[limit_name] = result
            all_passed &= result["passed"]
        end
        benchmark_results[name] = Dict(
            "passed" => all(check["passed"] for check in values(checks)),
            "checks" => checks,
        )
    end

    return Dict(
        "schema_version" => COMPARISON_SCHEMA_VERSION,
        "passed" => all_passed,
        "review_reference" => budget["review_reference"],
        "baseline_report_sha256" => baseline_sha256,
        "candidate_report_sha256" => candidate_sha256,
        "budget_sha256" => budget_sha256,
        "require_clean_sources" => budget["comparability"]["require_clean_sources"],
        "source_transitions" => source_transitions,
        "benchmarks" => benchmark_results,
    )
end

"""
    compare_report_files(baseline_path, candidate_path, budget_path)

Read each input file once, then compute its SHA-256 and parse its TOML from that
same byte snapshot. This is the file-backed comparison entry point for durable
evidence.
"""
function compare_report_files(
    baseline_path::AbstractString,
    candidate_path::AbstractString,
    budget_path::AbstractString,
)
    baseline = _read_toml_snapshot(baseline_path, "baseline report")
    candidate = _read_toml_snapshot(candidate_path, "candidate report")
    budget = _read_toml_snapshot(budget_path, "budget")
    return compare_reports(
        baseline.document,
        candidate.document,
        budget.document;
        baseline_sha256=baseline.sha256,
        candidate_sha256=candidate.sha256,
        budget_sha256=budget.sha256,
    )
end

function _write_comparison(comparison, output::AbstractString)
    if isempty(output)
        TOML.print(stdout, comparison; sorted=true)
        println()
        return nothing
    end
    destination = abspath(output)
    mkpath(dirname(destination))
    open(destination, "w") do io
        TOML.print(io, comparison; sorted=true)
    end
    return destination
end

function main(args=ARGS)
    length(args) in (3, 4) || throw(
        ArgumentError(
            "usage: compare_reports.jl BASELINE.toml CANDIDATE.toml BUDGET.toml [OUTPUT.toml]",
        ),
    )
    comparison = compare_report_files(args[1], args[2], args[3])
    _write_comparison(comparison, length(args) == 4 ? args[4] : "")
    return comparison["passed"] ? 0 : 1
end

end

if abspath(PROGRAM_FILE) == @__FILE__
    exit(AMAPSimBenchmarkComparison.main())
end
