function _manifest_version(package_module)
    version = Base.pkgversion(package_module)
    return isnothing(version) ? "unknown" : string(version)
end

function _manifest_production(index, production)
    record = Dict{String,Any}(
        "lateral_production_index" => index,
        "name" => production.name,
        "organ_symbol" => string(production.organ_symbol),
    )
    if !isempty(production.by_initial_age)
        record["by_initial_age"] = Dict(
            string(age) => string(role) for (age, role) in production.by_initial_age
        )
    end
    return record
end

function _manifest_parameter_source(parameters::AMAPSimParameters)
    source = parameters.source
    record = Dict{String,Any}(
        "path" => source.path,
        "sha256" => source.sha256,
        "format" => string(source.format),
        "version" => source.version,
        "plant_name" => source.plant_name,
        "effective_lateral_productions" => [
            _manifest_production(i, p) for (i, p) in enumerate(parameters.lateral_productions)
        ],
    )
    if source.drawings !== nothing
        record["drawings"] = Dict("path" => source.drawings.path, "sha256" => source.drawings.sha256)
    end
    return record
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

function _manifest_geometry_value(row, field::Symbol)
    value = getproperty(row, field)
    value isa Real && isfinite(value) || throw(ArgumentError(
        "geometry manifest field $field must contain finite real values",
    ))
    return Float64(value)
end

function _manifest_geometry_range(rows, field::Symbol)
    values = map(row -> _manifest_geometry_value(row, field), rows)
    return Dict{String,Any}(
        "minimum" => minimum(values),
        "maximum" => maximum(values),
    )
end

function _manifest_geometry_ranges(rows)
    ranges = Dict{String,Any}()
    isempty(rows) && return ranges
    for (name, field) in _MANIFEST_GEOMETRY_FIELDS
        ranges[name] = _manifest_geometry_range(rows, field)
    end
    return ranges
end

function _manifest_mesh_summary(plant_node)
    geometry_nodes = filter(traverse(plant_node, identity)) do node
        PlantGeom.has_geometry(node) && !_is_runtime_scaffold(node)
    end
    vertex_count = 0
    triangle_count = 0
    bounds = Dict(
        "XX" => [Inf, -Inf],
        "YY" => [Inf, -Inf],
        "ZZ" => [Inf, -Inf],
    )
    for node in geometry_nodes
        mesh = PlantGeom.refmesh_to_mesh(node)
        vertex_count = Base.Checked.checked_add(
            vertex_count,
            PlantGeom.nvertices(mesh),
        )
        triangle_count = Base.Checked.checked_add(
            triangle_count,
            PlantGeom.nelements(mesh),
        )
        for (field, minimum, maximum) in (
            ("XX", PlantGeom.xmin(mesh), PlantGeom.xmax(mesh)),
            ("YY", PlantGeom.ymin(mesh), PlantGeom.ymax(mesh)),
            ("ZZ", PlantGeom.zmin(mesh), PlantGeom.zmax(mesh)),
        )
            minimum isa Real && maximum isa Real &&
                isfinite(minimum) && isfinite(maximum) || throw(ArgumentError(
                    "materialized mesh $field bounds must be finite real values",
                ))
            minimum <= maximum || throw(ArgumentError(
                "materialized mesh $field minimum exceeds its maximum",
            ))
            bounds[field][1] = min(bounds[field][1], Float64(minimum))
            bounds[field][2] = max(bounds[field][2], Float64(maximum))
        end
    end
    return Dict{String,Any}(
        "schema_version" => 1,
        "coordinate_unit" => "cm",
        "geometry_count" => length(geometry_nodes),
        "materialized_vertex_count" => vertex_count,
        "materialized_triangle_count" => triangle_count,
        "bounds" => if isempty(geometry_nodes)
            Dict{String,Any}()
        else
            Dict{String,Any}(
                field => Dict{String,Any}(
                    "minimum" => values[1],
                    "maximum" => values[2],
                )
                for (field, values) in bounds
            )
        end,
    )
end

function _manifest_axis_geometry_rows(axis_rows, context::AbstractString)
    sort!(axis_rows; by=row -> row.axis_internode_index)
    for (expected_index, row) in enumerate(axis_rows)
        row.axis_internode_index isa Integer || throw(ArgumentError(
            "$context geometry requires integer AxisInternodeIndex values",
        ))
        row.axis_internode_index == expected_index || throw(ArgumentError(
            "$context AxisInternodeIndex values must form a contiguous one-based sequence",
        ))
    end
    return map(axis_rows) do row
        Dict{String,Any}(
            "axis_internode_index" => row.axis_internode_index,
            "XX" => _manifest_geometry_value(row, :tip_x),
            "YY" => _manifest_geometry_value(row, :tip_y),
            "ZZ" => _manifest_geometry_value(row, :tip_z),
            "Dia" => _manifest_geometry_value(row, :top_width),
        )
    end
end

function _manifest_axis_geometry_rows(
    rows,
    axis_id::Integer,
    context::AbstractString,
)
    axis_rows = filter(rows) do row
        row.axis_id == axis_id && row.axis_internode_index !== nothing
    end
    return _manifest_axis_geometry_rows(axis_rows, context)
end

function _manifest_legacy_visible_axes(plant_node)
    nodes = collect(traverse(plant_node, identity))
    axes = filter(node -> symbol(node) == AMAPSIM_MTG_SYMBOLS.axis, nodes)
    growth_units = filter(
        node -> symbol(node) == AMAPSIM_MTG_SYMBOLS.growth_unit,
        nodes,
    )
    # Keep the source-oracle geometry convention, including its empty primary
    # axis. Archived MTG counts/strata use the realized-only scope separately.
    scope = _legacy_mtg_scope(nodes, axes, growth_units; require_realized=false)
    return filter(axes) do axis
        node_id(axis) in scope.legacy_mtg_axis_ids
    end
end

function _manifest_primary_axis_internodes(plant_node, rows)
    primary_axes = filter(traverse(plant_node, identity)) do node
        symbol(node) == AMAPSIM_MTG_SYMBOLS.axis || return false
        return _axis_branching_order(node) == 0
    end
    length(primary_axes) == 1 || throw(ArgumentError(
        "geometry manifest requires exactly one primary axis, got $(length(primary_axes))",
    ))
    primary_axis_id = node_id(only(primary_axes))
    return _manifest_axis_geometry_rows(
        rows,
        primary_axis_id,
        "primary-axis",
    )
end

function _manifest_axis_internodes(plant_node, rows)
    axes = _manifest_legacy_visible_axes(plant_node)
    isempty(axes) && return Dict{String,Any}[]
    axis_by_id = Dict(node_id(axis) => axis for axis in axes)
    primary_axes = filter(axis -> _axis_branching_order(axis) == 0, axes)
    length(primary_axes) == 1 || throw(ArgumentError(
        "axis geometry manifest requires exactly one primary axis, got $(length(primary_axes))",
    ))
    primary_axis = only(primary_axes)

    rows_by_axis = Dict{Int,Vector{eltype(rows)}}()
    for row in rows
        row.axis_internode_index === nothing && continue
        push!(get!(rows_by_axis, row.axis_id, eltype(rows)[]), row)
    end

    child_groups = Dict{Tuple{Int,Int},Vector{Node}}()
    for axis in axes
        axis === primary_axis && continue
        attributes = MultiScaleTreeGraph.node_attributes(axis)
        phytomer = parent(axis)
        !isnothing(phytomer) && symbol(phytomer) == AMAPSIM_MTG_SYMBOLS.phytomer ||
            throw(ArgumentError(
                "lateral axis $(node_id(axis)) must be a direct child of its bearer Phytomer",
            ))
        bearer_phytomer_id = get(attributes, :BearerPhytomerID, nothing)
        bearer_phytomer_id isa Integer || throw(ArgumentError(
            "lateral axis $(node_id(axis)) requires an integer BearerPhytomerID",
        ))
        bearer_phytomer_id == node_id(phytomer) || throw(ArgumentError(
            "lateral axis $(node_id(axis)) BearerPhytomerID disagrees with its MTG parent",
        ))
        bearer_axis_id = get(attributes, :BearerAxisID, nothing)
        bearer_axis_id isa Integer || throw(ArgumentError(
            "lateral axis $(node_id(axis)) requires an integer BearerAxisID",
        ))
        haskey(axis_by_id, bearer_axis_id) || throw(ArgumentError(
            "lateral axis $(node_id(axis)) has no legacy-visible bearer axis",
        ))
        structural_bearer = _ancestor_with_symbol(
            parent(axis),
            AMAPSIM_MTG_SYMBOLS.axis,
        )
        !isnothing(structural_bearer) && node_id(structural_bearer) == bearer_axis_id ||
            throw(ArgumentError(
                "lateral axis $(node_id(axis)) BearerAxisID disagrees with its MTG ancestry",
            ))
        canonical_bearer_index = get(
            attributes,
            :BearerAxisInternodeIndex,
            nothing,
        )
        canonical_bearer_index isa Integer || throw(ArgumentError(
            "lateral axis $(node_id(axis)) requires an integer BearerAxisInternodeIndex",
        ))
        canonical_bearer_index > 0 || throw(DomainError(
            canonical_bearer_index,
            "BearerAxisInternodeIndex must be positive for lateral-axis correspondence",
        ))
        phytomer_index = get(
            MultiScaleTreeGraph.node_attributes(phytomer),
            :AxisInternodeIndex,
            nothing,
        )
        phytomer_index == canonical_bearer_index || throw(ArgumentError(
            "lateral axis $(node_id(axis)) bearer rank disagrees with its Phytomer",
        ))
        bearer_index = _legacy_bearer_test_rank(axis)
        bearer_phytomer_index = get(
            attributes,
            :BearerAxisPhytomerIndex,
            nothing,
        )
        bearer_phytomer_index isa Integer || throw(ArgumentError(
            "lateral axis $(node_id(axis)) requires an integer BearerAxisPhytomerIndex",
        ))
        bearer_phytomer_index > 0 || throw(DomainError(
            bearer_phytomer_index,
            "BearerAxisPhytomerIndex must be positive for lateral-axis correspondence",
        ))
        bearer_phytomer_index == get(
            MultiScaleTreeGraph.node_attributes(phytomer),
            :AxisPhytomerIndex,
            nothing,
        ) || throw(ArgumentError(
            "lateral axis $(node_id(axis)) bearer phytomer rank disagrees with its MTG parent",
        ))
        bearer_internode_id = get(attributes, :BearerInternodeID, nothing)
        bearer_internode_id isa Integer || throw(ArgumentError(
            "lateral axis $(node_id(axis)) requires an integer BearerInternodeID",
        ))
        any(MultiScaleTreeGraph.children(phytomer)) do child
            _legacy_mtg_element(child) && node_id(child) == bearer_internode_id
        end || throw(ArgumentError(
            "lateral axis $(node_id(axis)) bearer element is not a child of its Phytomer",
        ))
        push!(
            get!(child_groups, (bearer_axis_id, bearer_index), Node[]),
            axis,
        )
    end
    child_groups_by_parent = Dict{Int,Vector{Tuple{Int,Vector{Node}}}}()
    for ((parent_id, bearer_index), children) in child_groups
        push!(
            get!(
                child_groups_by_parent,
                parent_id,
                Tuple{Int,Vector{Node}}[],
            ),
            (bearer_index, children),
        )
    end
    for parent_groups in values(child_groups_by_parent)
        sort!(parent_groups; by=first)
    end

    records = Dict{String,Any}[]
    visited = Set{Int}()
    function visit_axis!(axis, axis_path::Vector{Int})
        axis_id = node_id(axis)
        axis_id in visited && throw(ArgumentError(
            "axis geometry correspondence contains a cycle at axis $axis_id",
        ))
        push!(visited, axis_id)
        axis_label = isempty(axis_path) ? "root" : join(axis_path, '.')
        record = Dict{String,Any}(
            "axis_path" => copy(axis_path),
            "branching_order" => length(axis_path) ÷ 2,
            "internodes" => _manifest_axis_geometry_rows(
                get(rows_by_axis, axis_id, eltype(rows)[]),
                "axis $axis_label",
            ),
        )
        if !isempty(axis_path)
            record["bearer_axis_internode_index"] = axis_path[end - 1]
            record["bearer_child_index"] = axis_path[end]
        end
        push!(records, record)

        parent_groups = get(
            child_groups_by_parent,
            axis_id,
            Tuple{Int,Vector{Node}}[],
        )
        for (bearer_index, children) in parent_groups
            child_indexes = map(index, children)
            all(value -> value isa Integer && value > 0, child_indexes) ||
                throw(ArgumentError(
                    "child axis indexes at bearer $axis_id:$bearer_index must be positive integers",
                ))
            length(unique(child_indexes)) == length(child_indexes) ||
                throw(ArgumentError(
                    "child axis indexes at bearer $axis_id:$bearer_index must be unique",
                ))
            sort!(children; by=index)
            for (bearer_child_index, child) in enumerate(children)
                visit_axis!(
                    child,
                    [axis_path; bearer_index; bearer_child_index],
                )
            end
        end
    end
    visit_axis!(primary_axis, Int[])
    length(visited) == length(axes) || throw(ArgumentError(
        "axis geometry correspondence did not reach every legacy-visible axis",
    ))
    return records
end

function _manifest_geometry(
    plant_node,
    legacy_element_ids;
    include_lateral_geometry::Bool=false,
    include_mesh_summary::Bool=false,
)
    # The historical axis paths include one position per visible E, even
    # when the native MTG gives that product a more precise botanical name.
    rows = _geometry_table(plant_node; legacy_element_ranks=include_lateral_geometry)
    internode_rows = filter(
        row -> row.organ_symbol == AMAPSIM_MTG_SYMBOLS.internode,
        rows,
    )
    leaf_rows = filter(
        row -> row.organ_symbol == AMAPSIM_MTG_SYMBOLS.leaf,
        rows,
    )
    legacy_rows = filter(row -> row.organ_id in legacy_element_ids, rows)
    geometry = Dict{String,Any}(
        "complete_internode_rows" => length(internode_rows),
        "incomplete_internode_rows" => 0,
        "complete_leaf_rows" => length(leaf_rows),
        "incomplete_leaf_rows" => 0,
        "primary_axis_internodes" =>
            _manifest_primary_axis_internodes(plant_node, internode_rows),
        "ranges" => _manifest_geometry_ranges(rows),
        "legacy_mtg" => Dict{String,Any}(
            "complete_internode_rows" => length(legacy_rows),
            "incomplete_internode_rows" => length(legacy_element_ids) - length(legacy_rows),
            "ranges" => _manifest_geometry_ranges(legacy_rows),
        ),
    )
    if include_lateral_geometry
        geometry["axis_path_contract"] = "historical_test_rank_geometry_view"
        geometry["axis_internodes"] = _manifest_axis_internodes(
            plant_node,
            rows,
        )
    end
    if include_mesh_summary
        geometry["mesh_summary"] = _manifest_mesh_summary(plant_node)
    end
    return geometry
end

function _manifest_plant(
    model,
    plant;
    include_geometry::Bool=false,
    include_lateral_geometry::Bool=false,
    include_mesh_summary::Bool=false,
)
    status = plant.status
    plant_node = PlantSimEngine.source_node(model, plant)
    axis_strata = _legacy_mtg_axis_strata_summary(plant_node)
    export_projection = _legacy_mtg_export_projection(plant_node)
    data = Dict{String,Any}(
        "plant_id" => node_id(plant_node),
        "plant_index" => index(plant_node),
        "development_increment" => status.development_increment,
        "development_time" => status.development_time,
        "processed_events" => status.processed_events,
        "last_event_id" => string(status.last_event_id),
        "event_trace_count" => length(status.event_trace),
        "summary" => _manifest_summary(plant_node),
        "legacy_mtg_observation_contract" => Dict{String,Any}(
            "element_count" => "own_realized_developed_internodes",
            "axis_visibility" => "own_realized_internodes_excluding_nature_2_subtrees",
            "growth_unit_zone_counts" => "candidate_containers_before_global_writer_level_compression",
            "bearer_rank" => "realized_axis_internode_ordinal",
            "physiological_age" => "axis_initial_age_not_archived_first_exported_growth_unit_age",
            "export_level_projection" => "global_max_children_before_visibility_filter",
            "export_projection_scope" => "unsimplified_topology",
        ),
        "legacy_mtg_export_levels" => Dict{String,Any}(
            string(name) => Dict{String,Any}(string(key) => value for (key, value) in pairs(level))
            for (name, level) in pairs(export_projection.levels)
        ),
        "legacy_mtg_export_branch_orders" => export_projection.branch_orders,
        "legacy_mtg_branch_orders" =>
            _legacy_mtg_branch_order_summary(plant_node),
        "legacy_mtg_physiological_ages" => axis_strata.physiological_ages,
        "legacy_mtg_branch_types" => axis_strata.branch_types,
        "legacy_mtg_bearer_ranks" => axis_strata.bearer_ranks,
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
    if hasproperty(status, :bearer_branching)
        m = status.bearer_branching
        data["bearer_branching"] = Dict(
            "branch_production" => m.production,
            "bearer_age_knots" => copy(m.age.positions),
            "bearer_age_factors" => copy(m.age.values),
            "bearer_rank_knots" => Int.(m.rank.positions),
            "bearer_rank_factors" => copy(m.rank.values),
        )
        if !iszero(m.selection_wave_share)
            data["bearer_branching"]["selection_wave_share"] = m.selection_wave_share
        end
        if !isnothing(m.bud_break_probabilities)
            data["bearer_branching"]["bud_break_probabilities"] = copy(m.bud_break_probabilities)
            if !iszero(m.bud_break_share)
                data["bearer_branching"]["bud_break_share"] = m.bud_break_share
            end
        end
        if !isnothing(m.site)
            data["bearer_branching"]["branch_site_knots"] = Int.(m.site.positions)
            data["bearer_branching"]["branch_site_factors"] = copy(m.site.values)
        end
        if !isnothing(m.unit_site)
            data["bearer_branching"]["unit_site_knots"] = Int.(m.unit_site.positions)
            data["bearer_branching"]["unit_site_factors"] = copy(m.unit_site.values)
        end
        if !iszero(m.plant_vigor_share + m.axis_vigor_share + m.whorl_vigor_share)
            data["bearer_branching"]["plant_vigor_share"] = m.plant_vigor_share
            data["bearer_branching"]["axis_vigor_share"] = m.axis_vigor_share
            data["bearer_branching"]["whorl_vigor_share"] = m.whorl_vigor_share
        end
    end
    if hasproperty(status, :axis_growth)
        g = status.axis_growth
        data["axis_growth"] = Dict{String,Any}(
            "growth_age" => g.age,
            "growth_unit_knots" => Int.(g.rate.positions),
            "growth_rate_factors" => copy(g.rate.values),
            "rate_response" => g.rate_response,
            "length_response" => g.length_response,
            "blade_response" => g.blade_response,
            "branch_response" => g.branch_response,
            "length_log_sd" => g.length_log_sd,
            "blade_log_sd" => g.blade_log_sd,
            "blade_elasticity" => g.blade_elasticity,
        )
        if !isnothing(g.unit_lengths)
            lengths = g.unit_lengths
            data["axis_growth"]["length_unit_knots"] = Int.(lengths.factors.positions)
            data["axis_growth"]["length_unit_factors"] = copy(lengths.factors.values)
            data["axis_growth"]["axis_length_log_sd"] = copy(lengths.log_sd.values)
            if !isnothing(lengths.plant_log_sd)
                data["axis_growth"]["plant_length_log_sd"] = copy(lengths.plant_log_sd.values)
            end
        end
        if haskey(MultiScaleTreeGraph.node_attributes(plant_node), :AxisSignalLog)
            data["axis_signal_log"] = [
                Dict("time" => row.time, "axis_id" => row.axis_id,
                     "value" => something(row.value, "reset"))
                for row in plant_node[:AxisSignalLog]
            ]
        end
    end
    if include_geometry
        data["geometry"] = _manifest_geometry(
            plant_node,
            export_projection.element_ids;
            include_lateral_geometry,
            include_mesh_summary,
        )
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
    run_manifest(
        model;
        outputs=(),
        include_geometry=false,
        include_lateral_geometry=false,
        include_mesh_summary=false,
    )

Build a deterministic, TOML-compatible provenance dictionary for an AMAPSim
PlantSimEngine model. It records Julia and package versions, per-plant seeds,
RNG and parameter identity, the ordered effective lateral-production names and
declared botanical product symbols, the current internal development values,
event counts, structural summaries, realized legacy-observation candidates by
global branching order, complete legacy-visible axis counts by initialization
physiological age, recorded branching type, and immediate bearer-axis
realized internode rank, and optional hashes of already-written outputs.
The unique order-0 axis is classified as `primary`; a lateral axis without
branching metadata is retained as `unclassified`. Bearer rank is the one-based local
ordinal of the realized element on each lateral axis's immediate bearer.
The historical writer calls this element an internode (`E`) regardless of
the botanical symbol of the product on that Phytomer. Growth-unit and
zone candidates precede the archived writer's global level compression; their
counts are not guaranteed raw `U`/`Z` row counts. The manifest records this
observation contract explicitly.
Set `include_geometry=true` to additionally summarize complete native
`Internode` and `Leaf` geometry rows, their shared tip-coordinate and
top-width ranges, and developed primary-axis internodes in contiguous
`AxisInternodeIndex` order. All drawable products contribute to the whole-organ
ranges and mesh summary. The nested `geometry.legacy_mtg` block reports
geometry counts and ranges only for the historical `E` elements. The initialized
scaffold internode has no such index and is excluded from that correspondence.
Geometry must already have been reconstructed for every developed geometric
organ in that case. Set
`include_lateral_geometry=true` together with `include_geometry=true` to emit
every axis in the historical geometry view. This view explicitly retains its
`LegacyAxisTestIndex, bearer-child-rank` paths and empty primary-axis convention
for source-oracle comparisons; it is separate from the realized-ordinal
`legacy_mtg_bearer_ranks` stratum and does not establish archived-writer path
equivalence. The manifest declares this geometry contract separately. Each axis
contains its contiguous developed elements in historical order, including
typed products on visible axes. This deliberately excludes
process-local MTG node IDs from cross-implementation identity. Set
`include_mesh_summary=true` together
with `include_geometry=true` to materialize each geometry-bearing node and
record whole-plant geometry, vertex, and triangle counts plus XYZ mesh bounds.
This avoids serializing a large diagnostic OPF merely to compare mesh envelopes
and discretization.

No wall-clock timestamp is included, so identical model state and output files
produce identical manifest data. The internal `development_time` value is
recorded as implementation provenance, not presented as a public stage or
calendar unit.
"""
function run_manifest(
    model;
    outputs=(),
    include_geometry::Bool=false,
    include_lateral_geometry::Bool=false,
    include_mesh_summary::Bool=false,
)
    include_lateral_geometry && !include_geometry && throw(ArgumentError(
        "include_lateral_geometry=true requires include_geometry=true",
    ))
    include_mesh_summary && !include_geometry && throw(ArgumentError(
        "include_mesh_summary=true requires include_geometry=true",
    ))
    plants = collect(PlantSimEngine.model_objects(
        model;
        scale=AMAPSIM_MTG_SYMBOLS.plant,
    ))
    sort!(plants; by=plant -> node_id(PlantSimEngine.source_node(model, plant)))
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
            _manifest_plant(
                model,
                plant;
                include_geometry,
                include_lateral_geometry,
                include_mesh_summary,
            )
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
        include_lateral_geometry=false,
        include_mesh_summary=false,
        overwrite=false,
    )

Write [`run_manifest`](@ref) as TOML through a same-directory temporary file.
Existing files are preserved unless `overwrite=true`; this does not coordinate
concurrent writers.
"""
function write_run_manifest(
    path::AbstractString,
    model;
    outputs=(),
    include_geometry::Bool=false,
    include_lateral_geometry::Bool=false,
    include_mesh_summary::Bool=false,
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
    manifest = run_manifest(
        model;
        outputs,
        include_geometry,
        include_lateral_geometry,
        include_mesh_summary,
    )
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
