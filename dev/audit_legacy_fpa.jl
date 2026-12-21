module AMAPSimLegacyCorpusAudit

using AMAPSim
using SHA
using TOML

const SCHEMA_VERSION = 1
const RESOURCE_EXTENSIONS = Set([".cfg", ".dta", ".fca", ".smb", ".headeropf", ".xml", ".prg"])
const PARSER_SOURCES = (
    "src/parameters/types.jl",
    "src/parameters/interpolation.jl",
    "src/parameters/legacy_schema.jl",
    "src/parameters/legacy_fpa.jl",
)

_portable(path) = replace(String(path), '\\' => '/')
_digest(bytes) = bytes2hex(sha256(bytes))
_extension(path) = lowercase(basename(path)) in RESOURCE_EXTENSIONS ?
                   lowercase(basename(path)) : lowercase(splitext(path)[2])

function _decode(bytes)
    text = String(copy(bytes))
    return isvalid(text) ? (text, "utf8") :
           (join(Char.(bytes)), "byte_to_codepoint_fallback")
end

function _relative_file(root, path)
    isabspath(path) && throw(ArgumentError("the case-list path must be relative to the corpus"))
    relative = normpath(String(path))
    parts = splitpath(relative)
    any(==(".."), parts) && throw(ArgumentError("the case-list path must stay inside the corpus"))
    current = root
    for part in parts
        current = joinpath(current, part)
        islink(current) && throw(ArgumentError("the case-list path must not contain symbolic links"))
    end
    return joinpath(root, relative), _portable(relative)
end

function _canonical_output_location(path)
    absolute = abspath(path)
    ancestor = dirname(absolute)
    suffix = [basename(absolute)]
    while !(ispath(ancestor) || islink(ancestor))
        pushfirst!(suffix, basename(ancestor))
        ancestor = dirname(ancestor)
    end
    isdir(ancestor) || throw(ArgumentError("the report parent must be a directory"))
    return joinpath(realpath(ancestor), suffix...)
end

function _source_root(root)
    isdir(root) || throw(ArgumentError("corpus root must be an existing directory"))
    return realpath(root)
end

function _input_paths(root)
    paths = String[]
    # Prune before visiting a directory. Mutating the directory names
    # yielded by walkdir can desynchronize names and paths on Julia 1.13.
    pending = [root]
    while !isempty(pending)
        directory = pop!(pending)
        for name in readdir(directory)
            name in (".git", ".svn", ".hg") && continue
            path = joinpath(directory, name)
            if !islink(path) && isdir(path)
                push!(pending, path)
                continue
            end
            extension = _extension(name)
            (extension == ".fpa" || extension in RESOURCE_EXTENSIONS) || continue
            push!(paths, _portable(relpath(path, root)))
        end
    end
    return sort!(paths)
end

function _read_input(root, relative)
    path = joinpath(root, split(relative, '/')...)
    row = Dict{String,Any}("path" => relative, "extension" => _extension(relative))
    if islink(path)
        row["read_status"] = "symbolic_link_not_followed"
        return row, nothing
    end
    try
        bytes = read(path)
        row["read_status"] = "read"
        row["bytes"] = length(bytes)
        row["sha256"] = _digest(bytes)
        return row, bytes
    catch error
        error isa InterruptException && rethrow()
        row["read_status"] = "read_error"
        row["error_type"] = string(nameof(typeof(error)))
        row["error_message"] = replace(sprint(showerror, error), root => "<corpus>")
        return row, nothing
    end
end

function _provenance_summary(parameters)
    records = [parameters.legacy[index] for index in sort!(collect(keys(parameters.legacy)))]
    provenance = getproperty.(records, :provenance)
    return Dict{String,Any}(
        "record_count" => length(records),
        "scalar_count" => count(record -> record isa AMAPSim.ScalarParameter, records),
        "curve_count" => count(record -> record isa AMAPSim.ParameterCurve, records),
        "surface_count" => count(record -> record isa AMAPSim.ParameterSurface, records),
        "first_source_line" => minimum(record.line for record in provenance),
        "last_source_line" => maximum(record.line for record in provenance),
        "source_identity_consistent" => all(record -> record.source == parameters.source.path, provenance),
        "units" => sort!(unique(string(record.unit) for record in provenance)),
        "unresolved_unit_record_count" => count(record -> record.unit == :unresolved, provenance),
    )
end

_values(parameter::AMAPSim.ParameterCurve) = parameter.values
_values(parameter::AMAPSim.ParameterSurface) = reduce(vcat, _values.(parameter.curves); init=Float64[])

function _envelope(path, parameter)
    values = _values(parameter)
    return Dict{String,Any}(
        "parameter" => path,
        "legacy_index" => parameter.provenance.legacy_index,
        "legacy_name" => string(parameter.provenance.legacy_name),
        "source_line" => parameter.provenance.line,
        "unit" => string(parameter.provenance.unit),
        "minimum" => minimum(values),
        "maximum" => maximum(values),
    )
end

function _configured_mechanisms(parameters)
    axis = parameters.axis
    selected = (
        ("axis.topology.maximum_reiteration_order", axis.topology.maximum_reiteration_order),
        ("axis.topology.maximum_immediate_branching_order", axis.topology.maximum_immediate_branching_order),
        ("axis.topology.survival_probability", axis.topology.survival_probability),
        ("axis.topology.pruning_lag_after_axis_end", axis.topology.pruning_lag_after_axis_end),
        ("axis.topology.pruning_lag_after_axis_death", axis.topology.pruning_lag_after_axis_death),
        ("axis.topology.progressive_pruning_coefficient", axis.topology.progressive_pruning_coefficient),
        ("axis.growth.local_growth_rhythm", axis.growth.local_growth_rhythm),
        ("axis.growth.growth_unit_dormancy_probability", axis.growth.growth_unit_dormancy_probability),
        ("axis.growth.growth_unit_dormancy_duration", axis.growth.growth_unit_dormancy_duration),
        ("axis.growth.initial_polycyclism_probability", axis.growth.initial_polycyclism_probability),
        ("axis.geometry.insertion_type", axis.geometry.insertion_type),
    )
    return [_envelope(path, parameter) for (path, parameter) in selected]
end

function _audit_parameters(root, relative, listed_lines)
    row, bytes = _read_input(root, relative)
    parts = split(relative, '/')
    row["family"] = length(parts) > 1 ? first(parts) : ""
    row["case_list_lines"] = get(listed_lines, relative, Int[])
    row["simulation_status"] = "not_run"
    if bytes === nothing
        row["parse_status"] = "not_read"
        return row
    end
    text, encoding = _decode(bytes)
    row["text_decoding"] = encoding
    row["header"] = String(first(split(text, '\n'; limit=2)))
    matched = match(r"^#AMAPSIM parameter file Version\s+(\S+)\s*$", row["header"])
    row["declared_version"] = matched === nothing ? "unrecognized" : String(matched.captures[1])
    parameters = try
        AMAPSim.read_parameters(IOBuffer(bytes); source=relative)
    catch error
        error isa InterruptException && rethrow()
        row["parse_status"] = "parse_error"
        row["error_type"] = string(nameof(typeof(error)))
        if error isa AMAPSim.LegacyParameterError
            row["error_line"] = error.line
            row["error_field"] = string(error.field)
            row["error_message"] = error.message
        else
            row["error_message"] = replace(sprint(showerror, error), root => "<corpus>")
        end
        return row
    end
    row["parse_status"] = "parsed"
    row["source_sha256"] = parameters.source.sha256
    row["source_format"] = string(parameters.source.format)
    row["source_version"] = parameters.source.version
    row["plant_name"] = parameters.source.plant_name
    row["maximum_age"] = parameters.initialization.maximum_age
    row["initial_physiological_age"] = parameters.initialization.initial_physiological_age
    row["lateral_production_count"] = length(parameters.lateral_productions)
    row["provenance"] = _provenance_summary(parameters)
    row["configured_parameter_envelopes"] = _configured_mechanisms(parameters)
    row["lateral_productions"] = [Dict{String,Any}(
        "index" => index,
        "name" => lateral.name,
        "organ_symbol" => string(lateral.organ_symbol),
        "branching_models" => string.(collect(lateral.branching_models)),
        "nature" => _envelope("lateral_productions[$index].nature", lateral.global_parameters.nature),
    ) for (index, lateral) in enumerate(parameters.lateral_productions)]
    return row
end

function _case_list(root, list_path, discovered)
    absolute, relative = _relative_file(root, list_path)
    result = Dict{String,Any}(
        "path" => relative,
        "present" => isfile(absolute) || islink(absolute),
        "convention" => "FAMILY CODE AGE SEED -> FAMILY/FAMILY_CODE.fpa",
        "cases" => Dict{String,Any}[],
        "invalid_lines" => Dict{String,Any}[],
        "comparison_status" => "unavailable",
    )
    listed_lines = Dict{String,Vector{Int}}()
    result["present"] || return result, listed_lines
    source, bytes = _read_input(root, relative)
    merge!(result, source)
    bytes === nothing && return result, listed_lines
    text, encoding = _decode(bytes)
    result["text_decoding"] = encoding
    result["comparison_status"] = "compared"
    seen_cases = Dict{Tuple{String,Int,Int},Int}()
    for (line, raw) in enumerate(split(text, '\n'))
        content = strip(first(split(raw, '#'; limit=2)))
        isempty(content) && continue
        tokens = split(content)
        valid_tokens = length(tokens) == 4 && all(
            token -> occursin(r"^[A-Za-z0-9][A-Za-z0-9_.+-]*$", token) && token != "..",
            tokens[1:2],
        )
        age = length(tokens) == 4 ? tryparse(Int, tokens[3]) : nothing
        seed = length(tokens) == 4 ? tryparse(Int, tokens[4]) : nothing
        if !valid_tokens || age === nothing || seed === nothing || age < 0 || seed < 0
            push!(result["invalid_lines"], Dict{String,Any}(
                "line" => line,
                "text" => String(raw),
                "reason" => "expected FAMILY CODE nonnegative_integer_age nonnegative_integer_seed",
            ))
            continue
        end
        family, code = String.(tokens[1:2])
        path = "$family/$(family)_$code.fpa"
        identity = (path, age, seed)
        case = Dict{String,Any}(
            "line" => line,
            "family" => family,
            "code" => code,
            "age" => age,
            "seed" => seed,
            "path" => path,
            "file_present" => path in discovered,
            "first_identical_case_line" => get(seen_cases, identity, line),
        )
        get!(seen_cases, identity, line)
        push!(get!(listed_lines, path, Int[]), line)
        push!(result["cases"], case)
    end
    return result, listed_lines
end

function _source_evidence()
    package_root = pkgdir(AMAPSim)
    sources = Dict(path => _digest(read(joinpath(package_root, path))) for path in PARSER_SOURCES)
    return Dict{String,Any}(
        "julia_version" => string(VERSION),
        "amapsim_version" => string(pkgversion(AMAPSim)),
        "parser_source_sha256" => sources,
        "audit_script_sha256" => _digest(read(@__FILE__)),
    )
end

"""
    audit_corpus(root; list_path="ParamFilesList")

Read all `.fpa` files under an external corpus without changing them or running
simulations. The report uses relative paths and exact-byte SHA-256 identities.
Case-list entries are independent simulation declarations: reusing a file at
another age or seed is valid. Parameter envelopes describe configured values,
not exercised mechanisms. Resource files are hashed inventory only; CFG, SMB,
header-OPF and XML contents are not interpreted and absent optional sidecars do
not make an FPA unreadable. VCS metadata and symbolic links are not followed.
"""
function audit_corpus(root::AbstractString; list_path::AbstractString="ParamFilesList")
    corpus_root = _source_root(root)
    paths = _input_paths(corpus_root)
    parameter_paths = filter(path -> lowercase(splitext(path)[2]) == ".fpa", paths)
    cases, listed_lines = _case_list(corpus_root, list_path, Set(parameter_paths))
    files = [_audit_parameters(corpus_root, path, listed_lines) for path in parameter_paths]
    for case in cases["cases"]
        case["parse_status"] = case["file_present"] ?
                               files[findfirst(row -> row["path"] == case["path"], files)]["parse_status"] :
                               "missing_file"
    end
    resources = [first(_read_input(corpus_root, path)) for path in paths if !(path in parameter_paths)]
    listed_paths = Set(keys(listed_lines))
    missing = sort!(collect(setdiff(listed_paths, Set(parameter_paths))))
    unlisted = cases["comparison_status"] == "compared" ?
               sort!(collect(setdiff(Set(parameter_paths), listed_paths))) : String[]
    repeated = sort!([path for (path, lines) in listed_lines if length(lines) > 1])
    cases["missing_parameter_files"] = missing
    cases["unlisted_parameter_files"] = unlisted
    cases["repeated_parameter_files"] = repeated
    summary = Dict{String,Any}(
        "parameter_file_count" => length(files),
        "parsed_file_count" => count(row -> row["parse_status"] == "parsed", files),
        "parse_error_file_count" => count(row -> row["parse_status"] == "parse_error", files),
        "unread_file_count" => count(row -> row["parse_status"] == "not_read", files),
        "fallback_decoding_file_count" => count(row -> get(row, "text_decoding", "") == "byte_to_codepoint_fallback", files),
        "resource_file_count" => length(resources),
        "case_count" => length(cases["cases"]),
        "parsed_case_count" => count(case -> case["parse_status"] == "parsed", cases["cases"]),
        "unique_case_count" => length(Set((case["path"], case["age"], case["seed"]) for case in cases["cases"])),
        "listed_parameter_file_count" => length(listed_paths),
        "repeated_file_reference_count" => length(cases["cases"]) - length(listed_paths),
        "duplicate_case_count" => count(case -> case["first_identical_case_line"] != case["line"], cases["cases"]),
        "invalid_case_list_line_count" => length(cases["invalid_lines"]),
        "missing_listed_file_count" => length(missing),
        "unlisted_file_count" => length(unlisted),
    )
    return Dict{String,Any}(
        "schema_version" => SCHEMA_VERSION,
        "scope" => "parameter parsing and inventory only; no simulation or C++ parity claim",
        "resource_scope" => "hashed inventory only; resource references and contents are not validated",
        "resource_extensions" => sort!(collect(RESOURCE_EXTENSIONS)),
        "provenance" => _source_evidence(),
        "summary" => summary,
        "case_list" => cases,
        "parameter_files" => files,
        "resources" => resources,
    )
end

"""Write a deterministic sorted-key TOML report; refuse overwriting by default."""
function write_report(path::AbstractString, report; force::Bool=false)
    destination = abspath(path)
    (ispath(destination) || islink(destination)) && !force && throw(ArgumentError(
        "report already exists; use --force to replace it",
    ))
    mkpath(dirname(destination))
    temporary, io = mktemp(dirname(destination))
    try
        TOML.print(io, report; sorted=true)
        close(io)
        mv(temporary, destination; force)
    finally
        isopen(io) && close(io)
        isfile(temporary) && rm(temporary; force=true)
    end
    return destination
end

function main(args=ARGS)
    usage = "usage: dev/audit_legacy_fpa.jl CORPUS_ROOT --output REPORT.toml [--list RELATIVE_PATH] [--force]"
    isempty(args) && throw(ArgumentError(usage))
    root = first(args)
    output = nothing
    list_path = "ParamFilesList"
    force = false
    index = 2
    while index <= length(args)
        flag = args[index]
        if flag == "--force"
            force && throw(ArgumentError("--force may be supplied only once"))
            force = true
        elseif flag in ("--output", "--list")
            index += 1
            index <= length(args) || throw(ArgumentError(usage))
            value = args[index]
            startswith(value, "--") && throw(ArgumentError(usage))
            if flag == "--output"
                output === nothing || throw(ArgumentError("--output may be supplied only once"))
                output = value
            else
                list_path = value
            end
        else
            throw(ArgumentError(usage))
        end
        index += 1
    end
    output === nothing && throw(ArgumentError(usage))
    corpus_root = _source_root(root)
    output_relative = relpath(_canonical_output_location(output), corpus_root)
    first(splitpath(output_relative)) == ".." ||
        throw(ArgumentError("write the audit report outside the source corpus"))
    report = audit_corpus(root; list_path)
    write_report(output, report; force)
    summary = report["summary"]
    println("FPA audit: ", summary["parsed_file_count"], "/", summary["parameter_file_count"],
        " parsed; ", summary["case_count"], " listed cases; ", summary["missing_listed_file_count"],
        " missing files; ", summary["invalid_case_list_line_count"], " malformed list lines.")
    return report
end

end

if abspath(PROGRAM_FILE) == @__FILE__
    AMAPSimLegacyCorpusAudit.main()
end
