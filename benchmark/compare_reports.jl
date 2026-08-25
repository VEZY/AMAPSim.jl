module AMAPSimBenchmarkComparison

using SHA
using TOML

const REPORT_SCHEMA_VERSION = 1
const BUDGET_SCHEMA_VERSION = 1
const COMPARISON_SCHEMA_VERSION = 1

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
const COMPARABILITY_KEYS = Set(["require_clean_sources"])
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
const DEPENDENCY_SOURCES = ["MultiScaleTreeGraph", "PlantGeom", "PlantSimEngine"]
const BENCHMARK_MEASUREMENTS = Set(["time_ns", "memory_bytes", "allocations"])

_is_schema_version(value, expected) =
    value isa Integer && !(value isa Bool) && value == expected

_is_finite_real(value) = value isa Real && !(value isa Bool) && isfinite(value)

_is_sha256(value) =
    value isa AbstractString && occursin(r"^[0-9a-f]{64}$", value)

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

function _sha256_file(path::AbstractString)
    isfile(path) || throw(ArgumentError("file does not exist: $(abspath(path))"))
    return bytes2hex(open(SHA.sha256, path))
end

function _read_toml(path::AbstractString, context::AbstractString)
    isfile(path) || throw(ArgumentError("$context does not exist: $(abspath(path))"))
    try
        return TOML.parsefile(path)
    catch error
        message = sprint(showerror, error)
        throw(ArgumentError("could not parse $context $(abspath(path)): $message"))
    end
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
        occursin(r"^[0-9a-f]{40}$", signature["revision"]) || throw(
            ArgumentError("$context revision must be a lowercase 40-character Git hash"),
        )
    end
    return signature
end

function _require_comparable(baseline, candidate, require_clean_sources::Bool)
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

    for package in DEPENDENCY_SOURCES
        haskey(baseline["sources"], package) ||
            throw(ArgumentError("baseline.sources is missing $package"))
        haskey(candidate["sources"], package) ||
            throw(ArgumentError("candidate.sources is missing $package"))
        _source_signature(baseline["sources"][package], "baseline.sources.$package") ==
        _source_signature(candidate["sources"][package], "candidate.sources.$package") ||
            throw(ArgumentError("reports are not comparable: $package source state differs"))
    end

    if require_clean_sources
        for (label, report) in (("baseline", baseline), ("candidate", candidate))
            for package in ("AMAPSim", DEPENDENCY_SOURCES...)
                haskey(report["sources"], package) ||
                    throw(ArgumentError("$label.sources is missing $package"))
                signature = _source_signature(
                    report["sources"][package],
                    "$label.sources.$package",
                )
                signature["state"] == "clean" || throw(
                    ArgumentError(
                        "$label.sources.$package must be clean, got $(repr(signature["state"]))",
                    ),
                )
            end
        end
    end
    return nothing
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

function compare_reports(baseline, candidate, budget; baseline_sha256, candidate_sha256)
    _validate_report(baseline, "baseline")
    _validate_report(candidate, "candidate")
    _validate_budget(budget)
    budget["baseline_report_sha256"] == baseline_sha256 || throw(
        ArgumentError(
            "baseline report SHA-256 does not match the reviewed budget: $baseline_sha256",
        ),
    )
    _require_comparable(
        baseline,
        candidate,
        budget["comparability"]["require_clean_sources"],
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
        "require_clean_sources" => budget["comparability"]["require_clean_sources"],
        "benchmarks" => benchmark_results,
    )
end

function compare_report_files(
    baseline_path::AbstractString,
    candidate_path::AbstractString,
    budget_path::AbstractString,
)
    baseline_sha256 = _sha256_file(baseline_path)
    candidate_sha256 = _sha256_file(candidate_path)
    baseline = _read_toml(baseline_path, "baseline report")
    candidate = _read_toml(candidate_path, "candidate report")
    budget = _read_toml(budget_path, "budget")
    return compare_reports(
        baseline,
        candidate,
        budget;
        baseline_sha256,
        candidate_sha256,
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
