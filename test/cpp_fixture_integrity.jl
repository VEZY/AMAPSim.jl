module CppFixtureIntegrity

using SHA
using TOML

const SCHEMA_VERSION = 1
const FIXTURE_ROOT = joinpath(@__DIR__, "fixtures", "cpp_mechanisms")
const REPOSITORY_ROOT = normpath(joinpath(@__DIR__, ".."))
const GEOMETRY_ATOL = 1.0e-7
const GEOMETRY_RTOL = 1.0e-12
const GEOMETRY_VALUES = Set((
    "XX", "YY", "ZZ", "Dia", "length", "base_x", "base_y", "base_z",
    "tip_x", "tip_y", "tip_z", "diameter_bottom", "diameter_top",
))

file_sha256(path::AbstractString) = bytes2hex(sha256(read(path)))

function require_keys(value, required, optional, context)
    value isa AbstractDict || throw(ArgumentError("$context must be a table"))
    all(key -> key isa AbstractString, keys(value)) ||
        throw(ArgumentError("$context keys must be strings"))
    names = Set(String.(keys(value)))
    missing = setdiff(Set(required), names)
    unknown = setdiff(names, union(Set(required), Set(optional)))
    isempty(missing) || throw(ArgumentError("$context is missing fields: $(sort!(collect(missing)))"))
    isempty(unknown) || throw(ArgumentError("$context has unknown fields: $(sort!(collect(unknown)))"))
    return value
end

function require_sha256(value, context)
    value isa AbstractString && occursin(r"^[0-9a-f]{64}$", value) ||
        throw(ArgumentError("$context must be a lowercase SHA-256 digest"))
    return value
end

function require_nonempty_string(value, context)
    value isa AbstractString && !isempty(strip(value)) ||
        throw(ArgumentError("$context must be a nonempty string"))
    return value
end

function require_version(value, context)
    value isa Integer && !(value isa Bool) && value == SCHEMA_VERSION ||
        throw(ArgumentError("$context must be $SCHEMA_VERSION"))
    return value
end

function resolve_file(root, relative, context)
    require_nonempty_string(relative, context)
    occursin('\\', relative) && throw(ArgumentError("$context must use portable '/' separators"))
    (isabspath(relative) || occursin(r"^[A-Za-z]:", relative)) &&
        throw(ArgumentError("$context must be relative"))
    parts = split(relative, '/'; keepempty=true)
    any(part -> part in ("", ".", ".."), parts) &&
        throw(ArgumentError("$context must be a normalized relative path"))
    current = realpath(root)
    for part in parts
        current = joinpath(current, part)
        islink(current) && throw(ArgumentError("$context must not traverse a symbolic link"))
    end
    isfile(current) || throw(ArgumentError("$context does not name an existing file: $relative"))
    return current
end

function verified_file(root, record, context)
    require_keys(record, ("path", "sha256"), (), context)
    digest = require_sha256(record["sha256"], "$context.sha256")
    path = resolve_file(root, record["path"], "$context.path")
    filesize(path) > 0 || throw(ArgumentError("$context must not be empty"))
    file_sha256(path) == digest || throw(ArgumentError("$context hash mismatch"))
    return path
end

function string_set(value, context)
    value isa AbstractVector && all(item -> item isa AbstractString && !isempty(item), value) ||
        throw(ArgumentError("$context must be an array of nonempty strings"))
    length(unique(value)) == length(value) || throw(ArgumentError("$context contains duplicates"))
    return Set(String.(value))
end

function verified_tool(repository_root, record, context)
    require_keys(record, ("path", "sha256", "version"), (), context)
    require_nonempty_string(record["version"], "$context.version")
    return verified_file(
        repository_root,
        Dict("path" => record["path"], "sha256" => record["sha256"]),
        context,
    )
end

function validate_provenance(record)
    hashes = (
        "source_tree_sha256", "instrumented_source_tree_sha256",
        "build_manifest_sha256", "binary_sha256", "instrumentation_sha256",
    )
    require_keys(record, (hashes..., "compiler", "platform", "source_revision", "image_sha256"), (), "provenance")
    for field in hashes
        require_sha256(record[field], "provenance.$field")
    end
    record["source_tree_sha256"] != record["instrumented_source_tree_sha256"] ||
        throw(ArgumentError("provenance must distinguish original and instrumented source trees"))
    for field in ("compiler", "platform", "source_revision")
        require_nonempty_string(record[field], "provenance.$field")
    end
    record["image_sha256"] == "not_used" ||
        require_sha256(record["image_sha256"], "provenance.image_sha256")
    return nothing
end

function validate_rows(rows, declared, context; branches=false)
    rows isa AbstractVector || throw(ArgumentError("$context must be an array of records"))
    actual_fields = Set{String}()
    for (position, row) in enumerate(rows)
        row_context = "$context[$position]"
        require_keys(row, ("unavailable_fields", "not_applicable_fields"), Tuple(declared), row_context)
        unavailable = string_set(row["unavailable_fields"], "$row_context.unavailable_fields")
        not_applicable = string_set(row["not_applicable_fields"], "$row_context.not_applicable_fields")
        actual = setdiff(Set(String.(keys(row))), Set(("unavailable_fields", "not_applicable_fields")))
        isempty(intersect(actual, unavailable)) && isempty(intersect(actual, not_applicable)) &&
            isempty(intersect(unavailable, not_applicable)) ||
            throw(ArgumentError("$row_context confuses observed, unavailable, and not-applicable fields"))
        for field in ("record_kind", "event_index", "time", "axis_id")
            field in actual || throw(ArgumentError("$row_context requires observed $field"))
        end
        row["record_kind"] == (branches ? "branch_created" : "bud_event") ||
            throw(ArgumentError("$row_context has an unsupported record kind"))
        row["event_index"] isa Integer && !(row["event_index"] isa Bool) && row["event_index"] > 0 ||
            throw(ArgumentError("$row_context.event_index must be a positive integer"))
        row["axis_id"] isa Integer && !(row["axis_id"] isa Bool) && row["axis_id"] > 0 ||
            throw(ArgumentError("$row_context.axis_id must be a positive integer"))
        row["time"] isa Real && !(row["time"] isa Bool) && isfinite(row["time"]) ||
            throw(ArgumentError("$row_context.time must be finite"))
        !branches && row["event_index"] != position &&
            throw(ArgumentError("$row_context does not preserve contiguous event order"))
        union!(actual_fields, actual)
    end
    actual_fields == declared ||
        throw(ArgumentError("$context declared observables differ from the observed field union"))
    return nothing
end

function manifest_field_paths(table, prefix="")
    fields = Set{String}()
    for (name, value) in pairs(table)
        path = isempty(prefix) ? String(name) : "$prefix.$name"
        if value isa AbstractDict
            union!(fields, manifest_field_paths(value, path))
        elseif value isa AbstractVector && !isempty(value) && all(item -> item isa AbstractDict, value)
            for (position, item) in enumerate(value)
                union!(fields, manifest_field_paths(item, "$path[$position]"))
            end
        else
            push!(fields, path)
        end
    end
    return fields
end

function geometry_value_at_path(expected, path)
    require_nonempty_string(path, "known geometry difference.path")
    components = split(path, '.')
    length(components) > 2 && first(components) == "manifest" ||
        throw(ArgumentError("known differences must be under manifest geometry"))
    value = expected
    fields = String[]
    for component in components
        matched = match(r"^([A-Za-z_][A-Za-z0-9_]*)(\[[1-9][0-9]*\])*$", component)
        matched === nothing && throw(ArgumentError("known difference has a malformed observable path"))
        field = String(matched.captures[1])
        push!(fields, field)
        value isa AbstractDict && haskey(value, field) ||
            throw(ArgumentError("known difference must name an observed existing field"))
        value = value[field]
        for index_match in eachmatch(r"\[([1-9][0-9]*)\]", component)
            position = tryparse(Int, index_match.captures[1])
            value isa AbstractVector && position !== nothing && position <= length(value) ||
                throw(ArgumentError("known difference must not mask a missing organ or vector entry"))
            value = value[position]
        end
    end
    "geometry" in fields[2:(end - 1)] && last(fields) in GEOMETRY_VALUES ||
        throw(ArgumentError("known differences may cover geometry coordinates and dimensions only"))
    value isa AbstractFloat && isfinite(value) ||
        throw(ArgumentError("known geometry differences require observed finite floating values, never discrete counts"))
    return value
end

function known_geometry_differences(fixture, expected)
    haskey(fixture, "comparison") || return Dict{String,Any}[]
    comparison = require_keys(fixture["comparison"], ("known_geometry_differences",), (), "comparison")
    rows = comparison["known_geometry_differences"]
    rows isa AbstractVector || throw(ArgumentError("known geometry differences must be an array"))
    paths = String[]
    for row in rows
        require_keys(row, (
            "path", "min_absolute_difference", "max_absolute_difference", "source_cause", "tracking",
        ), (), "known geometry difference")
        geometry_value_at_path(expected, row["path"])
        minimum = row["min_absolute_difference"]
        maximum = row["max_absolute_difference"]
        all(value -> value isa Real && !(value isa Bool) && isfinite(value), (minimum, maximum)) &&
            minimum > GEOMETRY_ATOL && maximum >= minimum ||
            throw(ArgumentError("known difference bounds must be finite, above the protocol tolerance and ordered"))
        require_nonempty_string(row["source_cause"], "known geometry difference.source_cause")
        row["tracking"] == "PAR-4" || throw(ArgumentError("known geometry differences must remain tracked by PAR-4"))
        push!(paths, row["path"])
    end
    length(unique(paths)) == length(paths) || throw(ArgumentError("known geometry difference paths must be unique"))
    return rows
end

"""Require the exact declared geometric residuals and their bounded magnitudes."""
function validate_comparison(report, fixture, expected)
    known = known_geometry_differences(fixture, expected)
    differences = get(report, "mismatches", nothing)
    differences isa AbstractVector || throw(ArgumentError("comparison report must contain mismatches"))
    get(report, "geometry_absolute_tolerance_cm", nothing) == GEOMETRY_ATOL &&
        get(report, "geometry_relative_tolerance", nothing) == GEOMETRY_RTOL ||
        throw(ArgumentError("comparison must use the fixed geometry protocol tolerances"))
    observed_paths = String[]
    by_path = Dict(row["path"] => row for row in known)
    for difference in differences
        require_keys(difference, ("path", "expected", "actual"), (), "comparison mismatch")
        path = difference["path"]
        haskey(by_path, path) || throw(ArgumentError("comparison has an undeclared mismatch: $path"))
        wanted = geometry_value_at_path(expected, path)
        isequal(difference["expected"], wanted) ||
            throw(ArgumentError("comparison mismatch does not retain the C++ expected value"))
        actual = difference["actual"]
        actual isa Real && !(actual isa Bool) && isfinite(actual) ||
            throw(ArgumentError("a known geometry difference cannot mask unavailable data"))
        magnitude = abs(actual - wanted)
        bounds = by_path[path]
        bounds["min_absolute_difference"] <= magnitude <= bounds["max_absolute_difference"] ||
            throw(ArgumentError("known geometry difference exceeds its reviewed magnitude bounds"))
        push!(observed_paths, path)
    end
    length(unique(observed_paths)) == length(observed_paths) && Set(observed_paths) == Set(keys(by_path)) ||
        throw(ArgumentError("comparison must reproduce exactly the declared known-difference paths"))
    get(report, "all_equal", nothing) === isempty(differences) ||
        throw(ArgumentError("comparison equality status disagrees with its mismatches"))
    return (; known_difference_count=length(known))
end

function validate_expected(expected, fixture)
    require_keys(expected, ("schema_version", "case", "events", "branches", "manifest", "provenance"), (), "expected")
    require_version(expected["schema_version"], "expected.schema_version")
    scenario = require_keys(expected["case"], ("parameter_sha256", "stage", "seed"), (), "expected.case")
    scenario["parameter_sha256"] == fixture["input"]["sha256"] ||
        throw(ArgumentError("expected.case does not identify the fixture input"))
    scenario["stage"] isa Real && !(scenario["stage"] isa Bool) && isfinite(scenario["stage"]) && scenario["stage"] >= 0 ||
        throw(ArgumentError("expected.case.stage must be finite and nonnegative"))
    scenario["seed"] isa Integer && !(scenario["seed"] isa Bool) && scenario["seed"] >= 0 ||
        throw(ArgumentError("expected.case.seed must be a nonnegative integer"))
    provenance = expected["provenance"]
    provenance isa AbstractDict && get(provenance, "expected_data_origin", nothing) == "independent_cpp_observation" ||
        throw(ArgumentError("expected data must declare an independent C++ origin"))
    get(provenance, "capture_manifest_sha256", nothing) == fixture["producer_capture"]["sha256"] ||
        throw(ArgumentError("expected data does not identify the retained producer capture manifest"))
    raw_digest = get(provenance, "raw_capture_sha256", nothing)
    all(capture -> raw_digest == capture["sha256"], fixture["captures"]) ||
        throw(ArgumentError("expected data must identify both byte-identical raw captures"))
    observables = require_keys(fixture["observables"], ("event_fields", "branch_fields", "manifest_fields"), (), "observables")
    event_fields = string_set(observables["event_fields"], "observables.event_fields")
    branch_fields = string_set(observables["branch_fields"], "observables.branch_fields")
    manifest_fields = string_set(observables["manifest_fields"], "observables.manifest_fields")
    isempty(expected["events"]) && throw(ArgumentError("a mechanism fixture must observe at least one event"))
    validate_rows(expected["events"], event_fields, "expected.events")
    validate_rows(expected["branches"], branch_fields, "expected.branches"; branches=true)
    expected["manifest"] isa AbstractDict || throw(ArgumentError("expected.manifest must be a table"))
    manifest_field_paths(expected["manifest"]) == manifest_fields ||
        throw(ArgumentError("expected.manifest contains undeclared or missing observable fields"))
    for branch in expected["branches"]
        branch["event_index"] <= length(expected["events"]) ||
            throw(ArgumentError("expected branch names an unobserved event"))
    end
    known_geometry_differences(fixture, expected)
    return nothing
end

function validate_fixture(manifest_path, expected_case_name; repository_root=REPOSITORY_ROOT)
    fixture = TOML.parsefile(manifest_path)
    require_keys(fixture, (
        "schema_version", "case_name", "input_kind", "oracle_kind", "scope",
        "input", "expected", "producer", "extractor", "producer_capture", "provenance", "captures", "observables",
    ), ("comparison",), "fixture")
    require_version(fixture["schema_version"], "fixture.schema_version")
    fixture["case_name"] == expected_case_name || throw(ArgumentError("fixture case name differs from index"))
    fixture["input_kind"] == "authored_synthetic" || throw(ArgumentError("fixture input origin must be authored_synthetic"))
    fixture["oracle_kind"] == "native_cpp_instrumented_source" ||
        throw(ArgumentError("fixture oracle must be the instrumented C++ source implementation"))
    require_nonempty_string(fixture["scope"], "fixture.scope")
    case_root = dirname(manifest_path)
    input = require_keys(fixture["input"], ("path", "sha256", "format_version"), (), "input")
    input["format_version"] isa Integer && !(input["format_version"] isa Bool) && input["format_version"] == 2 ||
        throw(ArgumentError("input.format_version must be 2"))
    input_path = verified_file(case_root, Dict("path" => input["path"], "sha256" => input["sha256"]), "input")
    expected_record = require_keys(fixture["expected"], ("path", "sha256", "schema_version"), (), "expected file")
    require_version(expected_record["schema_version"], "expected file.schema_version")
    expected_path = verified_file(case_root, Dict("path" => expected_record["path"], "sha256" => expected_record["sha256"]), "expected file")
    # Retain the producer's exact JSON bytes for offline extractor replay. This
    # validator treats its recorded commands and original paths as opaque data.
    capture_manifest_path = verified_file(case_root, fixture["producer_capture"], "producer capture manifest")
    producer_path = verified_tool(repository_root, fixture["producer"], "producer")
    extractor_path = verified_tool(repository_root, fixture["extractor"], "extractor")
    producer_path != extractor_path || throw(ArgumentError("producer and independent extractor must be different files"))
    validate_provenance(fixture["provenance"])
    captures = fixture["captures"]
    captures isa AbstractVector && length(captures) == 2 ||
        throw(ArgumentError("fixture requires exactly two repeat captures"))
    captured_paths = String[]
    for (run_id, capture) in enumerate(captures)
        context = "captures[$run_id]"
        require_keys(capture, (
            "run_id", "path", "sha256", "normalized_sha256", "gaspp_exit_status",
            "harness_exit_status", "classification", "sanitizer_status",
        ), (), context)
        capture["run_id"] isa Integer && !(capture["run_id"] isa Bool) && capture["run_id"] == run_id ||
            throw(ArgumentError("$context must preserve repeat-run order"))
        capture["harness_exit_status"] === 0 || throw(ArgumentError("$context requires a successful validating harness"))
        status = capture["gaspp_exit_status"]
        status isa Integer && !(status isa Bool) && status in (0, 1) ||
            throw(ArgumentError("$context has an unsupported raw gaspp exit status"))
        classification = status == 1 ? "success_with_validated_status_1" : "success"
        capture["classification"] == classification || throw(ArgumentError("$context misclassifies the raw exit status"))
        capture["sanitizer_status"] in ("not_run", "clean", "diagnostics_present") ||
            throw(ArgumentError("$context must state sanitizer status without treating warnings as a pass"))
        require_sha256(capture["normalized_sha256"], "$context.normalized_sha256") == expected_record["sha256"] ||
            throw(ArgumentError("$context normalized output differs from the independent expectation"))
        push!(captured_paths, verified_file(case_root, Dict("path" => capture["path"], "sha256" => capture["sha256"]), context))
    end
    length(unique(captured_paths)) == 2 || throw(ArgumentError("repeat captures must name distinct raw files"))
    captures[1]["sha256"] == captures[2]["sha256"] ||
        throw(ArgumentError("repeat raw captures must be byte-identical"))
    length(unique((input_path, expected_path, capture_manifest_path, captured_paths...))) == 5 ||
        throw(ArgumentError("input, expectation, producer manifest, and raw captures must be distinct files"))
    validate_expected(TOML.parsefile(expected_path), fixture)
    return (; case_name=expected_case_name, files=[manifest_path, input_path, expected_path, capture_manifest_path, captured_paths...])
end

"""
    validate_ledger(root=FIXTURE_ROOT; repository_root=REPOSITORY_ROOT)

Validate the immutable independent-C++ fixture ledger without executing either
implementation or regenerating expectations. Hashes prove retained-byte identity;
capture/extraction independence is additionally established by the reviewed
producer, extractor and capture records, not inferred from a matching Julia run.
"""
function validate_ledger(root=FIXTURE_ROOT; repository_root=REPOSITORY_ROOT)
    isdir(root) || throw(ArgumentError("C++ fixture root must be a directory"))
    index_path = resolve_file(root, "index.toml", "fixture index")
    index = TOML.parsefile(index_path)
    require_keys(index, ("schema_version", "fixtures"), (), "fixture index")
    require_version(index["schema_version"], "fixture index.schema_version")
    rows = index["fixtures"]
    rows isa AbstractVector && !isempty(rows) || throw(ArgumentError("fixture index must contain cases"))
    names = String[]
    registered_paths = Set([index_path])
    for (position, row) in enumerate(rows)
        require_keys(row, ("case_name", "manifest", "manifest_sha256"), (), "fixtures[$position]")
        name = require_nonempty_string(row["case_name"], "case name")
        occursin(r"^[a-z0-9][a-z0-9_-]*$", name) || throw(ArgumentError("case name must be a portable lowercase identifier"))
        push!(names, name)
        manifest = verified_file(root, Dict("path" => row["manifest"], "sha256" => row["manifest_sha256"]), "fixture manifest")
        validated = validate_fixture(manifest, name; repository_root)
        union!(registered_paths, validated.files)
    end
    length(unique(names)) == length(names) || throw(ArgumentError("fixture index repeats a case name"))
    actual_paths = Set{String}()
    for (directory, directories, files) in walkdir(root; follow_symlinks=false)
        any(name -> islink(joinpath(directory, name)), directories) &&
            throw(ArgumentError("fixture tree must not contain symbolic directories"))
        for name in files
            path = joinpath(directory, name)
            islink(path) && throw(ArgumentError("fixture tree must not contain symbolic files"))
            push!(actual_paths, realpath(path))
        end
    end
    actual_paths == registered_paths || throw(ArgumentError("fixture tree contains unregistered or missing files"))
    return (; fixture_count=length(names), file_count=length(actual_paths), index_sha256=file_sha256(index_path))
end

end
