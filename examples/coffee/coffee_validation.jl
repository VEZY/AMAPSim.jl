# Coffee scientific metrics and acceptance oracles.
function _median(values)
    isempty(values) && return missing
    ordered = sort!(Float64.(collect(values)))
    midpoint = length(ordered) ÷ 2
    return isodd(length(ordered)) ? ordered[midpoint + 1] :
           (ordered[midpoint] + ordered[midpoint + 1]) / 2
end

function _axis_order(axis)
    order = 0
    current = MultiScaleTreeGraph.parent(axis)
    while current !== nothing
        MultiScaleTreeGraph.symbol(current) == :Axis && (order += 1)
        current = MultiScaleTreeGraph.parent(current)
    end
    return order
end

function _axis_length_cm(axis)
    return sum(_axis_internodes(axis); init=0.0) do internode
        Float64(internode[:Length])
    end
end

function _reference_axis_organs(axis, organs)
    return filter(organs) do organ
        _owning_axis(organ) === axis
    end
end

function _geometry_direction(node)
    geometry = node[:geometry]
    vector = if hasproperty(geometry, :path)
        base = geometry.transformation(first(geometry.path))
        tip = geometry.transformation(last(geometry.path))
        Vector{Float64}(tip - base)
    else
        matrix = PlantGeom.get_transformation_matrix(
            geometry.transformation;
            coordinate_scale=1.0,
        )
        matrix[1:3, 1]
    end
    magnitude = norm(vector)
    magnitude > 0.0 || return fill(NaN, 3)
    return vector / magnitude
end

_direction_elevation_degrees(node) =
    rad2deg(asin(clamp(_geometry_direction(node)[3], -1.0, 1.0)))

function _direction_angle_degrees(first_node, second_node)
    first_direction = _geometry_direction(first_node)
    second_direction = _geometry_direction(second_node)
    return rad2deg(acos(clamp(dot(first_direction, second_direction), -1.0, 1.0)))
end

function _reference_posture(axis, metamers)
    axis_metamers = _reference_axis_organs(axis, metamers)
    isempty(axis_metamers) && return nothing
    bearer = MultiScaleTreeGraph.parent(axis)
    insertion = _direction_angle_degrees(first(axis_metamers), bearer)
    initial_elevation = _direction_elevation_degrees(first(axis_metamers))
    distal_elevation = _direction_elevation_degrees(last(axis_metamers))
    all(isfinite, (insertion, initial_elevation, distal_elevation)) || return nothing
    return (
        insertion_angle_degrees=insertion,
        upturn_degrees=distal_elevation - initial_elevation,
    )
end

function plantgeom_reference_metrics(path::AbstractString=PLANTGEOM_RUBI_OPF_PATH)
    isfile(path) || throw(ArgumentError("PlantGeom Rubi OPF not found at $path"))
    reference = PlantGeom.read_opf(path)
    nodes = MultiScaleTreeGraph.traverse(reference, identity)
    axes = filter(node -> MultiScaleTreeGraph.symbol(node) == :Axis, nodes)
    metamers = filter(node -> MultiScaleTreeGraph.symbol(node) == :Metamer, nodes)
    leaves = filter(node -> MultiScaleTreeGraph.symbol(node) == :Leaf, nodes)
    trunk_axes = filter(axis -> _axis_order(axis) == 0, axes)
    primary_axes = filter(axis -> _axis_order(axis) == 1, axes)
    secondary_axes = filter(axis -> _axis_order(axis) == 2, axes)
    length(trunk_axes) == 1 || error("Expected one trunk axis in PlantGeom Rubi OPF.")
    trunk_metamers = _reference_axis_organs(only(trunk_axes), metamers)
    trunk_widths = Float64[metamer[:Width] for metamer in trunk_metamers]

    primary_metamer_counts = [
        length(_reference_axis_organs(axis, metamers)) for axis in primary_axes
    ]
    secondary_metamer_counts = [
        length(_reference_axis_organs(axis, metamers)) for axis in secondary_axes
    ]
    primary_lengths = Float64[axis[:Length] for axis in primary_axes]
    primary_basal_diameters = Float64[
        first(_reference_axis_organs(axis, metamers))[:Width] for
        axis in primary_axes if !isempty(_reference_axis_organs(axis, metamers))
    ]
    secondary_basal_diameters = Float64[
        first(_reference_axis_organs(axis, metamers))[:Width] for
        axis in secondary_axes if !isempty(_reference_axis_organs(axis, metamers))
    ]
    leaf_lengths = Float64[leaf[:Length] for leaf in leaves]
    leaf_widths = Float64[leaf[:Width] for leaf in leaves]
    leaf_area_m2 = sum(Float64(leaf[:Area]) for leaf in leaves) / 10_000
    primary_postures = filter(
        !isnothing,
        _reference_posture.(primary_axes, Ref(metamers)),
    )
    secondary_postures = filter(
        !isnothing,
        _reference_posture.(secondary_axes, Ref(metamers)),
    )
    leaf_elevations = filter(
        isfinite,
        _direction_elevation_degrees.(leaves),
    )

    merged_mesh, _ = PlantGeom.build_merged_mesh_with_map(reference)
    coordinates = PlantGeom.GeometryBasics.coordinates(merged_mesh)
    xmin, xmax = extrema(point[1] for point in coordinates)
    ymin, ymax = extrema(point[2] for point in coordinates)
    zmin, zmax = extrema(point[3] for point in coordinates)
    metres_to_centimetres = 100.0

    return (
        trunk_internode_count=length(trunk_metamers),
        primary_branch_count=length(primary_axes),
        primary_branch_metamer_count=sum(primary_metamer_counts; init=0),
        primary_metamer_median=_median(primary_metamer_counts),
        primary_metamer_maximum=maximum(primary_metamer_counts),
        primary_length_cm_median=_median(primary_lengths),
        primary_length_cm_maximum=maximum(primary_lengths),
        primary_basal_diameter_cm_median=_median(primary_basal_diameters),
        primary_insertion_angle_degrees_median=_median(
            getfield.(primary_postures, :insertion_angle_degrees),
        ),
        primary_upturn_degrees_median=_median(
            getfield.(primary_postures, :upturn_degrees),
        ),
        secondary_branch_count=length(secondary_axes),
        secondary_branch_metamer_count=sum(secondary_metamer_counts; init=0),
        secondary_metamer_median=_median(secondary_metamer_counts),
        secondary_metamer_maximum=maximum(secondary_metamer_counts),
        secondary_basal_diameter_cm_median=_median(secondary_basal_diameters),
        secondary_insertion_angle_degrees_median=_median(
            getfield.(secondary_postures, :insertion_angle_degrees),
        ),
        secondary_upturn_degrees_median=_median(
            getfield.(secondary_postures, :upturn_degrees),
        ),
        woody_metamer_count=length(metamers),
        developed_leaf_count=length(leaves),
        estimated_leaf_area_m2=leaf_area_m2,
        leaf_length_cm_median=_median(leaf_lengths),
        leaf_width_cm_median=_median(leaf_widths),
        leaf_elevation_degrees_median=_median(leaf_elevations),
        trunk_basal_diameter_cm=first(trunk_widths),
        trunk_apical_diameter_cm=last(trunk_widths),
        height_cm=(zmax - zmin) * metres_to_centimetres,
        crown_width_x_cm=(xmax - xmin) * metres_to_centimetres,
        crown_width_y_cm=(ymax - ymin) * metres_to_centimetres,
    )
end

function architecture_metrics(snapshot)
    result = snapshot.result
    primary_branches = _primary_branch_axes(result)
    secondary_branches = _secondary_branch_axes(result)
    developed_secondary_branches = filter(
        axis -> !isempty(_axis_internodes(axis)),
        secondary_branches,
    )
    leaf_program_axes = _coffee_leaf_program_axes(result)
    leaves = _coffee_leaves(result)
    active_leaves = filter(AMAPSim.organ_is_active, leaves)
    active_leaf_program_axes = filter(leaf_program_axes) do axis
        _coffee_leaf_lifecycle_state(axis, snapshot.horizon) == :active
    end
    pending_leaf_program_axis_count = count(
        isempty ∘ _coffee_axis_direct_leaf_products,
        leaf_program_axes,
    )
    trunk = result.topology.axis
    trunk_metamer_count = length(_axis_internodes(trunk))
    primary_bearers = sort(Int[
        get(_attributes(axis), :BearerAxisInternodeIndex, 0) for axis in primary_branches
    ])
    pair_counts = Dict{Int,Int}()
    for bearer in primary_bearers
        pair_counts[bearer] = get(pair_counts, bearer, 0) + 1
    end
    primary_metamer_counts = length.(_axis_internodes.(primary_branches))
    secondary_metamer_counts = length.(_axis_internodes.(secondary_branches))
    structural_axis_by_id = Dict(
        MultiScaleTreeGraph.node_id(axis) => axis for
        axis in vcat([trunk], primary_branches, secondary_branches)
    )
    leaf_bearer_order(leaf) = begin
        bearer_axis_id = _coffee_integral(
            get(_attributes(leaf), :BearerAxisID, nothing),
            "coffee Leaf BearerAxisID",
        )
        haskey(structural_axis_by_id, bearer_axis_id) || throw(ArgumentError(
            "coffee Leaf $(MultiScaleTreeGraph.node_id(leaf)) refers to " *
            "unknown bearer Axis $bearer_axis_id",
        ))
        return _coffee_integral(
            get(_attributes(structural_axis_by_id[bearer_axis_id]), :Order, nothing),
            "coffee Leaf bearer-axis Order",
        )
    end
    primary_growth_units = reduce(
        vcat,
        _axis_growth_units.(primary_branches);
        init=Any[],
    )
    primary_growth_unit_metamer_counts =
        length.(_growth_unit_internodes.(primary_growth_units))
    primary_branch_growth_unit_counts = length.(_axis_growth_units.(primary_branches))
    primary_bud_states = _axis_apical_bud_state.(Ref(result), primary_branches)
    primary_time_per_tests = getfield.(primary_bud_states, :time_per_test)
    primary_birth_times_by_rank = Dict{Int,Vector{Float64}}()
    for axis in primary_branches
        rank = Int(axis[:BearerAxisInternodeIndex])
        push!(get!(primary_birth_times_by_rank, rank, Float64[]), axis[:BirthTime])
    end
    ranked_primary_birth_times = sort(collect(primary_birth_times_by_rank); by=first)
    primary_birth_chronology_consistent = all(
        times -> all(time -> isapprox(time, first(times); atol=1.0e-12), times),
        values(primary_birth_times_by_rank),
    ) && all(
        index -> first(last(ranked_primary_birth_times[index])) <
                 first(last(ranked_primary_birth_times[index + 1])),
        1:max(length(ranked_primary_birth_times) - 1, 0),
    )
    primary_event_times = Dict{Int,Float64}()
    plant_status = PlantSimEngine.model_status(result.model, result.topology.plant)
    for trace in plant_status.event_trace
        for axis_id in get(trace, :immediate_branch_axis_ids, Int[])
            primary_event_times[Int(axis_id)] = Float64(trace.time)
        end
    end
    primary_birth_matches_emission_event = all(primary_branches) do axis
        axis_id = MultiScaleTreeGraph.node_id(axis)
        haskey(primary_event_times, axis_id) && isapprox(
            axis[:BirthTime],
            primary_event_times[axis_id];
            atol=1.0e-12,
        )
    end
    primary_shared_time_per_test = isempty(primary_time_per_tests) || all(
        time -> isapprox(time, first(primary_time_per_tests); atol=1.0e-12),
        primary_time_per_tests,
    )
    secondary_bud_states =
        _axis_apical_bud_state.(Ref(result), secondary_branches)
    sampled_secondary_dormancies = filter(
        !isnothing,
        getfield.(secondary_bud_states, :initial_dormancy),
    )
    secondary_dormancy_test_delays =
        getfield.(sampled_secondary_dormancies, :test_delay)
    predicted_primary_metamers = [
        rubi_primary_metamer_mean(
            trunk_metamer_count - Int(axis[:BearerAxisInternodeIndex]),
        ) for axis in primary_branches
    ]
    primary_curve_rmse = isempty(primary_metamer_counts) ? missing : sqrt(
        sum((primary_metamer_counts .- predicted_primary_metamers) .^ 2) /
        length(primary_metamer_counts),
    )
    basal_rank = isempty(primary_bearers) ? nothing : first(primary_bearers)
    apical_rank = isempty(primary_bearers) ? nothing : last(primary_bearers)
    basal_branches = isnothing(basal_rank) ? Any[] : filter(
        axis -> axis[:BearerAxisInternodeIndex] == basal_rank,
        primary_branches,
    )
    apical_branches = isnothing(apical_rank) ? Any[] : filter(
        axis -> axis[:BearerAxisInternodeIndex] == apical_rank,
        primary_branches,
    )
    basal_growth_units = isempty(basal_branches) ? missing :
                         maximum(length.(_axis_growth_units.(basal_branches)))
    apical_growth_units = isempty(apical_branches) ? missing :
                          maximum(length.(_axis_growth_units.(apical_branches)))
    basal_internodes = isempty(basal_branches) ? missing :
                       maximum(length.(_axis_internodes.(basal_branches)))
    apical_internodes = isempty(apical_branches) ? missing :
                        maximum(length.(_axis_internodes.(apical_branches)))
    return (
        seed=snapshot.seed,
        horizon=snapshot.horizon,
        trunk_internode_count=trunk_metamer_count,
        primary_branch_count=length(primary_branches),
        primary_branch_metamer_count=sum(primary_metamer_counts; init=0),
        primary_branch_pair_count=count(==(2), values(pair_counts)),
        first_primary_branch_rank=
            isempty(primary_bearers) ? missing : first(primary_bearers),
        last_primary_branch_rank=
            isempty(primary_bearers) ? missing : last(primary_bearers),
        primary_metamer_curve_rmse=primary_curve_rmse,
        secondary_branch_count=length(developed_secondary_branches),
        initiated_secondary_axis_count=length(secondary_branches),
        undeveloped_secondary_axis_count=
            length(secondary_branches) - length(developed_secondary_branches),
        pending_secondary_bud_count=count(
            state -> !state.dormancy_complete,
            secondary_bud_states,
        ),
        dormant_secondary_bud_count=count(
            axis -> _axis_apical_bud(axis)[:State] == "dormant",
            secondary_branches,
        ),
        sampled_secondary_dormancy_count=length(sampled_secondary_dormancies),
        mean_secondary_dormancy_test_delay=isempty(
            secondary_dormancy_test_delays,
        ) ? missing : sum(secondary_dormancy_test_delays) /
                    length(secondary_dormancy_test_delays),
        maximum_secondary_dormancy_test_delay=isempty(
            secondary_dormancy_test_delays,
        ) ? missing : maximum(secondary_dormancy_test_delays),
        secondary_branch_metamer_count=sum(secondary_metamer_counts; init=0),
        leaf_axis_count=length(leaf_program_axes),
        active_leaf_axis_count=length(active_leaf_program_axes),
        abscised_leaf_axis_count=
            length(leaf_program_axes) - length(active_leaf_program_axes),
        leaf_program_axis_count=length(leaf_program_axes),
        active_leaf_program_axis_count=length(active_leaf_program_axes),
        pending_leaf_program_axis_count,
        native_leaf_count=length(leaves),
        active_leaf_count=length(active_leaves),
        abscised_leaf_count=length(leaves) - length(active_leaves),
        developed_leaf_count=length(active_leaves),
        leaves_on_trunk_count=count(leaf -> leaf_bearer_order(leaf) == 0, active_leaves),
        leaves_on_primary_branches_count=count(
            leaf -> leaf_bearer_order(leaf) == 1,
            active_leaves,
        ),
        leaves_on_secondary_branches_count=count(
            leaf -> leaf_bearer_order(leaf) == 2,
            active_leaves,
        ),
        estimated_leaf_area_m2=sum(
            Float64(get(_attributes(leaf), :EstimatedLeafAreaCm2, 0.0)) for
            leaf in active_leaves;
            init=0.0,
        ) / 10_000,
        minimum_primary_branch_growth_unit_count=isempty(
            primary_branch_growth_unit_counts,
        ) ? missing : minimum(primary_branch_growth_unit_counts),
        maximum_primary_branch_growth_unit_count=isempty(
            primary_branch_growth_unit_counts,
        ) ? missing : maximum(primary_branch_growth_unit_counts),
        maximum_primary_growth_unit_metamer_count=isempty(
            primary_growth_unit_metamer_counts,
        ) ? missing : maximum(primary_growth_unit_metamer_counts),
        basal_primary_branch_growth_unit_count=basal_growth_units,
        apical_primary_branch_growth_unit_count=apical_growth_units,
        basal_primary_branch_internode_count=basal_internodes,
        apical_primary_branch_internode_count=apical_internodes,
        primary_birth_chronology_consistent,
        primary_birth_matches_emission_event,
        primary_shared_time_per_test,
        total_axis_count=length(_axes(result)),
        developed_internode_count=length(_developed_internodes(result.topology.scene)),
    )
end

_angle_distance(a, b) = abs(mod(Float64(a) - Float64(b) + π, 2π) - π)

function leaf_retention_by_axis_fraction(result, structural_axes; bin_count::Int=5)
    bin_count > 0 || throw(DomainError(bin_count, "bin_count must be positive"))
    active_leaves_by_axis = Dict{Int,Vector{Any}}()
    for leaf in _coffee_leaves(result)
        AMAPSim.organ_is_active(leaf) || continue
        bearer_id = Int(leaf[:BearerAxisID])
        push!(get!(active_leaves_by_axis, bearer_id, Any[]), leaf)
    end
    observations = zeros(Int, bin_count)
    opportunities = zeros(Int, bin_count)
    for axis in structural_axes
        internodes = _axis_internodes(axis)
        isempty(internodes) && continue
        axis_id = MultiScaleTreeGraph.node_id(axis)
        for position in eachindex(internodes)
            bin = clamp(ceil(Int, bin_count * position / length(internodes)), 1, bin_count)
            opportunities[bin] += 2
        end
        for leaf in get(active_leaves_by_axis, axis_id, Any[])
            position = Int(leaf[:BearerAxisInternodeIndex])
            bin = clamp(ceil(Int, bin_count * position / length(internodes)), 1, bin_count)
            observations[bin] += 1
        end
    end
    return [
        iszero(opportunity) ? missing : observation / opportunity for
        (observation, opportunity) in zip(observations, opportunities)
    ]
end

function late_architecture_metrics(snapshot)
    architecture = architecture_metrics(snapshot)
    primary_retention = leaf_retention_by_axis_fraction(
        snapshot.result,
        _primary_branch_axes(snapshot.result),
    )
    secondary_retention = leaf_retention_by_axis_fraction(
        snapshot.result,
        _secondary_branch_axes(snapshot.result),
    )
    trunk_retention = leaf_retention_by_axis_fraction(
        snapshot.result,
        [snapshot.result.topology.axis],
    )
    return merge(
        architecture,
        (
            woody_metamer_count=architecture.trunk_internode_count +
                architecture.primary_branch_metamer_count +
                architecture.secondary_branch_metamer_count,
            trunk_leaf_retention=trunk_retention,
            primary_leaf_retention=primary_retention,
            secondary_leaf_retention=secondary_retention,
        ),
    )
end

function secondary_growth_metrics(snapshot)
    woody_axes = filter(_axes(snapshot.result)) do axis
        pa = get(_attributes(axis), :InitialPhysiologicalAge, nothing)
        pa in COFFEE_PIPE_MODEL.woody_physiological_ages &&
            !isempty(_axis_internodes(axis))
    end
    woody_internodes = reduce(vcat, _axis_internodes.(woody_axes); init=Any[])
    trunk_internodes = _axis_internodes(snapshot.result.topology.axis)
    isempty(trunk_internodes) && error("Coffee trunk has no realized internode.")
    trunk_diameters = Float64[internode[:Width] for internode in trunk_internodes]
    primary_basal_diameters = Float64[
        first(_axis_internodes(axis))[:Width] for
        axis in _primary_branch_axes(snapshot.result) if !isempty(_axis_internodes(axis))
    ]
    secondary_basal_diameters = Float64[
        first(_axis_internodes(axis))[:Width] for
        axis in _secondary_branch_axes(snapshot.result) if !isempty(_axis_internodes(axis))
    ]
    allometry_applied = all(woody_internodes) do internode
        get(_attributes(internode), :SecondaryGrowthApplied, false) === true &&
            haskey(_attributes(internode), :PrimaryGrowthDiameter) &&
            haskey(_attributes(internode), :PipeModelSupportedDemand) &&
            haskey(_attributes(internode), :PipeModelCrossSectionArea)
    end
    taper_consistent = all(woody_axes) do axis
        diameters = Float64[internode[:Width] for internode in _axis_internodes(axis)]
        all(diff(diameters) .<= 1.0e-12)
    end
    basal_diameter = first(trunk_diameters)
    return (
        trunk_basal_diameter_cm=basal_diameter,
        trunk_apical_diameter_cm=last(trunk_diameters),
        trunk_basal_area_cm2=pi * basal_diameter^2 / 4,
        trunk_supported_leaf_area_m2=Float64(
            first(trunk_internodes)[:PipeModelSupportedDemand],
        ),
        primary_basal_diameter_cm_median=_median(primary_basal_diameters),
        secondary_basal_diameter_cm_median=_median(secondary_basal_diameters),
        maximum_wood_diameter_cm=maximum(
            Float64(internode[:Width]) for internode in woody_internodes
        ),
        allometry_applied,
        taper_consistent,
    )
end

function posture_metrics(snapshot)
    result = snapshot.result
    axes = _axes(result)
    axis_by_id = Dict(MultiScaleTreeGraph.node_id(axis) => axis for axis in axes)

    function axis_posture(axis)
        internodes = _axis_internodes(axis)
        isempty(internodes) && return nothing
        bearer_id = Int(axis[:BearerAxisID])
        bearer_index = Int(axis[:BearerAxisInternodeIndex])
        bearer_axis = axis_by_id[bearer_id]
        bearer_internode = _axis_internodes(bearer_axis)[bearer_index]
        insertion = _direction_angle_degrees(first(internodes), bearer_internode)
        initial_elevation = _direction_elevation_degrees(first(internodes))
        distal_elevation = _direction_elevation_degrees(last(internodes))
        all(isfinite, (insertion, initial_elevation, distal_elevation)) || return nothing
        return (
            insertion_angle_degrees=insertion,
            upturn_degrees=distal_elevation - initial_elevation,
        )
    end

    primary = filter(!isnothing, axis_posture.(_primary_branch_axes(result)))
    secondary = filter(!isnothing, axis_posture.(_secondary_branch_axes(result)))
    leaves = _coffee_leaves(result; active_only=true)
    leaf_elevations = filter(
        isfinite,
        _direction_elevation_degrees.(leaves),
    )
    return (
        primary_insertion_angle_degrees_median=_median(
            getfield.(primary, :insertion_angle_degrees),
        ),
        primary_upturn_degrees_median=_median(getfield.(primary, :upturn_degrees)),
        secondary_insertion_angle_degrees_median=_median(
            getfield.(secondary, :insertion_angle_degrees),
        ),
        secondary_upturn_degrees_median=_median(
            getfield.(secondary, :upturn_degrees),
        ),
        leaf_elevation_degrees_median=_median(leaf_elevations),
        posture_applied=all(vcat(
            _primary_branch_axes(result),
            _secondary_branch_axes(result),
        )) do axis
            haskey(_attributes(axis), :PostureInsertionAngle) &&
                haskey(_attributes(axis), :TropicUpturnAngle)
        end,
    )
end

function _mesh_area(mesh)
    coordinates = PlantGeom.GeometryBasics.coordinates(mesh)
    faces = PlantGeom.GeometryBasics.faces(mesh)
    return sum(faces; init=0.0) do face
        a = coordinates[face[1]]
        b = coordinates[face[2]]
        c = coordinates[face[3]]
        0.5 * norm(cross(b - a, c - a))
    end
end

function geometry_metrics(snapshot)
    rows = geometry_table(snapshot.result)
    leaf_rows = filter(row -> row.organ_kind == :leaf, rows)
    wood_rows = filter(row -> row.organ_kind == :wood, rows)
    merged_mesh, _ = PlantGeom.build_merged_mesh_with_map(snapshot.result.topology.plant)
    coordinates = PlantGeom.GeometryBasics.coordinates(merged_mesh)
    faces = PlantGeom.GeometryBasics.faces(merged_mesh)
    bounds = (
        xmin=minimum(point[1] for point in coordinates),
        xmax=maximum(point[1] for point in coordinates),
        ymin=minimum(point[2] for point in coordinates),
        ymax=maximum(point[2] for point in coordinates),
        zmin=minimum(point[3] for point in coordinates),
        zmax=maximum(point[3] for point in coordinates),
    )
    return (
        seed=snapshot.seed,
        horizon=snapshot.horizon,
        organ_count=length(rows),
        wood_count=length(wood_rows),
        leaf_count=length(leaf_rows),
        vertex_count=length(coordinates),
        triangle_count=length(faces),
        surface_area_cm2=_mesh_area(merged_mesh),
        height_cm=bounds.zmax - bounds.zmin,
        crown_width_x_cm=bounds.xmax - bounds.xmin,
        crown_width_y_cm=bounds.ymax - bounds.ymin,
        bounds...,
    )
end

function coffee_comparison_metrics(snapshot)
    architecture = late_architecture_metrics(snapshot)
    secondary_growth = secondary_growth_metrics(snapshot)
    posture = posture_metrics(snapshot)
    primary_axes = _primary_branch_axes(snapshot.result)
    secondary_axes = _secondary_branch_axes(snapshot.result)
    primary_metamer_counts = length.(_axis_internodes.(primary_axes))
    secondary_metamer_counts = length.(_axis_internodes.(secondary_axes))
    primary_lengths = _axis_length_cm.(primary_axes)
    leaves = _coffee_leaves(snapshot.result; active_only=true)
    geometry = geometry_metrics(snapshot)
    return merge(
        architecture,
        secondary_growth,
        posture,
        (
            primary_metamer_median=_median(primary_metamer_counts),
            primary_metamer_maximum=maximum(primary_metamer_counts),
            primary_length_cm_median=_median(primary_lengths),
            primary_length_cm_maximum=maximum(primary_lengths),
            secondary_metamer_median=_median(secondary_metamer_counts),
            secondary_metamer_maximum=maximum(secondary_metamer_counts),
            leaf_length_cm_median=_median(Float64[leaf[:Length] for leaf in leaves]),
            leaf_width_cm_median=_median(Float64[leaf[:Width] for leaf in leaves]),
            height_cm=geometry.height_cm,
            crown_width_x_cm=geometry.crown_width_x_cm,
            crown_width_y_cm=geometry.crown_width_y_cm,
        ),
    )
end

function plantgeom_comparison_rows(snapshot, reference=plantgeom_reference_metrics())
    simulated = coffee_comparison_metrics(snapshot)
    specifications = (
        (:trunk_internode_count, "count"),
        (:primary_branch_count, "count"),
        (:primary_branch_metamer_count, "count"),
        (:primary_metamer_median, "metamers per axis"),
        (:primary_metamer_maximum, "metamers per axis"),
        (:primary_length_cm_median, "cm"),
        (:primary_length_cm_maximum, "cm"),
        (:primary_basal_diameter_cm_median, "cm"),
        (:primary_insertion_angle_degrees_median, "degree"),
        (:primary_upturn_degrees_median, "degree"),
        (:secondary_branch_count, "count"),
        (:secondary_branch_metamer_count, "count"),
        (:secondary_metamer_median, "metamers per axis"),
        (:secondary_metamer_maximum, "metamers per axis"),
        (:secondary_basal_diameter_cm_median, "cm"),
        (:secondary_insertion_angle_degrees_median, "degree"),
        (:secondary_upturn_degrees_median, "degree"),
        (:woody_metamer_count, "count"),
        (:developed_leaf_count, "count"),
        (:estimated_leaf_area_m2, "m2"),
        (:leaf_length_cm_median, "cm"),
        (:leaf_width_cm_median, "cm"),
        (:leaf_elevation_degrees_median, "degree"),
        (:trunk_basal_diameter_cm, "cm"),
        (:trunk_apical_diameter_cm, "cm"),
        (:height_cm, "cm"),
        (:crown_width_x_cm, "cm"),
        (:crown_width_y_cm, "cm"),
    )
    return [
        begin
            simulated_value = Float64(getproperty(simulated, metric))
            reference_value = Float64(getproperty(reference, metric))
            (
                metric=string(metric),
                unit,
                amapsim=simulated_value,
                plantgeom=reference_value,
                relative_difference=(simulated_value - reference_value) /
                    reference_value,
            )
        end for (metric, unit) in specifications
    ]
end

function validate_architecture(snapshot)
    metrics = architecture_metrics(snapshot)
    snapshot.horizon == FINAL_HORIZON || return metrics
    metrics.trunk_internode_count == 24 || error("Expected 24 trunk internodes.")
    24 <= metrics.primary_branch_count <= 32 ||
        error("Primary branch count left the declared envelope.")
    10 <= metrics.primary_branch_pair_count <= 16 ||
        error("Primary branch pair count left the declared envelope.")
    210 <= metrics.primary_branch_metamer_count <= 270 ||
        error("Primary-branch metamer count left the Rubi S3 envelope.")
    metrics.first_primary_branch_rank == 7 ||
        error("Primary branching must begin at trunk rank 7.")
    metrics.last_primary_branch_rank == 24 ||
        error("The S3 realization must extend primary branching through trunk rank 24.")
    metrics.primary_metamer_curve_rmse <= 1.5 ||
        error("Primary metamer counts no longer follow the measured positional curve.")
    6 <= metrics.secondary_branch_count <= 26 ||
        error("Secondary branch count left the Rubi S3 envelope.")
    # The fixed seed is a structural guard; the 20-seed mean below is the
    # scientific Rubi acceptance criterion after restoring C++ RNG ordering.
    30 <= metrics.secondary_branch_metamer_count <= 80 ||
        error("Secondary-branch metamer count left the Rubi S3 envelope.")
    540 <= metrics.developed_leaf_count <= 740 ||
        error("Final leaf count left the Rubi S3 envelope.")
    1.2 <= metrics.estimated_leaf_area_m2 <= 2.1 ||
        error("Rubi-allometry leaf area left the declared S3 envelope.")
    metrics.basal_primary_branch_growth_unit_count >
        metrics.apical_primary_branch_growth_unit_count ||
        error("Older basal branches must contain more growth units than apical branches.")
    metrics.basal_primary_branch_internode_count >
        metrics.apical_primary_branch_internode_count ||
        error(
            "More growth units must make basal branches longer " *
            "without lengthening their internodes.",
        )
    metrics.maximum_primary_growth_unit_metamer_count == 3 || error(
        "Primary branch length must vary through growth-unit count, " *
        "not through longer growth units.",
    )
    metrics.primary_birth_chronology_consistent || error(
        "Primary branch birth times must increase with trunk insertion rank.",
    )
    metrics.primary_birth_matches_emission_event || error(
        "Each primary branch must be born in its supporting trunk-metamer event.",
    )
    metrics.primary_shared_time_per_test || error(
        "All PA2 primary branches must use one shared metamer-emission rhythm.",
    )

    primary_branches = _primary_branch_axes(snapshot.result)
    secondary_branches = _secondary_branch_axes(snapshot.result)
    branch_groups = _group_axes_by_bearer(primary_branches)
    all(length(group) in (1, 2) for group in values(branch_groups)) ||
        error("A primary branch rank may realize one or two configured slots.")
    complete_branch_pairs = filter(group -> length(group) == 2, collect(values(branch_groups)))
    all(complete_branch_pairs) do group
        members = sort(group; by=axis -> axis[:WhorlSlot])
        residual = members[1][:PairOppositionResidual]
        isapprox(residual, members[2][:PairOppositionResidual]; atol=1.0e-12) &&
            abs(residual) <= deg2rad(5.0) + 1.0e-12 &&
            isapprox(
                mod(members[2][:Phyllotaxy] - members[1][:Phyllotaxy], 2π),
                π + residual;
                atol=1.0e-12,
            ) &&
            isapprox(
                _angle_distance(
                    members[1][:PairCentrePhyllotaxy],
                    members[2][:PairCentrePhyllotaxy],
                ),
                0.0;
                atol=1.0e-12,
            )
    end || error("Primary branch pairs left their AMAPSim-owned 180 ± 5 degree envelope.")
    pair_centres = sort(
        [
            (
                rank=first(group)[:BearerAxisInternodeIndex],
                phase=first(group)[:PairCentrePhyllotaxy],
            ) for group in complete_branch_pairs
        ];
        by=pair -> pair.rank,
    )
    if !isempty(pair_centres)
        phyllotaxy_step = valueat(
            snapshot.parameters.lateral_productions[1].global_parameters.phyllotaxy_angle,
            0.0,
        )
        anchor = first(pair_centres)
        all(pair_centres) do pair
            expected = anchor.phase + (pair.rank - anchor.rank) * phyllotaxy_step
            isapprox(_angle_distance(pair.phase, expected), 0.0; atol=1.0e-12)
        end || error("Primary pair centres must retain their 90-degree rank sequence.")
    end

    leaves = _coffee_leaves(snapshot.result)
    leaf_groups = _group_axes_by_bearer(leaves)
    complete_leaf_pairs = filter(group -> length(group) == 2, collect(values(leaf_groups)))
    all(complete_leaf_pairs) do group
        isapprox(
            _angle_distance(group[1][:Phyllotaxy], group[2][:Phyllotaxy]),
            π;
            atol=1.0e-5,
        )
    end || error("Complete leaf pairs must retain their 180-degree phase.")

    all(_coffee_leaf_program_axes(snapshot.result)) do axis
        products = _coffee_axis_direct_leaf_products(axis)
        isempty(filter(MultiScaleTreeGraph.traverse(axis, identity)) do node
                node !== axis && MultiScaleTreeGraph.symbol(node) == :Axis
            end) &&
            length(products) <= 1
    end || error(
        "Profile-3 leaf programs must be pending or " *
        "one-Leaf, non-branching axes.",
    )

    all(primary_branches) do axis
        attributes = _attributes(axis)
        get(attributes, :InitialPhysiologicalAge, nothing) == 2 &&
            get(attributes, :Order, nothing) == 1
    end || error("Primary branches must be PA2 axes of branching order 1.")

    primary_ids = Set(MultiScaleTreeGraph.node_id.(primary_branches))
    all(secondary_branches) do axis
        attributes = _attributes(axis)
        get(attributes, :InitialPhysiologicalAge, nothing) == 3 &&
            get(attributes, :Order, nothing) == 2 &&
            get(attributes, :BranchingType, nothing) == "delayed_type_1" &&
            get(attributes, :BearerAxisID, nothing) in primary_ids
    end || error("Secondary branches must be proleptic PA3 children of primary axes.")
    primary_dormancies = getfield.(
        _axis_apical_bud_state.(Ref(snapshot.result), primary_branches),
        :initial_dormancy,
    )
    all(primary_dormancies) do dormancy
        isnothing(dormancy) || (
            iszero(dormancy.growth_unit_delay) &&
            iszero(dormancy.test_delay) &&
            !dormancy.dead
        )
    end || error("PA2 primary branches must remain sylleptic, without dormancy.")
    secondary_dormancies = filter(
        !isnothing,
        getfield.(
            _axis_apical_bud_state.(Ref(snapshot.result), secondary_branches),
            :initial_dormancy,
        ),
    )
    all(secondary_dormancies) do dormancy
        iszero(dormancy.growth_unit_delay) && !dormancy.dead
    end || error("Coffee PA3 dormancy must use the non-fatal test-delay pathway.")
    any(dormancy -> dormancy.test_delay > 0, secondary_dormancies) ||
        error("The canonical coffee seed must realize proleptic PA3 dormancy.")
    growth = snapshot.parameters.axis.growth
    valueat(growth.test_dormancy_trial_count, 1.0) == 0 ||
        error("PA2 primary branches must not receive a dormancy distribution.")
    valueat(growth.test_dormancy_trial_count, 2.0) == -2 ||
        error("PA3 secondary dormancy must use two negative-binomial successes.")
    isapprox(valueat(growth.test_dormancy_probability, 2.0), 0.65) ||
        error("PA3 secondary dormancy probability changed unexpectedly.")
    metrics.leaves_on_secondary_branches_count > 0 ||
    error("Secondary branches must bear leaves.")
    all(leaves) do leaf
        attributes = _attributes(leaf)
        get(attributes, :PhysiologicalAge, nothing) == 4 &&
            get(attributes, :Lifespan, 0.0) > 0 &&
            AMAPSim.organ_is_active(leaf) &&
            get(attributes, :State, nothing) === nothing &&
            get(attributes, :Nature, nothing) === nothing &&
            get(attributes, :Order, nothing) === nothing
    end || error("S3 native Leaves must be active PA4 organs without axis state.")
    radial = secondary_growth_metrics(snapshot)
    radial.allometry_applied || error(
        "Every S3 woody internode must receive secondary-growth allometry.",
    )
    radial.taper_consistent || error(
        "S3 woody diameters must decrease monotonically toward axis tips.",
    )
    abs(
        radial.trunk_basal_area_cm2 - RUBI_S3_TARGETS.trunk_basal_area_cm2.mean,
    ) <= RUBI_S3_95_CI_MULTIPLIER * RUBI_S3_TARGETS.trunk_basal_area_cm2.se ||
        error("S3 trunk basal area left the Rubi mean-confidence envelope.")
    return metrics
end

function validate_plantgeom_comparison(snapshot)
    snapshot.horizon == PLANTGEOM_COMPARISON_HORIZON || throw(ArgumentError(
        "PlantGeom comparison requires horizon $PLANTGEOM_COMPARISON_HORIZON",
    ))
    metrics = late_architecture_metrics(snapshot)
    target = PLANTGEOM_RUBI_TARGETS
    metrics.trunk_internode_count == target.trunk_metamers ||
        error("Comparison trunk metamer count left the PlantGeom target.")
    0.70 * target.primary_branches <= metrics.primary_branch_count <=
        1.15 * target.primary_branches ||
        error("Comparison primary-axis count left the declared specimen envelope.")
    0.70 * target.primary_metamers <= metrics.primary_branch_metamer_count <=
        1.15 * target.primary_metamers ||
        error("Comparison primary metamer count left the specimen envelope.")
    0.55 * target.secondary_branches <= metrics.secondary_branch_count <=
        1.20 * target.secondary_branches ||
        error("Comparison secondary-axis count left the declared specimen envelope.")
    0.60 * target.secondary_metamers <= metrics.secondary_branch_metamer_count <=
        1.20 * target.secondary_metamers ||
        error("Comparison secondary metamer count left the specimen envelope.")
    0.65 * target.woody_metamers <= metrics.woody_metamer_count <=
        1.20 * target.woody_metamers ||
        error("Comparison woody metamer count left the specimen envelope.")
    0.80 * target.leaves <= metrics.developed_leaf_count <= 1.40 * target.leaves ||
        error("Comparison active-leaf count left the specimen envelope.")
    metrics.basal_primary_branch_growth_unit_count >
        metrics.apical_primary_branch_growth_unit_count || error(
        "The PlantGeom comparison must retain the chronological primary gradient.",
    )
    radial = secondary_growth_metrics(snapshot)
    radial.allometry_applied && radial.taper_consistent || error(
        "The PlantGeom comparison requires complete monotone radial allometry.",
    )
    isapprox(
        radial.trunk_basal_diameter_cm,
        target.trunk_basal_diameter_cm;
        rtol=0.10,
    ) || error("Comparison trunk basal diameter left the 10% specimen envelope.")
    return metrics
end

function validate_continuing_architecture(snapshot, comparison_snapshot)
    snapshot.horizon == CONTINUATION_AUDIT_HORIZON || throw(ArgumentError(
        "continuation audit requires horizon $CONTINUATION_AUDIT_HORIZON",
    ))
    comparison_snapshot.horizon == PLANTGEOM_COMPARISON_HORIZON ||
        throw(ArgumentError("continuation audit requires the PlantGeom comparison snapshot"))
    metrics = late_architecture_metrics(snapshot)
    comparison = late_architecture_metrics(comparison_snapshot)
    for field in (
        :trunk_internode_count,
        :primary_branch_count,
        :primary_branch_metamer_count,
        :secondary_branch_count,
        :secondary_branch_metamer_count,
        :woody_metamer_count,
    )
        getproperty(metrics, field) > getproperty(comparison, field) ||
            error("$field must continue increasing after the comparison horizon.")
    end
    metrics.basal_primary_branch_growth_unit_count >
        comparison.basal_primary_branch_growth_unit_count || error(
        "The oldest primary branches must continue producing growth units.",
    )
    structural_axes = vcat(
        [snapshot.result.topology.axis],
        _primary_branch_axes(snapshot.result),
        _secondary_branch_axes(snapshot.result),
    )
    all(structural_axes) do axis
        !_axis_apical_bud_state(snapshot.result, axis).ended
    end || error("No PA1, PA2, or PA3 apex may be ended at horizon 8.")
    radial = secondary_growth_metrics(snapshot)
    comparison_radial = secondary_growth_metrics(comparison_snapshot)
    radial.trunk_basal_diameter_cm > comparison_radial.trunk_basal_diameter_cm ||
        error("Trunk diameter must continue increasing after horizon 5.")
    return metrics
end

function validate_geometry(snapshot; check_idempotence::Bool=false)
    rows = geometry_table(snapshot.result)
    all(rows) do row
        row.geometric_length > 0 && all(isfinite, (
            row.base_x,
            row.base_y,
            row.base_z,
            row.tip_x,
            row.tip_y,
            row.tip_z,
            row.geometric_length,
        ))
    end || error("All realized organs must have finite positive geometry.")

    leaves = _coffee_leaves(snapshot.result; active_only=true)
    all(leaf -> leaf[:geometry] isa PlantGeom.Geometry, leaves) ||
        error("Every leaf must use reference-mesh geometry.")
    all(leaf -> leaf[:geometry].ref_mesh === COFFEE_LEAF_PROTOTYPE.ref_mesh, leaves) ||
        error("All leaves must share the canonical reference mesh.")
    all(leaf -> get(_attributes(leaf), :DorsiventralRollApplied, false), leaves) ||
        error("Every leaf must receive the example's dorsiventral blade roll.")
    all(leaves) do leaf
        matrix = PlantGeom.get_transformation_matrix(
            leaf[:geometry].transformation;
            coordinate_scale=1.0,
        )
        linear = matrix[1:3, 1:3]
        normal = linear[:, 3] / norm(linear[:, 3])
        normal[3] >= -1.0e-10
    end || error("Leaf upper surfaces must face the non-negative world-Z hemisphere.")
    all(leaf -> 3.5 <= leaf[:Length] <= 1.15 * COFFEE_LEAF_TOTAL_LENGTH_CM, leaves) ||
        error("Leaf lengths left the configured maturity envelope.")
    all(leaf -> 3.0 <= leaf[:Width] <= 1.12 * COFFEE_LEAF_WIDTH_CM, leaves) ||
        error("Leaf widths left the configured maturity envelope.")
    all(leaves) do leaf
        all(isfinite, (
            leaf[:MatureLengthScale],
            leaf[:MatureWidthScale],
            leaf[:LeafCurvatureScale],
            leaf[:LeafPitchOffset],
            leaf[:LeafRollOffset],
        ))
    end || error("AMAPSim leaf-trait realizations must remain finite.")

    wood = filter(_developed_internodes(snapshot.result.topology.scene)) do node
        get(_attributes(node), :OrganKind, nothing) == :wood
    end
    all(node -> node[:geometry] isa PlantGeom.ExtrudedTubeGeometry, wood) ||
        error("Every woody organ must retain tube geometry.")
    all(wood) do node
        node[:SecondaryGrowthApplied] === true &&
            node[:Width] >= node[:PrimaryGrowthDiameter] &&
            node[:PipeModelCrossSectionArea] >=
            pi * node[:PrimaryGrowthDiameter]^2 / 4
    end || error("Every woody organ must retain valid secondary-growth attributes.")
    all(filter(row -> row.organ_kind == :wood, rows)) do row
        row.base_width + 1.0e-12 >= row.top_width
    end || error("Woody geometry must taper from base to tip.")

    structural_laterals = vcat(
        _primary_branch_axes(snapshot.result),
        _secondary_branch_axes(snapshot.result),
    )
    all(structural_laterals) do axis
        attributes = _attributes(axis)
        haskey(attributes, :PostureInsertionAngle) &&
            haskey(attributes, :TropicUpturnAngle) &&
            isfinite(axis[:PostureInsertionAngle]) &&
            isfinite(axis[:TropicUpturnAngle]) &&
            all(_axis_internodes(axis)) do internode
                haskey(_attributes(internode), :TropicUpturnIncrement) &&
                    haskey(_attributes(internode), :GravityBendingAngle) &&
                    isfinite(internode[:TropicUpturnIncrement]) &&
                    isfinite(internode[:GravityBendingAngle])
            end
    end || error(
        "AMAPSim must realize finite insertion and upturn attributes on every lateral axis.",
    )

    if snapshot.horizon >= last(DEVELOPMENTAL_HORIZONS)
        posture = posture_metrics(snapshot)
        45.0 <= posture.primary_insertion_angle_degrees_median <= 60.0 ||
            error("Median PA2 insertion left the PlantGeom-informed envelope.")
        2.0 <= posture.primary_upturn_degrees_median <= 12.0 ||
            error("Median PA2 upturn left the PlantGeom-informed envelope.")
        if !isempty(_secondary_branch_axes(snapshot.result))
            55.0 <= posture.secondary_insertion_angle_degrees_median <= 65.0 ||
                error("Median PA3 insertion left the PlantGeom-informed envelope.")
            0.0 <= posture.secondary_upturn_degrees_median <= 4.0 ||
                error("Median PA3 upturn left the PlantGeom-informed envelope.")
        end
        -20.0 <= posture.leaf_elevation_degrees_median <= 0.0 ||
            error(
                "Median leaf elevation must express the configured slightly drooping posture.",
            )
    end

    reference_coordinates = PlantGeom.GeometryBasics.coordinates(
        COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh,
    )
    all(point -> all(isfinite, point), reference_coordinates) ||
        error("The canonical leaf mesh contains non-finite vertices.")
    _mesh_area(COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh) > 0 ||
        error("The canonical leaf mesh must have positive area.")

    if check_idempotence
        nodes = filter(
            MultiScaleTreeGraph.traverse(snapshot.result.topology.scene, identity),
        ) do node
            MultiScaleTreeGraph.symbol(node) in (:Internode, :Leaf) || return false
            geometry = get(_attributes(node), :geometry, nothing)
            return geometry !== nothing && !ismissing(geometry)
        end
        sort!(nodes; by=MultiScaleTreeGraph.node_id)
        before = Dict(
            MultiScaleTreeGraph.node_id(node) =>
                PlantGeom.transformation_matrix4(node[:geometry].transformation) for
            node in nodes
        )
        build_geometry!(
            snapshot.result;
            parameters=nothing,
            rng=AMAPSim.stochastic_stream(snapshot.seed, :coffee_geometry),
            internode_sides=8,
            cap_ends=true,
            organ_prototypes=Dict(:Leaf => coffee_leaf_prototype()),
        )
        orient_leaf_laminae!(snapshot.result)
        for node in nodes
            after = PlantGeom.transformation_matrix4(node[:geometry].transformation)
            before[MultiScaleTreeGraph.node_id(node)] ≈ after ||
                error("Geometry reconstruction is not idempotent.")
        end
    end
    return geometry_metrics(snapshot)
end

function ensemble_summary(
    seeds=ENSEMBLE_SEEDS;
    horizon::Real=FINAL_HORIZON,
    parameters=coffee_parameters(),
    validate_individuals::Bool=true,
    validate_population::Bool=seeds == ENSEMBLE_SEEDS,
)
    rows = map(seeds) do seed
        snapshot = grow_coffee(
            horizon;
            seed,
            parameters=deepcopy(parameters),
            reconstruct_geometry=false,
        )
        metrics = merge(
            architecture_metrics(snapshot),
            (
                trunk_basal_area_cm2=
                    secondary_growth_metrics(snapshot).trunk_basal_area_cm2,
            ),
        )
        # These broad individual bounds reject degenerate plants without
        # treating the observed mean-confidence interval as an individual law.
        passed = metrics.trunk_internode_count == 24 &&
                 20 <= metrics.primary_branch_count <= 34 &&
                 150 <= metrics.primary_branch_metamer_count <= 300 &&
                 metrics.first_primary_branch_rank == 7 &&
                 22 <= metrics.last_primary_branch_rank <= 24 &&
                 metrics.primary_metamer_curve_rmse <= 2.0 &&
                 1 <= metrics.secondary_branch_count <= 30 &&
                 1 <= metrics.secondary_branch_metamer_count <= 110 &&
                 400 <= metrics.developed_leaf_count <= 850 &&
                 metrics.maximum_primary_growth_unit_metamer_count == 3 &&
                 metrics.primary_birth_chronology_consistent &&
                 metrics.primary_birth_matches_emission_event &&
                 metrics.primary_shared_time_per_test &&
                 metrics.basal_primary_branch_growth_unit_count >
                 metrics.apical_primary_branch_growth_unit_count &&
                 metrics.basal_primary_branch_internode_count >
                    metrics.apical_primary_branch_internode_count
        merge(metrics, (; passed))
    end
    validate_individuals && !all(row -> row.passed, rows) &&
        error("At least one predeclared ensemble seed failed.")

    if validate_population
        target_fields = (
            trunk_internode_count=RUBI_S3_TARGETS.trunk_metamers,
            primary_branch_count=RUBI_S3_TARGETS.primary_branches,
            primary_branch_metamer_count=RUBI_S3_TARGETS.primary_metamers,
            secondary_branch_count=RUBI_S3_TARGETS.secondary_branches,
            secondary_branch_metamer_count=RUBI_S3_TARGETS.secondary_metamers,
            developed_leaf_count=RUBI_S3_TARGETS.leaves,
            estimated_leaf_area_m2=RUBI_S3_TARGETS.leaf_area_m2,
        )
        for (field, target) in pairs(target_fields)
            ensemble_mean =
                sum(Float64(getproperty(row, field)) for row in rows) / length(rows)
            inside_confidence_envelope =
                abs(ensemble_mean - target.mean) <=
                RUBI_S3_95_CI_MULTIPLIER * target.se
            inside_confidence_envelope || error(
                "Ensemble mean for $field left the Rubi S3 95% mean-confidence envelope.",
            )
        end
    end
    return rows
end
