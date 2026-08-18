using AMAPSim
using AMAPSim.Modeling: valueat
using Distributions: Normal, Uniform, truncated
using LinearAlgebra
using MultiScaleTreeGraph
using PlantGeom
using SHA
using TOML
using Tables

include(joinpath(@__DIR__, "geometry", "coffee_leaf_reference.jl"))

const EXAMPLE_DIR = @__DIR__
const REPOSITORY_ROOT = normpath(joinpath(EXAMPLE_DIR, "..", ".."))
const PARAMETER_PATH = joinpath(EXAMPLE_DIR, "input", "coffee_demo.fpa")
const PROVENANCE_PATH = joinpath(EXAMPLE_DIR, "input", "parameter_provenance.toml")
const DEFAULT_OUTPUT_DIR = joinpath(EXAMPLE_DIR, "output")

const CANONICAL_SEED = 2026
const DEVELOPMENTAL_HORIZONS = (1, 2, 3)
const FINAL_HORIZON = last(DEVELOPMENTAL_HORIZONS)
const ENSEMBLE_SEEDS = collect(CANONICAL_SEED:(CANONICAL_SEED + 19))
const LEAF_EXPANSION_HORIZON = 1.0
const COFFEE_LEAF_TRAIT_DISTRIBUTIONS = [
    AMAPSim.AttributeDistribution(
        :MatureLengthScale,
        truncated(Normal(1.0, 0.06), 0.85, 1.15),
    ),
    AMAPSim.AttributeDistribution(
        :MatureWidthScale,
        truncated(Normal(1.0, 0.05), 0.88, 1.12),
    ),
    AMAPSim.AttributeDistribution(:LeafCurvatureScale, Uniform(0.75, 1.25)),
    AMAPSim.AttributeDistribution(
        :LeafPitchOffset,
        truncated(Normal(0.0, deg2rad(4.0)), deg2rad(-10.0), deg2rad(10.0)),
    ),
    AMAPSim.AttributeDistribution(
        :LeafRollOffset,
        truncated(Normal(0.0, deg2rad(6.0)), deg2rad(-15.0), deg2rad(15.0)),
    ),
]

_attributes(node) = MultiScaleTreeGraph.node_attributes(node)

function _csv_cell(value)
    ismissing(value) && return ""
    text = string(value)
    if occursin(',', text) || occursin('"', text) || occursin('\n', text)
        escaped = replace(text, "\"" => "\"\"")
        return "\"" * escaped * "\""
    end
    return text
end

function write_csv(path, table)
    rows = Tables.rowtable(table)
    isempty(rows) && error("Cannot infer CSV columns from an empty table.")
    names = propertynames(first(rows))
    open(path, "w") do io
        write(io, join(string.(names), ','), '\n')
        for row in rows
            write(io, join((_csv_cell(getproperty(row, name)) for name in names), ','), '\n')
        end
    end
    return path
end

function _owning_axis(node)
    current = MultiScaleTreeGraph.parent(node)
    while current !== nothing && MultiScaleTreeGraph.symbol(current) != :Axis
        current = MultiScaleTreeGraph.parent(current)
    end
    return current
end

function _developed_internodes(root)
    return filter(MultiScaleTreeGraph.traverse(root, identity)) do node
        MultiScaleTreeGraph.symbol(node) == :Internode || return false
        return get(_attributes(node), :RuntimeScaffold, false) !== true
    end
end

function _axis_internodes(axis)
    return filter(_developed_internodes(axis)) do node
        _owning_axis(node) === axis
    end
end

function _axis_growth_units(axis)
    return filter(MultiScaleTreeGraph.traverse(axis, identity)) do node
        MultiScaleTreeGraph.symbol(node) == :GrowthUnit || return false
        return _owning_axis(node) === axis
    end
end

function _axes(result)
    return filter(MultiScaleTreeGraph.traverse(result.topology.scene, identity)) do node
        MultiScaleTreeGraph.symbol(node) == :Axis
    end
end

function _leaf_axes(result)
    return filter(_axes(result)) do axis
        get(_attributes(axis), :Nature, nothing) == 2
    end
end

function _branch_axes(result)
    return filter(_axes(result)) do axis
        get(_attributes(axis), :LateralProductionIndex, nothing) == 1
    end
end

function realize_coffee_variability!(result)
    leaf_axes = sort(_leaf_axes(result); by=MultiScaleTreeGraph.node_id)
    AMAPSim.realize_attributes!(
        leaf_axes,
        COFFEE_LEAF_TRAIT_DISTRIBUTIONS;
        seed=result.seed,
        stream=:coffee_leaf_traits,
    )
    return result
end

function apply_leaf_dimensions!(result, horizon::Real)
    for axis in _leaf_axes(result)
        birth_time = get(_attributes(axis), :BirthTime, 0.0)
        birth_time isa Real || throw(ArgumentError("leaf BirthTime must be real"))
        maturity = clamp(
            (Float64(horizon) - Float64(birth_time)) / LEAF_EXPANSION_HORIZON,
            0.35,
            1.0,
        )
        mature_length_scale = axis[:MatureLengthScale]
        mature_width_scale = axis[:MatureWidthScale]
        curvature_scale = axis[:LeafCurvatureScale]
        for leaf in _axis_internodes(axis)
            leaf[:OrganKind] = :leaf
            leaf[:MaturityScale] = maturity
            leaf[:MatureLengthScale] = mature_length_scale
            leaf[:MatureWidthScale] = mature_width_scale
            leaf[:LeafCurvatureScale] = curvature_scale
            leaf[:LeafPitchOffset] = axis[:LeafPitchOffset]
            leaf[:LeafRollOffset] = axis[:LeafRollOffset]
            leaf[:LeafBladeLength] =
                COFFEE_LEAF_BLADE_LENGTH_CM * maturity * mature_length_scale
            leaf[:PetioleLength] =
                (COFFEE_LEAF_TOTAL_LENGTH_CM - COFFEE_LEAF_BLADE_LENGTH_CM) *
                maturity * mature_length_scale
            leaf[:Length] =
                COFFEE_LEAF_TOTAL_LENGTH_CM * maturity * mature_length_scale
            leaf[:Width] =
                COFFEE_LEAF_WIDTH_CM * (0.55 + 0.45 * maturity) * mature_width_scale
            leaf[:Thickness] = COFFEE_LEAF_CURVATURE_DEPTH_CM * curvature_scale
        end
    end
    return result
end

function orient_leaf_laminae!(result)
    world_up = [0.0, 0.0, 1.0]
    for axis in _leaf_axes(result), leaf in _axis_internodes(axis)
        geometry = leaf[:geometry]
        geometry isa PlantGeom.Geometry ||
            error("Leaf dorsiventral orientation requires reference-mesh geometry.")
        transformation = geometry.transformation
        linear = Matrix{Float64}(transformation.linear)
        scales = [norm(linear[:, index]) for index in 1:3]
        all(>(0.0), scales) || error("Leaf transformation scales must be positive.")

        midrib = linear[:, 1] / scales[1]
        normal = world_up - dot(world_up, midrib) * midrib
        if norm(normal) <= 1.0e-10
            normal = linear[:, 3] / scales[3]
        else
            normal /= norm(normal)
        end
        secondary = cross(normal, midrib)
        secondary /= norm(secondary)
        normal = cross(midrib, secondary)
        normal /= norm(normal)

        pitch = Float64(leaf[:LeafPitchOffset])
        pitched_midrib =
            cos(pitch) * midrib + sin(pitch) * cross(secondary, midrib)
        pitched_normal =
            cos(pitch) * normal + sin(pitch) * cross(secondary, normal)
        midrib = pitched_midrib / norm(pitched_midrib)
        normal = pitched_normal / norm(pitched_normal)

        roll = Float64(leaf[:LeafRollOffset])
        normal = cos(roll) * normal + sin(roll) * cross(midrib, normal)
        normal /= norm(normal)
        secondary = cross(normal, midrib)
        secondary /= norm(secondary)
        normal = cross(midrib, secondary)
        normal /= norm(normal)
        normal[3] < 0 && (secondary .*= -1; normal .*= -1)

        oriented_linear = hcat(
            midrib * scales[1],
            secondary * scales[2],
            normal * scales[3],
        )
        oriented_transformation = typeof(transformation)(
            oriented_linear,
            transformation.translation,
        )
        leaf[:geometry] = typeof(geometry)(
            geometry.ref_mesh,
            oriented_transformation,
            geometry.dUp,
            geometry.dDwn,
        )
        leaf[:DorsiventralRollApplied] = true
    end
    return result
end

function grow_coffee(
    horizon::Real=FINAL_HORIZON;
    seed::Integer=CANONICAL_SEED,
    reconstruct_geometry::Bool=true,
)
    parameters = read_parameters(PARAMETER_PATH)
    result = generate_plant(parameters; stage=horizon, seed)
    realize_coffee_variability!(result)
    apply_leaf_dimensions!(result, horizon)
    if reconstruct_geometry
        build_geometry!(
            result;
            parameters,
            rng=AMAPSim.stochastic_stream(seed, :coffee_geometry),
            internode_sides=8,
            cap_ends=true,
            organ_prototypes=Dict(:Leaf => coffee_leaf_prototype()),
        )
        orient_leaf_laminae!(result)
    end
    return (; horizon=Float64(horizon), seed=Int(seed), parameters, result)
end

function architecture_metrics(snapshot)
    result = snapshot.result
    branches = _branch_axes(result)
    leaves = _leaf_axes(result)
    trunk = result.topology.axis
    branch_bearers = sort(Int[
        get(_attributes(axis), :BearerAxisInternodeIndex, 0) for axis in branches
    ])
    pair_counts = Dict{Int,Int}()
    for bearer in branch_bearers
        pair_counts[bearer] = get(pair_counts, bearer, 0) + 1
    end
    leaf_internode_count = sum(length(_axis_internodes(axis)) for axis in leaves; init=0)
    branch_growth_unit_counts = length.(_axis_growth_units.(branches))
    basal_rank = isempty(branch_bearers) ? nothing : first(branch_bearers)
    apical_rank = isempty(branch_bearers) ? nothing : last(branch_bearers)
    basal_branches = isnothing(basal_rank) ? Any[] : filter(
        axis -> axis[:BearerAxisInternodeIndex] == basal_rank,
        branches,
    )
    apical_branches = isnothing(apical_rank) ? Any[] : filter(
        axis -> axis[:BearerAxisInternodeIndex] == apical_rank,
        branches,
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
        trunk_internode_count=length(_axis_internodes(trunk)),
        primary_branch_count=length(branches),
        primary_branch_pair_count=count(==(2), values(pair_counts)),
        first_primary_branch_rank=isempty(branch_bearers) ? missing : first(branch_bearers),
        last_primary_branch_rank=isempty(branch_bearers) ? missing : last(branch_bearers),
        leaf_axis_count=length(leaves),
        developed_leaf_count=leaf_internode_count,
        minimum_primary_branch_growth_unit_count=
            isempty(branch_growth_unit_counts) ? missing : minimum(branch_growth_unit_counts),
        maximum_primary_branch_growth_unit_count=
            isempty(branch_growth_unit_counts) ? missing : maximum(branch_growth_unit_counts),
        basal_primary_branch_growth_unit_count=basal_growth_units,
        apical_primary_branch_growth_unit_count=apical_growth_units,
        basal_primary_branch_internode_count=basal_internodes,
        apical_primary_branch_internode_count=apical_internodes,
        total_axis_count=length(_axes(result)),
        developed_internode_count=length(_developed_internodes(result.topology.scene)),
    )
end

_angle_distance(a, b) = abs(mod(Float64(a) - Float64(b) + π, 2π) - π)

function _group_axes_by_bearer(axes)
    groups = Dict{Int,Vector{Any}}()
    for axis in axes
        bearer = Int(get(_attributes(axis), :BearerInternodeID, 0))
        push!(get!(groups, bearer, Any[]), axis)
    end
    return groups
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

function validate_architecture(snapshot)
    metrics = architecture_metrics(snapshot)
    snapshot.horizon == FINAL_HORIZON || return metrics
    metrics.trunk_internode_count == 24 || error("Expected 24 trunk internodes.")
    28 <= metrics.primary_branch_count <= 32 ||
        error("Primary branch count left the declared envelope.")
    12 <= metrics.primary_branch_pair_count <= 16 ||
        error("Primary branch pair count left the declared envelope.")
    metrics.first_primary_branch_rank == 7 ||
        error("Primary branching must begin at trunk rank 7.")
    metrics.last_primary_branch_rank == 22 ||
        error("Primary branching must extend through trunk rank 22.")
    380 <= metrics.developed_leaf_count <= 425 ||
        error("Final leaf count left the declared envelope.")
    metrics.basal_primary_branch_growth_unit_count >
        metrics.apical_primary_branch_growth_unit_count ||
        error("Older basal branches must contain more growth units than apical branches.")
    metrics.basal_primary_branch_internode_count >
        metrics.apical_primary_branch_internode_count ||
        error(
            "More growth units must make basal branches longer " *
            "without lengthening their internodes.",
        )

    branch_groups = _group_axes_by_bearer(_branch_axes(snapshot.result))
    all(length(group) in (1, 2) for group in values(branch_groups)) ||
        error("A primary branch rank may realize one or two configured slots.")
    complete_branch_pairs = filter(group -> length(group) == 2, collect(values(branch_groups)))
    all(complete_branch_pairs) do group
        isapprox(
            _angle_distance(group[1][:Phyllotaxy], group[2][:Phyllotaxy]),
            π;
            atol=1.0e-5,
        )
    end || error("Primary branch pairs must retain their 180-degree phase.")
    for slot in (1, 2)
        phyllotaxy_step = valueat(
            snapshot.parameters.lateral_productions[1].global_parameters.phyllotaxy_angle,
            0.0,
        )
        slot_axes = sort(
            [axis for axis in _branch_axes(snapshot.result) if axis[:WhorlSlot] == slot];
            by=axis -> axis[:BearerAxisInternodeIndex],
        )
        isempty(slot_axes) && continue
        anchor = first(slot_axes)
        anchor_rank = anchor[:BearerAxisInternodeIndex]
        all(slot_axes) do axis
            rank_delta = axis[:BearerAxisInternodeIndex] - anchor_rank
            expected = anchor[:Phyllotaxy] + rank_delta * phyllotaxy_step
            isapprox(_angle_distance(axis[:Phyllotaxy], expected), 0.0; atol=1.0e-5)
        end || error("Primary branch slots must retain their 90-degree rank sequence.")
    end

    leaf_groups = _group_axes_by_bearer(_leaf_axes(snapshot.result))
    complete_leaf_pairs = filter(group -> length(group) == 2, collect(values(leaf_groups)))
    all(complete_leaf_pairs) do group
        isapprox(
            _angle_distance(group[1][:Phyllotaxy], group[2][:Phyllotaxy]),
            π;
            atol=1.0e-5,
        )
    end || error("Complete leaf pairs must retain their 180-degree phase.")

    all(_leaf_axes(snapshot.result)) do axis
        isempty(filter(MultiScaleTreeGraph.traverse(axis, identity)) do node
            node !== axis && MultiScaleTreeGraph.symbol(node) == :Axis
        end) && length(_axis_internodes(axis)) <= 1
    end || error("Nature-2 leaf axes must be pending or one-organ, non-branching axes.")

    all(_branch_axes(snapshot.result)) do axis
        attributes = _attributes(axis)
        get(attributes, :PhysiologicalAge, nothing) == 2 &&
            get(attributes, :Order, nothing) == 1
    end || error("Primary branches must be PA2 axes of branching order 1.")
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

    leaves = reduce(vcat, _axis_internodes.(_leaf_axes(snapshot.result)); init=Any[])
    all(leaf -> leaf[:geometry] isa PlantGeom.Geometry, leaves) ||
        error("Every leaf must use reference-mesh geometry.")
    all(leaf -> leaf[:geometry].ref_mesh === COFFEE_LEAF_PROTOTYPE.ref_mesh, leaves) ||
        error("All leaves must share the canonical reference mesh.")
    all(leaf -> get(_attributes(leaf), :DorsiventralRollApplied, false), leaves) ||
        error("Every leaf must receive the example's dorsiventral blade roll.")
    all(leaves) do leaf
        linear = leaf[:geometry].transformation.linear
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

    reference_coordinates = PlantGeom.GeometryBasics.coordinates(
        COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh,
    )
    all(point -> all(isfinite, point), reference_coordinates) ||
        error("The canonical leaf mesh contains non-finite vertices.")
    _mesh_area(COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh) > 0 ||
        error("The canonical leaf mesh must have positive area.")

    if check_idempotence
        nodes = _developed_internodes(snapshot.result.topology.scene)
        before = Dict(
            MultiScaleTreeGraph.node_id(node) =>
                PlantGeom.transformation_matrix4(node[:geometry].transformation) for
            node in nodes
        )
        build_geometry!(
            snapshot.result;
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

function parameter_summary(parameters)
    axis = parameters.axis
    branches, leaves = parameters.lateral_productions
    return [
        (
            name="trunk/branch/leaf maximum growth-unit count",
            value="1 / 4 / 1",
            unit="growth units",
            evidence="authored",
        ),
        (
            name="trunk/branch/leaf tests per growth unit",
            value="24 / 4 / 1",
            unit="metamers or organs",
            evidence="tuned",
        ),
        (
            name="trunk/branch/leaf organ length",
            value="5 / 3.3 / 13",
            unit="cm",
            evidence="observed range plus tuned",
        ),
        (
            name="trunk/branch/leaf width or diameter",
            value="0.9 / 0.45 / 5",
            unit="cm",
            evidence="observed range plus authored",
        ),
        (
            name="PA2 insertion angle",
            value=string(round(
                rad2deg(valueat(axis.geometry.initial_organ_insertion_angle, 1.0));
                digits=1,
            )),
            unit="degrees",
            evidence="observed range",
        ),
        (
            name="PA3 insertion angle",
            value=string(round(
                rad2deg(valueat(axis.geometry.initial_organ_insertion_angle, 2.0));
                digits=1,
            )),
            unit="degrees",
            evidence="authored",
        ),
        (
            name="first primary branch rank",
            value=string(valueat(branches.global_parameters.production_start, 0.0)),
            unit="trunk rank",
            evidence="observed range",
        ),
        (
            name="primary branches per eligible rank",
            value=string(valueat(branches.global_parameters.axillary_count, 0.0)),
            unit="axes",
            evidence="derived",
        ),
        (
            name="primary branch realization probability",
            value=string(valueat(branches.global_parameters.axillary_probability, 0.0)),
            unit="probability",
            evidence="authored",
        ),
        (
            name="leaves per metamer",
            value=string(valueat(leaves.global_parameters.axillary_count, 0.0)),
            unit="axes",
            evidence="observed",
        ),
        (
            name="leaf realization probability",
            value=string(valueat(leaves.global_parameters.axillary_probability, 0.0)),
            unit="probability",
            evidence="authored",
        ),
        (
            name="successive pair rotation",
            value=string(round(
                rad2deg(valueat(leaves.global_parameters.phyllotaxy_angle, 0.0));
                digits=1,
            )),
            unit="degrees",
            evidence="observed",
        ),
    ]
end

function ensemble_summary(seeds=ENSEMBLE_SEEDS)
    rows = map(seeds) do seed
        snapshot = grow_coffee(FINAL_HORIZON; seed, reconstruct_geometry=false)
        metrics = architecture_metrics(snapshot)
        passed = metrics.trunk_internode_count == 24 &&
                 28 <= metrics.primary_branch_count <= 32 &&
                 12 <= metrics.primary_branch_pair_count <= 16 &&
                 metrics.first_primary_branch_rank == 7 &&
                 metrics.last_primary_branch_rank == 22 &&
                 380 <= metrics.developed_leaf_count <= 425 &&
                 metrics.basal_primary_branch_growth_unit_count >
                    metrics.apical_primary_branch_growth_unit_count &&
                 metrics.basal_primary_branch_internode_count >
                    metrics.apical_primary_branch_internode_count
        merge(metrics, (; passed))
    end
    all(row -> row.passed, rows) || error("At least one predeclared ensemble seed failed.")
    return rows
end

function _transformed_point(geometry, point)
    matrix = PlantGeom.transformation_matrix4(geometry.transformation)
    transformed = matrix * [point[1], point[2], point[3], 1.0]
    return (transformed[1], transformed[2], transformed[3])
end

function _projection_basis(azimuth, elevation)
    right = (cos(azimuth), sin(azimuth), 0.0)
    view = (
        -sin(azimuth) * cos(elevation),
        cos(azimuth) * cos(elevation),
        sin(elevation),
    )
    up = (
        right[2] * view[3] - right[3] * view[2],
        right[3] * view[1] - right[1] * view[3],
        right[1] * view[2] - right[2] * view[1],
    )
    return right, up, view
end

_dot3(a, b) = a[1] * b[1] + a[2] * b[2] + a[3] * b[3]

function _leaf_outline_coordinates(ref_mesh)
    coordinates = PlantGeom.GeometryBasics.coordinates(ref_mesh.mesh)
    column_count = 11
    length(coordinates) % column_count == 0 ||
        error("The coffee reference mesh grid changed; update the SVG outline sampler.")
    lower = coordinates[1:column_count:end]
    upper = coordinates[column_count:column_count:end]
    return vcat(lower[1:2:end], reverse(upper[1:2:end]))
end

function render_snapshot(
    snapshot,
    path;
    azimuth=0.78,
    elevation=0.38,
    width::Integer=820,
    height::Integer=900,
)
    endswith(lowercase(path), ".svg") ||
        throw(ArgumentError("the dependency-free coffee renderer writes SVG files"))
    right, up, view = _projection_basis(azimuth, elevation)
    leaf_outline = _leaf_outline_coordinates(COFFEE_LEAF_PROTOTYPE.ref_mesh)
    geometry_rows = Dict(row.internode_id => row for row in geometry_table(snapshot.result))
    shapes = NamedTuple[]

    for node in _developed_internodes(snapshot.result.topology.scene)
        geometry = node[:geometry]
        kind = get(_attributes(node), :OrganKind, :wood)
        if kind == :leaf
            world = [_transformed_point(geometry, point) for point in leaf_outline]
            projected = [(_dot3(point, right), _dot3(point, up)) for point in world]
            depth = sum(_dot3(point, view) for point in world) / length(world)
            push!(shapes, (; kind=:leaf, projected, depth, model_width=0.0))
        else
            row = geometry_rows[MultiScaleTreeGraph.node_id(node)]
            world = [
                (row.base_x, row.base_y, row.base_z),
                (row.tip_x, row.tip_y, row.tip_z),
            ]
            projected = [(_dot3(point, right), _dot3(point, up)) for point in world]
            depth = sum(_dot3(point, view) for point in world) / length(world)
            model_width = Float64(row.top_width)
            push!(shapes, (; kind=:wood, projected, depth, model_width))
        end
    end
    isempty(shapes) && error("Cannot render an empty plant.")

    all_points = reduce(vcat, getfield.(shapes, :projected))
    umin, umax = extrema(first.(all_points))
    vmin, vmax = extrema(last.(all_points))
    margin = 32.0
    title_height = 34.0
    scale = min(
        (width - 2margin) / max(umax - umin, eps()),
        (height - 2margin - title_height) / max(vmax - vmin, eps()),
    )
    screen(point) = (
        margin + (point[1] - umin) * scale,
        height - margin - (point[2] - vmin) * scale,
    )
    number(value) = string(round(value; digits=2))

    mkpath(dirname(path))
    open(path, "w") do io
        write(io, """<svg xmlns="http://www.w3.org/2000/svg" width="$width" height="$height" viewBox="0 0 $width $height" role="img" aria-labelledby="title description">
<title id="title">AMAPSim coffee plant at developmental horizon $(snapshot.horizon)</title>
<desc id="description">Original vector projection generated from the realized PlantGeom transforms for seed $(snapshot.seed).</desc>
<metadata>generator=examples/coffee/run.jl; seed=$(snapshot.seed); horizon=$(snapshot.horizon); units=cm</metadata>
<rect width="100%" height="100%" fill="#f7f5ed"/>
<text x="$(width / 2)" y="25" text-anchor="middle" font-family="system-ui,sans-serif" font-size="17" fill="#263126">Developmental horizon $(snapshot.horizon)</text>
<g stroke-linejoin="round" stroke-linecap="round">
""")
        for shape in sort(shapes; by=shape -> shape.depth)
            points = screen.(shape.projected)
            if shape.kind == :leaf
                coordinates = join(
                    ("$(number(point[1])),$(number(point[2]))" for point in points),
                    " ",
                )
                write(io, "<polygon points=\"$coordinates\" fill=\"#2f7d45\" fill-opacity=\"0.82\" stroke=\"#205b32\" stroke-width=\"0.45\"/>\n")
            else
                start, stop = points
                line_width = clamp(shape.model_width * scale * 0.55, 0.65, 7.0)
                write(io, "<line x1=\"$(number(start[1]))\" y1=\"$(number(start[2]))\" x2=\"$(number(stop[1]))\" y2=\"$(number(stop[2]))\" stroke=\"#735139\" stroke-width=\"$(number(line_width))\"/>\n")
            end
        end
        write(io, "</g>\n</svg>\n")
    end
    return path
end

file_sha256(path) = bytes2hex(SHA.sha256(read(path)))

function write_example_record(path, snapshots, ensemble, artifacts)
    final_architecture = architecture_metrics(last(snapshots))
    final_geometry = geometry_metrics(last(snapshots))
    record = Dict(
        "schema_version" => 1,
        "example" => "Young Coffea arabica under a simplified Roux programme",
        "scope" => "authored pedagogical parameterization; not a calibrated crop model",
        "canonical_seed" => CANONICAL_SEED,
        "developmental_horizons" => collect(DEVELOPMENTAL_HORIZONS),
        "ensemble_seeds" => collect(getfield.(ensemble, :seed)),
        "ensemble_passed" => all(getfield.(ensemble, :passed)),
        "parameter_sha256" => file_sha256(PARAMETER_PATH),
        "provenance_sha256" => file_sha256(PROVENANCE_PATH),
        "driver_sha256" => file_sha256(@__FILE__),
        "leaf_reference_mesh" => Dict(
            "name" => COFFEE_LEAF_PROTOTYPE.ref_mesh.name,
            "shared_by_all_leaves" => true,
            "vertex_count" => length(PlantGeom.GeometryBasics.coordinates(COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh)),
            "triangle_count" => length(PlantGeom.GeometryBasics.faces(COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh)),
        ),
        "final_architecture" => Dict(string(name) => value for (name, value) in pairs(final_architecture)),
        "final_geometry" => Dict(string(name) => value for (name, value) in pairs(final_geometry)),
        "environment" => Dict(
            "julia_version" => string(VERSION),
            "amapsim_version" => string(pkgversion(AMAPSim)),
            "plantgeom_version" => string(pkgversion(PlantGeom)),
        ),
        "artifacts" => Dict(
            basename(artifact) => Dict(
                "sha256" => file_sha256(artifact),
                "bytes" => filesize(artifact),
            ) for artifact in artifacts if isfile(artifact)
        ),
    )
    open(path, "w") do io
        TOML.print(io, record; sorted=true)
    end
    return path
end

function main(;
    smoke::Bool=false,
    render::Bool=!smoke,
    output_dir::AbstractString=DEFAULT_OUTPUT_DIR,
)
    mkpath(output_dir)
    horizons = smoke ? (DEVELOPMENTAL_HORIZONS[2], FINAL_HORIZON) : DEVELOPMENTAL_HORIZONS
    snapshots = [grow_coffee(horizon) for horizon in horizons]
    architecture_rows = validate_architecture.(snapshots)
    geometry_rows = [
        validate_geometry(snapshot; check_idempotence=!smoke && index == lastindex(snapshots)) for
        (index, snapshot) in pairs(snapshots)
    ]
    ensemble = ensemble_summary(smoke ? ENSEMBLE_SEEDS[1:3] : ENSEMBLE_SEEDS)

    parameter_path = joinpath(output_dir, "coffee-parameter-summary.csv")
    topology_path = joinpath(output_dir, "coffee-topology-summary.csv")
    geometry_summary_path = joinpath(output_dir, "coffee-geometry-summary.csv")
    geometry_table_path = joinpath(output_dir, "coffee-final-organs.csv")
    ensemble_path = joinpath(output_dir, "coffee-ensemble-summary.csv")
    manifest_path = joinpath(output_dir, "coffee-run-manifest.toml")
    record_path = joinpath(output_dir, "coffee-example-record.toml")
    mtg_path = joinpath(output_dir, "coffee-final.mtg")
    opf_path = joinpath(output_dir, "coffee-final.opf")

    write_csv(parameter_path, parameter_summary(first(snapshots).parameters))
    write_csv(topology_path, architecture_rows)
    write_csv(geometry_summary_path, geometry_rows)
    write_csv(geometry_table_path, geometry_table(last(snapshots).result))
    write_csv(ensemble_path, ensemble)
    write_run_manifest(
        manifest_path,
        last(snapshots).result;
        outputs=(parameter_path, topology_path, geometry_summary_path, geometry_table_path, ensemble_path),
        include_geometry=true,
        include_lateral_geometry=true,
        include_mesh_summary=true,
        overwrite=true,
    )
    write_plant(mtg_path, last(snapshots).result; overwrite=true)
    write_plant(opf_path, last(snapshots).result; overwrite=true)

    image_paths = String[]
    if render
        for snapshot in snapshots
            image_path = joinpath(
                output_dir,
                "coffee-horizon-$(Int(snapshot.horizon)).svg",
            )
            render_snapshot(snapshot, image_path)
            push!(image_paths, image_path)
        end
        for (name, azimuth, elevation) in (
            ("front", 0.0, 0.12),
            ("side", π / 2, 0.12),
            ("top", 0.0, π / 2 - 0.03),
            ("perspective", 0.78, 0.38),
        )
            image_path = joinpath(output_dir, "coffee-final-$name.svg")
            render_snapshot(last(snapshots), image_path; azimuth, elevation)
            push!(image_paths, image_path)
        end
    end

    artifacts = [
        parameter_path,
        topology_path,
        geometry_summary_path,
        geometry_table_path,
        ensemble_path,
        manifest_path,
        mtg_path,
        opf_path,
        image_paths...,
    ]
    write_example_record(record_path, snapshots, ensemble, artifacts)
    return (;
        snapshots,
        ensemble,
        final_architecture=last(architecture_rows),
        final_geometry=last(geometry_rows),
        output_dir=abspath(output_dir),
        artifacts=(artifacts..., record_path),
    )
end

if abspath(PROGRAM_FILE) == @__FILE__
    main()
end
