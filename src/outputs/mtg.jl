function _plant_io_format(path::AbstractString, format)
    if !isnothing(format)
        normalized = format isa Symbol ? format : Symbol(lowercase(String(format)))
        normalized == :mtg || throw(ArgumentError(
            "unsupported AMAPSim plant format :$normalized; currently only :mtg is writable",
        ))
        return normalized
    end
    extension = lowercase(splitext(path)[2])
    extension == ".mtg" && return :mtg
    isempty(extension) && throw(ArgumentError(
        "cannot infer plant format from a path without an extension; pass format=:mtg",
    ))
    throw(ArgumentError(
        "unsupported AMAPSim plant extension $extension; currently only .mtg is supported",
    ))
end

function _plant_root(root::Node)
    scene = MultiScaleTreeGraph.get_root(root)
    symbol(scene) == AMAPSIM_MTG_SYMBOLS.scene || throw(ArgumentError(
        "AMAPSim plant output must belong to a :Scene MTG",
    ))
    return scene
end

_plant_root(topology::AMAPSimTopology) = topology.scene

"""
    write_plant(path, topology; format=nothing, overwrite=false)

Write an AMAPSim topology to a supported architectural output. The format is
inferred from `path` unless supplied explicitly. MTG is the first supported
format and is delegated to MultiScaleTreeGraph.

The destination directory must already exist. Publication is atomic within
that directory, and an existing destination is preserved unless
`overwrite=true`.
"""
function write_plant(
    path::AbstractString,
    topology::Union{AMAPSimTopology,Node};
    format=nothing,
    overwrite::Bool=false,
)
    _plant_io_format(path, format)
    destination = abspath(path)
    parent_directory = dirname(destination)
    isdir(parent_directory) || throw(ArgumentError(
        "plant output directory does not exist: $parent_directory",
    ))
    ispath(destination) && !overwrite && throw(ArgumentError(
        "plant output already exists: $destination",
    ))
    root = _plant_root(topology)
    temporary_path, temporary_io = mktemp(parent_directory)
    close(temporary_io)
    published = false
    try
        MultiScaleTreeGraph.write_mtg(temporary_path, root)
        mv(temporary_path, destination; force=overwrite)
        published = true
    finally
        !published && ispath(temporary_path) && rm(temporary_path; force=true)
    end
    return destination
end

"""
    read_plant(path; format=nothing)

Read a supported AMAPSim architectural output and return its ordinary
MultiScaleTreeGraph root. MTG is currently the only supported format.
"""
function read_plant(path::AbstractString; format=nothing)
    _plant_io_format(path, format)
    isfile(path) || throw(ArgumentError("plant input does not exist: $(abspath(path))"))
    root = MultiScaleTreeGraph.read_mtg(path)
    return _plant_root(root)
end
