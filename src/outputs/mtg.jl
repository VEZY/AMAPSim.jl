function _plant_io_format(path::AbstractString, format)
    if !isnothing(format)
        normalized = Symbol(lowercase(String(format)))
        normalized in (:mtg, :opf) || throw(ArgumentError(
            "unsupported AMAPSim plant format :$normalized; supported formats are :mtg and :opf",
        ))
        return normalized
    end
    extension = lowercase(splitext(path)[2])
    extension == ".mtg" && return :mtg
    extension == ".opf" && return :opf
    isempty(extension) && throw(ArgumentError(
        "cannot infer plant format from a path without an extension; pass format=:mtg or format=:opf",
    ))
    throw(ArgumentError(
        "unsupported AMAPSim plant extension $extension; supported extensions are .mtg and .opf",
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

@inline function _skip_native_mtg_attribute(name::Symbol)
    name in (
        :plantsimengine_status,
        :geometry,
        :ref_meshes,
        :source_topology_id,
        :description,
    ) && return true
    return startswith(String(name), "_scene_")
end

function _native_mtg_features(root::Node)
    discovered = MultiScaleTreeGraph.get_features(root)
    names = Symbol[]
    types = String[]
    positions = Dict{Symbol,Int}()
    for row in eachindex(discovered.NAME)
        name = Symbol(discovered.NAME[row])
        _skip_native_mtg_attribute(name) && continue
        feature_type = String(discovered.TYPE[row])
        position = get(positions, name, 0)
        if iszero(position)
            push!(names, name)
            push!(types, feature_type)
            positions[name] = length(names)
        elseif types[position] != feature_type
            Set((types[position], feature_type)) == Set(("INT", "REAL")) ||
                throw(ArgumentError(
                    "MTG attribute $name uses incompatible scalar types " *
                    "$(types[position]) and $feature_type",
                ))
            types[position] = "REAL"
        end
    end
    return MultiScaleTreeGraph.ColumnTable(
        Symbol[:NAME, :TYPE],
        AbstractVector[names, types],
    )
end

function _validate_opf_geometry(root::Node)
    missing_geometry = Int[]
    for node in traverse(root, identity)
        symbol(node) == AMAPSIM_MTG_SYMBOLS.internode || continue
        _is_runtime_scaffold(node) && continue
        PlantGeom.has_geometry(node) && continue
        push!(missing_geometry, node_id(node))
    end
    isempty(missing_geometry) && return nothing
    listed_ids = join(first(missing_geometry, min(length(missing_geometry), 8)), ", ")
    suffix = length(missing_geometry) > 8 ? ", ..." : ""
    throw(ArgumentError(
        "OPF output requires reconstructed geometry for every developed internode; " *
        "call build_geometry! before write_plant (missing node ids: $listed_ids$suffix)",
    ))
end

"""
    write_plant(path, topology; format=nothing, overwrite=false)

Write an AMAPSim topology to a supported architectural output. The format is
inferred from `path` unless supplied explicitly. MTG delegates the complete
architecture to MultiScaleTreeGraph. Standalone OPF 2.0 delegates embedded
geometry to PlantGeom and requires [`build_geometry!`](@ref) first.

Native MTG output retains scalar botanical, provenance, and reconstruction
attributes. Process-local PlantSimEngine status objects, scene caches, and
materialized geometry are omitted; mixed integer/real occurrences of one
feature are declared as `REAL` so simulated architectures remain readable.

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
    output_format = _plant_io_format(path, format)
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
        if output_format == :mtg
            MultiScaleTreeGraph.write_mtg(
                temporary_path,
                root,
                MultiScaleTreeGraph.get_classes(root),
                nothing,
                _native_mtg_features(root),
            )
        else
            _validate_opf_geometry(root)
            PlantGeom.write_opf(
                temporary_path,
                root;
                coordinate_scale=1.0,
            )
        end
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
MultiScaleTreeGraph root. Native MTG files preserve complete architectural
state. OPF 2.0 files restore the embedded mesh geometry through PlantGeom and
must contain the native AMAPSim `:Scene` hierarchy.
"""
function read_plant(path::AbstractString; format=nothing)
    input_format = _plant_io_format(path, format)
    isfile(path) || throw(ArgumentError("plant input does not exist: $(abspath(path))"))
    root = if input_format == :mtg
        MultiScaleTreeGraph.read_mtg(path)
    else
        PlantGeom.read_opf(path; coordinate_scale=1.0)
    end
    return _plant_root(root)
end
