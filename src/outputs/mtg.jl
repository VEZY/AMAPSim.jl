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

function _plant_schema_version(root::Node; context::AbstractString)
    attributes = MultiScaleTreeGraph.node_attributes(root)
    schema = get(attributes, :Schema, nothing)
    schema == _AMAPSIM_MTG_SCHEMA_NAME || throw(ArgumentError(
        "$context requires root Schema=\"$(_AMAPSIM_MTG_SCHEMA_NAME)\"; got $(repr(schema))",
    ))
    version = get(attributes, :SchemaVersion, nothing)
    version isa AbstractString || throw(ArgumentError(
        "$context requires a string root SchemaVersion; got $(repr(version))",
    ))
    return String(version)
end

function _unsupported_plant_schema(version::AbstractString, context::AbstractString)
    parsed = try
        VersionNumber(version)
    catch
        nothing
    end
    current = VersionNumber(_AMAPSIM_MTG_SCHEMA_VERSION)
    if !isnothing(parsed) && parsed > current
        throw(ArgumentError(
            "$context uses future AMAPSim MTG schema $version; this version supports $(_AMAPSIM_MTG_SCHEMA_VERSION)",
        ))
    end
    throw(ArgumentError(
        "$context uses unsupported AMAPSim MTG schema $version; supported input schemas are " *
        "$(_AMAPSIM_MTG_SCHEMA_VERSION) and explicit legacy normalization from " *
        "$(_AMAPSIM_LEGACY_MTG_SCHEMA_VERSION) or " *
        "$(_AMAPSIM_PREVIOUS_MTG_SCHEMA_VERSION)",
    ))
end

const _CANONICAL_IMPORTED_SYMBOL_ATTRIBUTES = (
    :OrganState,
    :OrganKind,
    :GeometryPrototype,
)

function _normalize_imported_symbol_attributes!(root::Node)
    for node in traverse(root, identity)
        attributes = MultiScaleTreeGraph.node_attributes(node)
        for name in _CANONICAL_IMPORTED_SYMBOL_ATTRIBUTES
            haskey(attributes, name) || continue
            value = attributes[name]
            (value === nothing || ismissing(value) || value isa Symbol) &&
                continue
            value isa AbstractString || throw(ArgumentError(
                "read_plant node $(node_id(node)) attribute $name must be a symbol or string; got $(repr(value))",
            ))
            attributes[name] = Symbol(value)
        end
    end
    return root
end

function _canonical_imported_plant(root::Node; normalize_legacy::Bool)
    version = _plant_schema_version(root; context="read_plant")
    if version == _AMAPSIM_MTG_SCHEMA_VERSION
        _normalize_imported_symbol_attributes!(root)
        validation = _canonical_validation_context(root; context="read_plant")
        isempty(validation.metamers) && return _validate_canonical_mtg(
            root;
            context="read_plant",
            validation_context=validation,
        )
        normalized = deepcopy(root)
        normalized_validation = _canonical_validation_context(
            normalized;
            context="read_plant",
        )
        aliases = _metamer_aliases(normalized_validation)
        _normalize_metamer_aliases!(normalized, aliases)
        _normalize_imported_symbol_attributes!(normalized)
        return _validate_canonical_mtg(normalized; context="read_plant")
    elseif version == _AMAPSIM_PREVIOUS_MTG_SCHEMA_VERSION
        normalize_legacy || throw(ArgumentError(
            "read_plant found historical AMAPSim MTG schema " *
            "$(_AMAPSIM_PREVIOUS_MTG_SCHEMA_VERSION); pass " *
            "normalize_legacy=true to rename developmental-site counts and " *
            "normalize axis and apical-meristem physiological-age fields",
        ))
        normalized = deepcopy(root)
        _normalize_previous_mtg!(normalized)
        _normalize_imported_symbol_attributes!(normalized)
        return _validate_canonical_mtg(normalized; context="read_plant")
    elseif version == _AMAPSIM_LEGACY_MTG_SCHEMA_VERSION
        normalize_legacy || throw(ArgumentError(
            "read_plant found legacy AMAPSim MTG schema " *
            "$(_AMAPSIM_LEGACY_MTG_SCHEMA_VERSION); pass normalize_legacy=true " *
            "to convert developmental TestSite nodes to canonical Phytomer topology",
        ))
        normalized = deepcopy(root)
        _normalize_legacy_mtg!(normalized)
        _normalize_imported_symbol_attributes!(normalized)
        return _validate_canonical_mtg(normalized; context="read_plant")
    else
        _unsupported_plant_schema(version, "read_plant")
    end
end

function _validate_writable_plant(root::Node)
    version = _plant_schema_version(root; context="write_plant")
    version == _AMAPSIM_MTG_SCHEMA_VERSION || throw(ArgumentError(
        "write_plant emits only canonical AMAPSim MTG schema " *
        "$(_AMAPSIM_MTG_SCHEMA_VERSION); normalize schema $version before writing",
    ))
    validation = _canonical_validation_context(root; context="write_plant")
    _validate_canonical_mtg(
        root;
        context="write_plant",
        validation_context=validation,
    )
    return validation
end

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

const _NATIVE_MTG_NODE_REFERENCE_ATTRIBUTES = (
    :InitializationBearerID,
    :BearerPhytomerID,
    :BearerAxisID,
    :BearerInternodeID,
    :BendingAxisID,
)

_native_mtg_preorder(root::Node) = _normalization_preorder(root)

function _native_mtg_serialized_reference_id(
    value,
    name::Symbol,
    node::Node,
    nodes,
    serialized_positions::Union{Nothing,Dict{Int,Int}},
)
    (value === nothing || ismissing(value)) && return value
    value isa Integer && !(value isa Bool) || throw(ArgumentError(
        "write_plant node $(node_id(node)) attribute $name must be an integer MTG node identifier",
    ))
    source_id = try
        Int(value)
    catch
        throw(ArgumentError(
            "write_plant node $(node_id(node)) attribute $name does not fit in Int",
        ))
    end
    source_id > 0 || throw(DomainError(
        source_id,
        "write_plant node $(node_id(node)) attribute $name must be positive",
    ))
    serialized_id = if isnothing(serialized_positions)
        source_id <= length(nodes) ? source_id : nothing
    else
        get(serialized_positions, source_id, nothing)
    end
    isnothing(serialized_id) && throw(ArgumentError(
        "write_plant node $(node_id(node)) attribute $name references absent MTG node $source_id",
    ))
    if name === :BendingAxisID &&
       symbol(nodes[serialized_id]) != AMAPSIM_MTG_SYMBOLS.axis
        throw(ArgumentError(
            "write_plant node $(node_id(node)) BendingAxisID $source_id does not reference an Axis",
        ))
    end
    return serialized_id
end

function _validate_native_mtg_serialized_references(
    nodes,
    serialized_positions::Union{Nothing,Dict{Int,Int}},
)
    for node in nodes
        attributes = MultiScaleTreeGraph.node_attributes(node)
        for name in _NATIVE_MTG_NODE_REFERENCE_ATTRIBUTES
            value = get(attributes, name, nothing)
            (value === nothing || ismissing(value)) && continue
            _native_mtg_serialized_reference_id(
                value,
                name,
                node,
                nodes,
                serialized_positions,
            )
        end
    end
    return nothing
end

function _native_mtg_feature_overrides(
    root::Node,
    features,
    nodes=_native_mtg_preorder(root),
)
    dense_preorder_ids = all(eachindex(nodes)) do serialized_id
        node_id(nodes[serialized_id]) == serialized_id
    end
    if dense_preorder_ids
        _validate_native_mtg_serialized_references(nodes, nothing)
        return nothing
    end

    serialized_positions = Dict{Int,Int}()
    sizehint!(serialized_positions, length(nodes))
    for (serialized_id, node) in enumerate(nodes)
        source_id = node_id(node)
        haskey(serialized_positions, source_id) && throw(ArgumentError(
            "write_plant requires unique MTG node IDs; node ID $source_id occurs more than once",
        ))
        serialized_positions[source_id] = serialized_id
    end

    feature_names = Set(Symbol.(features.NAME))
    overrides = Dict{Symbol,Vector{Union{Nothing,Missing,Int}}}()
    for name in _NATIVE_MTG_NODE_REFERENCE_ATTRIBUTES
        name in feature_names || continue
        overrides[name] = Vector{Union{Nothing,Missing,Int}}(undef, length(nodes))
    end

    for (serialized_id, node) in enumerate(nodes)
        attributes = MultiScaleTreeGraph.node_attributes(node)
        for name in _NATIVE_MTG_NODE_REFERENCE_ATTRIBUTES
            value = get(attributes, name, nothing)
            serialized_value = if value === nothing || ismissing(value)
                value
            else
                _native_mtg_serialized_reference_id(
                    value,
                    name,
                    node,
                    nodes,
                    serialized_positions,
                )
            end
            haskey(overrides, name) || continue
            overrides[name][serialized_id] = serialized_value
        end
    end

    # The former private-copy loop rejected any traversal that encountered a
    # child before its parent. Preserve that validation before opening a temp file.
    for (serialized_id, node) in enumerate(nodes)
        source_parent = parent(node)
        isnothing(source_parent) && continue
        source_parent_id = node_id(source_parent)
        parent_position = get(serialized_positions, source_parent_id, 0)
        0 < parent_position < serialized_id || throw(ArgumentError(
            "write_plant encountered MTG node $(node_id(node)) before its parent $source_parent_id",
        ))
    end

    return isempty(overrides) ? nothing : overrides
end

function _validate_opf_geometry(root::Node)
    missing_geometry = Int[]
    geometric_scaffolds = Int[]
    geometric_inactive_organs = Int[]
    for node in traverse(root, identity)
        node_symbol = symbol(node)
        node_symbol in (
            AMAPSIM_MTG_SYMBOLS.internode,
            AMAPSIM_MTG_SYMBOLS.leaf,
        ) || continue
        if node_symbol == AMAPSIM_MTG_SYMBOLS.internode &&
           _is_runtime_scaffold(node)
            PlantGeom.has_geometry(node) && push!(geometric_scaffolds, node_id(node))
            continue
        end
        if !organ_is_active(node)
            PlantGeom.has_geometry(node) && push!(
                geometric_inactive_organs,
                node_id(node),
            )
            continue
        end
        PlantGeom.has_geometry(node) && continue
        push!(missing_geometry, node_id(node))
    end
    if !isempty(geometric_scaffolds)
        listed_ids = join(
            first(geometric_scaffolds, min(length(geometric_scaffolds), 8)),
            ", ",
        )
        suffix = length(geometric_scaffolds) > 8 ? ", ..." : ""
        throw(ArgumentError(
            "OPF output refuses runtime scaffold internodes with materialized " *
            "geometry (node ids: $listed_ids$suffix); clear their :geometry " *
            "attributes and rebuild geometry with build_geometry! so runtime " *
            "scaffolds remain non-geometric",
        ))
    end
    if !isempty(geometric_inactive_organs)
        listed_ids = join(
            first(
                geometric_inactive_organs,
                min(length(geometric_inactive_organs), 8),
            ),
            ", ",
        )
        suffix = length(geometric_inactive_organs) > 8 ? ", ..." : ""
        throw(ArgumentError(
            "OPF output refuses inactive native organs with materialized " *
            "geometry (node ids: $listed_ids$suffix); rebuild geometry so " *
            "inactive organs remain in the topology without geometry",
        ))
    end
    isempty(missing_geometry) && return nothing
    listed_ids = join(first(missing_geometry, min(length(missing_geometry), 8)), ", ")
    suffix = length(missing_geometry) > 8 ? ", ..." : ""
    throw(ArgumentError(
        "OPF output requires reconstructed geometry for every developed native " *
        "Internode and Leaf; " *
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
The MTG text format assigns dense node IDs in depth-first serialization order.
When a live topology has different IDs, `write_plant` projects only topology-local
bearer and bending references onto that order while writing the original graph.
`SourceNodeID` and `EventID` remain provenance identifiers in their original
namespaces, and the live topology is never mutated by serialization.

The destination directory must already exist. Data are written to a temporary
file in that directory and then renamed into place; this is not a concurrent
writer coordination mechanism. An existing destination is preserved unless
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
    islink(destination) && throw(ArgumentError(
        "plant output destination cannot be a symbolic link: $destination",
    ))
    ispath(destination) && !isfile(destination) && throw(ArgumentError(
        "plant output destination must be a regular file: $destination",
    ))
    ispath(destination) && !overwrite && throw(ArgumentError(
        "plant output already exists: $destination",
    ))
    root = _plant_root(topology)
    validation = _validate_writable_plant(root)
    mtg_features = nothing
    mtg_feature_overrides = nothing
    if output_format == :mtg
        mtg_features = _native_mtg_features(root)
        mtg_feature_overrides = _native_mtg_feature_overrides(
            root,
            mtg_features,
            validation.nodes,
        )
    else
        _validate_opf_geometry(root)
    end
    temporary_path, temporary_io = mktemp(parent_directory)
    close(temporary_io)
    published = false
    try
        if output_format == :mtg
            if mtg_feature_overrides === nothing
                MultiScaleTreeGraph.write_mtg(
                    temporary_path,
                    root,
                    MultiScaleTreeGraph.get_classes(root),
                    nothing,
                    mtg_features,
                )
            else
                MultiScaleTreeGraph.write_mtg(
                    temporary_path,
                    root,
                    MultiScaleTreeGraph.get_classes(root),
                    nothing,
                    mtg_features;
                    feature_overrides=mtg_feature_overrides,
                )
            end
        else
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
    read_plant(path; format=nothing, normalize_legacy=false)

Read a supported AMAPSim architectural output and return its ordinary
MultiScaleTreeGraph root. Native MTG files preserve complete architectural
state. OPF 2.0 files restore the embedded mesh geometry through PlantGeom and
must contain the native AMAPSim `:Scene` hierarchy. Canonical schema v0.3 is
accepted directly. Schemas v0.1 and v0.2 are rejected unless
`normalize_legacy=true`. Version 0.1 developmental `TestSite` nodes are
normalized to canonical `Phytomer` topology; version 0.2 scope counts and
scale-dependent axis/bud physiological-age aliases are normalized to their
v0.3 fields. Failed and cycle-tail sites remain absent from the returned
topology but survive in `DevelopmentSiteCount`. `Metamer` is accepted only as
an input alias and is always normalized to the stable `Phytomer` spelling.
"""
function read_plant(
    path::AbstractString;
    format=nothing,
    normalize_legacy::Bool=false,
)
    input_format = _plant_io_format(path, format)
    isfile(path) || throw(ArgumentError("plant input does not exist: $(abspath(path))"))
    root = if input_format == :mtg
        MultiScaleTreeGraph.read_mtg(path)
    else
        PlantGeom.read_opf(path; coordinate_scale=1.0)
    end
    return _canonical_imported_plant(
        _plant_root(root);
        normalize_legacy,
    )
end

function _same_plant_file(source::AbstractString, destination::AbstractString)
    source_path = abspath(source)
    destination_path = abspath(destination)
    source_path == destination_path && return true
    ispath(source_path) && ispath(destination_path) || return false
    return Base.samefile(source_path, destination_path)
end

function _migration_plant_io_format(
    path::AbstractString,
    format,
    keyword::Symbol,
)
    resolved = _plant_io_format(path, format)
    isnothing(format) && return resolved
    isempty(splitext(path)[2]) && return resolved
    inferred = _plant_io_format(path, nothing)
    resolved == inferred || throw(ArgumentError(
        "$keyword=:$resolved conflicts with the format inferred from " *
        "$(abspath(path)): :$inferred",
    ))
    return resolved
end

"""
    migrate_plant(source, destination;
                  input_format=nothing,
                  output_format=nothing,
                  overwrite=false)

Read a supported AMAPSim plant file, normalize every supported historical
schema to the current canonical representation, and write a new file in the
same format through the transactional [`write_plant`](@ref) boundary.

The source is never modified. `source` and `destination` must identify
different files, including through symbolic links. Existing destinations are
preserved unless `overwrite=true`. Input and output formats are inferred from
recognized suffixes. An explicit `input_format` or `output_format` is required
for an extensionless path and must agree with a recognized suffix when one is
present; the two resolved formats must then match. Native MTG intentionally omits
materialized geometry, so direct MTG-to-OPF migration is rejected. For format
conversion, call [`read_plant`](@ref), reconstruct geometry when needed with
[`build_geometry!`](@ref), then call [`write_plant`](@ref). Future and
unsupported schemas are rejected by `read_plant`.

This function is the supported replacement for ad hoc
`read_plant(...; normalize_legacy=true)` followed by `write_plant(...)` scripts.
It migrates architectural files, not live PlantSimEngine runtime state.
"""
function migrate_plant(
    source::AbstractString,
    destination::AbstractString;
    input_format=nothing,
    output_format=nothing,
    overwrite::Bool=false,
)
    resolved_input_format = _migration_plant_io_format(
        source,
        input_format,
        :input_format,
    )
    resolved_output_format = _migration_plant_io_format(
        destination,
        output_format,
        :output_format,
    )
    resolved_input_format == resolved_output_format || throw(ArgumentError(
        "plant migration is format-preserving; resolved input format " *
        ":$resolved_input_format differs from output format " *
        ":$resolved_output_format; use read_plant, build_geometry! when " *
        "needed, and write_plant for format conversion",
    ))
    _same_plant_file(source, destination) && throw(ArgumentError(
        "plant migration source and destination must identify different files",
    ))
    root = read_plant(
        source;
        format=resolved_input_format,
        normalize_legacy=true,
    )
    return write_plant(
        destination,
        root;
        format=resolved_output_format,
        overwrite,
    )
end
