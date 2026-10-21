module FixtureIntegrity

using SHA
using TOML

const SCHEMA_VERSION = 1
const FIXTURE_ROOT = normpath(joinpath(@__DIR__, "fixtures"))
const INDEX_PATH = joinpath(FIXTURE_ROOT, "index.toml")
const COHORT_ROOT_FILES = ("README.md", "index.toml")

file_sha256(path::AbstractString) = open(path, "r") do io
    bytes2hex(sha256(io))
end

canonical_relative(path::AbstractString, root::AbstractString=FIXTURE_ROOT) =
    replace(relpath(path, root), '\\' => '/')

function resolve_fixture_path(
    root::AbstractString,
    relative,
    context::AbstractString,
)
    relative isa AbstractString || error("$context must be a string")
    isempty(relative) && error("$context must not be empty")
    isabspath(relative) && error("$context must be relative")
    resolved = normpath(joinpath(root, relative))
    isfile(resolved) || error("$context does not resolve to a file: $relative")
    within = relpath(realpath(resolved), realpath(root))
    (within == ".." || startswith(within, ".." * string(Base.Filesystem.path_separator))) &&
        error("$context escapes the fixture directory")
    return resolved
end

function require_sha256(value, context::AbstractString)
    value isa AbstractString && occursin(r"^[0-9a-f]{64}$", value) ||
        error("$context must be a lowercase SHA-256 digest")
    return value
end

function fixture_files(root::AbstractString=FIXTURE_ROOT)
    # This schema owns the root metadata and the complete historical reference/
    # subtree. Independently owned sibling corpora must not silently expand
    # this historical ledger's scope.
    files = String[]
    for name in readdir(root)
        path = joinpath(root, name)
        isfile(path) && push!(files, path)
    end
    reference_root = joinpath(root, "reference")
    isdir(reference_root) || error("historical fixture reference directory is missing")
    for (directory, _, names) in walkdir(reference_root)
        for name in names
            path = joinpath(directory, name)
            isfile(path) && push!(files, path)
        end
    end
    sort!(files; by=path -> canonical_relative(path, root))
    return files
end

function file_records(root::AbstractString=FIXTURE_ROOT)
    return [
        Dict(
            "path" => canonical_relative(path, root),
            "sha256" => file_sha256(path),
            "size_bytes" => filesize(path),
        ) for path in fixture_files(root)
    ]
end

function validate_ledger(root::AbstractString=FIXTURE_ROOT)
    index_path = joinpath(root, "index.toml")
    index = TOML.parsefile(index_path)
    get(index, "schema_version", nothing) == SCHEMA_VERSION ||
        error("fixture index schema_version must be $SCHEMA_VERSION")
    rows = get(index, "fixtures", nothing)
    rows isa Vector && !isempty(rows) || error("fixture index must contain fixtures")

    case_names = String[]
    registered_reference_paths = Set{String}()
    for (row_index, row) in enumerate(rows)
        row isa AbstractDict || error("fixtures[$row_index] must be a table")
        case_name = get(row, "case_name", nothing)
        case_name isa AbstractString && !isempty(case_name) ||
            error("fixtures[$row_index].case_name must be a non-empty string")
        push!(case_names, case_name)

        classification = get(row, "classification", nothing)
        classification in ("synthetic", "private_reference") ||
            error("fixtures[$row_index] has unsupported classification")
        manifest_path = resolve_fixture_path(
            root,
            get(row, "manifest", nothing),
            "fixtures[$row_index].manifest",
        )
        manifest_hash = require_sha256(
            get(row, "manifest_sha256", nothing),
            "fixtures[$row_index].manifest_sha256",
        )
        file_sha256(manifest_path) == manifest_hash ||
            error("fixture manifest hash mismatch for $case_name")

        manifest = TOML.parsefile(manifest_path)
        get(manifest, "fixture_schema_version", nothing) == SCHEMA_VERSION ||
            error("$case_name fixture_schema_version must be $SCHEMA_VERSION")
        get(manifest, "case_name", nothing) == case_name ||
            error("fixture case_name does not match index for $case_name")
        get(manifest, "classification", nothing) == classification ||
            error("fixture classification does not match index for $case_name")
        get(manifest, "private_reference", nothing) ==
            (classification == "private_reference") ||
            error("fixture private_reference flag is inconsistent for $case_name")

        provenance = get(manifest, "provenance", nothing)
        provenance isa AbstractDict || error("$case_name must define provenance")
        if classification == "synthetic"
            get(manifest, "biological_interpretation", nothing) ==
                "algorithmic_only_not_calibrated" ||
                error("synthetic fixture $case_name must retain its scientific limitation")
            get(provenance, "source_kind", nothing) == "authored_synthetic" ||
                error("synthetic fixture $case_name must be authored_synthetic")
            get(provenance, "legacy_capture", nothing) == "not_applicable" ||
                error("synthetic fixture $case_name must not claim a legacy capture")
            get(provenance, "gaspp_binary", nothing) == "not_used" ||
                error("synthetic fixture $case_name must not use gaspp")
            get(provenance, "container_image", nothing) == "not_used" ||
                error("synthetic fixture $case_name must not use a container")
            get(provenance, "redistribution", nothing) == "MIT_repository_fixture" ||
                error("synthetic fixture $case_name must retain MIT redistribution metadata")
        end

        case_root = dirname(manifest_path)
        parameter_path = resolve_fixture_path(
            case_root,
            get(manifest, "parameter_file", nothing),
            "$case_name.parameter_file",
        )
        expected_path = resolve_fixture_path(
            case_root,
            get(manifest, "expected_file", nothing),
            "$case_name.expected_file",
        )
        parameter_hash = require_sha256(
            get(manifest, "parameter_sha256", nothing),
            "$case_name.parameter_sha256",
        )
        expected_hash = require_sha256(
            get(manifest, "expected_sha256", nothing),
            "$case_name.expected_sha256",
        )
        file_sha256(parameter_path) == parameter_hash ||
            error("parameter hash mismatch for $case_name")
        file_sha256(expected_path) == expected_hash ||
            error("expected-output hash mismatch for $case_name")

        union!(
            registered_reference_paths,
            (
                canonical_relative(manifest_path, root),
                canonical_relative(parameter_path, root),
                canonical_relative(expected_path, root),
            ),
        )
    end

    length(unique(case_names)) == length(case_names) ||
        error("fixture index contains duplicate case names")
    actual_paths = Set(record["path"] for record in file_records(root))
    registered_paths = union(Set(COHORT_ROOT_FILES), registered_reference_paths)
    actual_paths == registered_paths || error(
        "historical fixture files differ from root metadata and the files registered by index and manifests",
    )

    return (
        fixture_count=length(rows),
        index_sha256=file_sha256(index_path),
        file_count=length(file_records(root)),
    )
end

function snapshot(root::AbstractString=FIXTURE_ROOT)
    ledger = validate_ledger(root)
    return Dict(
        "schema_version" => SCHEMA_VERSION,
        "generator" => "test/fixture_integrity.jl",
        "julia_version" => string(VERSION),
        "kernel" => string(Sys.KERNEL),
        "architecture" => string(Sys.ARCH),
        "threads" => Threads.nthreads(),
        "fixture_count" => ledger.fixture_count,
        "fixture_index_sha256" => ledger.index_sha256,
        "files" => file_records(root),
    )
end

function write_snapshot(path::AbstractString; root::AbstractString=FIXTURE_ROOT)
    destination = abspath(path)
    within = relpath(destination, root)
    if within != ".." &&
       !startswith(within, ".." * string(Base.Filesystem.path_separator))
        error("fixture snapshots must be written outside the immutable fixture tree")
    end
    mkpath(dirname(destination))
    temporary, io = mktemp(dirname(destination))
    try
        TOML.print(io, snapshot(root); sorted=true)
        close(io)
        mv(temporary, destination; force=true)
    finally
        isopen(io) && close(io)
        isfile(temporary) && rm(temporary; force=true)
    end
    return destination
end

function verify_snapshot(path::AbstractString; root::AbstractString=FIXTURE_ROOT)
    recorded = TOML.parsefile(path)
    get(recorded, "schema_version", nothing) == SCHEMA_VERSION ||
        error("fixture snapshot schema_version must be $SCHEMA_VERSION")
    get(recorded, "generator", nothing) == "test/fixture_integrity.jl" ||
        error("unsupported fixture snapshot generator")
    current = snapshot(root)
    for field in ("fixture_count", "fixture_index_sha256", "files")
        get(recorded, field, nothing) == current[field] ||
            error("fixture snapshot mismatch in $field")
    end
    return current
end

function main(args=ARGS)
    if length(args) == 1 && only(args) == "check"
        report = validate_ledger()
        println(
            "Validated $(report.fixture_count) immutable fixtures, " *
            "$(report.file_count) files, index SHA-256 $(report.index_sha256)",
        )
        return nothing
    elseif length(args) == 2 && first(args) == "snapshot"
        path = write_snapshot(last(args))
        println("Wrote immutable fixture snapshot to $path")
        return nothing
    elseif length(args) == 2 && first(args) == "verify"
        report = verify_snapshot(last(args))
        fixture_count = report["fixture_count"]
        println("Verified $fixture_count fixtures remain byte-for-byte unchanged")
        return nothing
    end
    error("usage: fixture_integrity.jl check | snapshot PATH | verify PATH")
end

end

if abspath(PROGRAM_FILE) == @__FILE__
    FixtureIntegrity.main()
end
