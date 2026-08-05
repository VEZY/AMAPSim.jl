function _manifest_version(package_module)
    version = Base.pkgversion(package_module)
    return isnothing(version) ? "unknown" : string(version)
end

function _manifest_parameter_source(parameters::AMAPSimParameters)
    source = parameters.source
    return Dict{String,Any}(
        "path" => source.path,
        "sha256" => source.sha256,
        "format" => string(source.format),
        "version" => source.version,
        "plant_name" => source.plant_name,
    )
end

function _manifest_summary(plant_node)
    row = only(summary_table(plant_node))
    summary = Dict{String,Any}()
    for name in propertynames(row)
        value = getproperty(row, name)
        isnothing(value) || (summary[string(name)] = value)
    end
    return summary
end

const _MANIFEST_GEOMETRY_FIELDS = (
    "XX" => :tip_x,
    "YY" => :tip_y,
    "ZZ" => :tip_z,
    "Dia" => :top_width,
)

function _manifest_geometry_range(rows, field::Symbol)
    values = map(rows) do row
        value = getproperty(row, field)
        value isa Real && isfinite(value) || throw(ArgumentError(
            "geometry manifest field $field must contain finite real values",
        ))
        Float64(value)
    end
    return Dict{String,Any}(
        "minimum" => minimum(values),
        "maximum" => maximum(values),
    )
end

function _manifest_geometry(plant_node)
    rows = geometry_table(plant_node)
    ranges = Dict{String,Any}()
    if !isempty(rows)
        for (legacy_name, field) in _MANIFEST_GEOMETRY_FIELDS
            ranges[legacy_name] = _manifest_geometry_range(rows, field)
        end
    end
    return Dict{String,Any}(
        "complete_internode_rows" => length(rows),
        "incomplete_internode_rows" => 0,
        "ranges" => ranges,
    )
end

function _manifest_plant(plant; include_geometry::Bool=false)
    status = plant.status
    data = Dict{String,Any}(
        "plant_id" => node_id(status.node),
        "plant_index" => index(status.node),
        "development_increment" => status.development_increment,
        "development_time" => status.development_time,
        "processed_events" => status.processed_events,
        "last_event_id" => string(status.last_event_id),
        "event_trace_count" => length(status.event_trace),
        "summary" => _manifest_summary(status.node),
    )
    if !isnothing(status.random_seed)
        data["random_seed"] = string(status.random_seed)
    end
    if !isnothing(status.rng)
        data["rng_type"] = string(typeof(status.rng))
    end
    if status.amapsim_parameters isa AMAPSimParameters
        data["parameters"] = _manifest_parameter_source(status.amapsim_parameters)
    end
    if include_geometry
        data["geometry"] = _manifest_geometry(status.node)
    end
    return data
end

function _manifest_output_paths(outputs)
    paths = outputs isa AbstractString ? [String(outputs)] : String.(collect(outputs))
    absolute_paths = abspath.(paths)
    sort!(absolute_paths)
    length(unique(absolute_paths)) == length(absolute_paths) || throw(ArgumentError(
        "run manifest output paths must be unique",
    ))
    return absolute_paths
end

function _manifest_output(path)
    isfile(path) || throw(ArgumentError("manifest output does not exist: $path"))
    bytes = read(path)
    return Dict{String,Any}(
        "path" => path,
        "bytes" => length(bytes),
        "sha256" => bytes2hex(SHA.sha256(bytes)),
    )
end

"""
    run_manifest(model; outputs=(), include_geometry=false)

Build a deterministic, TOML-compatible provenance dictionary for an AMAPSim
PlantSimEngine model. It records Julia and package versions, per-plant seeds,
RNG and parameter identity, the current internal development values, event
counts, structural summaries, and optional hashes of already-written outputs.
Set `include_geometry=true` to additionally summarize the legacy-compatible
internode tip-coordinate and top-diameter ranges. Geometry must already have
been reconstructed for every internode in that case.

No wall-clock timestamp is included, so identical model state and output files
produce identical manifest data. The internal `development_time` value is
recorded as implementation provenance, not presented as a public stage or
calendar unit.
"""
function run_manifest(model; outputs=(), include_geometry::Bool=false)
    plants = collect(PlantSimEngine.model_objects(
        model;
        scale=AMAPSIM_MTG_SYMBOLS.plant,
    ))
    sort!(plants; by=plant -> node_id(plant.status.node))
    output_paths = _manifest_output_paths(outputs)
    return Dict{String,Any}(
        "schema_version" => 1,
        "generator" => "AMAPSim.jl",
        "julia_version" => string(VERSION),
        "packages" => Dict{String,Any}(
            "AMAPSim" => _manifest_version(AMAPSim),
            "MultiScaleTreeGraph" => _manifest_version(MultiScaleTreeGraph),
            "PlantGeom" => _manifest_version(PlantGeom),
            "PlantSimEngine" => _manifest_version(PlantSimEngine),
        ),
        "plants" => [
            _manifest_plant(plant; include_geometry)
            for plant in plants
        ],
        "outputs" => [_manifest_output(path) for path in output_paths],
    )
end

"""
    write_run_manifest(
        path,
        model;
        outputs=(),
        include_geometry=false,
        overwrite=false,
    )

Write [`run_manifest`](@ref) as TOML using atomic publication in the existing
destination directory. Existing files are preserved unless `overwrite=true`.
"""
function write_run_manifest(
    path::AbstractString,
    model;
    outputs=(),
    include_geometry::Bool=false,
    overwrite::Bool=false,
)
    destination = abspath(path)
    parent_directory = dirname(destination)
    isdir(parent_directory) || throw(ArgumentError(
        "run manifest directory does not exist: $parent_directory",
    ))
    ispath(destination) && !overwrite && throw(ArgumentError(
        "run manifest already exists: $destination",
    ))
    manifest = run_manifest(model; outputs, include_geometry)
    temporary_path, temporary_io = mktemp(parent_directory)
    published = false
    try
        TOML.print(temporary_io, manifest; sorted=true)
        close(temporary_io)
        mv(temporary_path, destination; force=overwrite)
        published = true
    finally
        isopen(temporary_io) && close(temporary_io)
        !published && ispath(temporary_path) && rm(temporary_path; force=true)
    end
    return destination
end
