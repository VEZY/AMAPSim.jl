using AMAPSim
using AMAPSim.Modeling: valueat
using Distributions: Normal, TDist, Uniform, quantile, truncated
using LinearAlgebra
using MultiScaleTreeGraph
using PlantGeom
import PlantSimEngine
using SHA
using TOML
using Tables

const EXAMPLE_DIR = @__DIR__
const REPOSITORY_ROOT = normpath(joinpath(EXAMPLE_DIR, "..", ".."))
const COFFEE_LEAF_MESH_SOURCE_PATH = joinpath(
    EXAMPLE_DIR,
    "geometry",
    "coffee_leaf_reference.jl",
)

include(COFFEE_LEAF_MESH_SOURCE_PATH)

const PARAMETER_PATH = joinpath(EXAMPLE_DIR, "input", "coffee_demo.fpa")
const PROVENANCE_PATH = joinpath(EXAMPLE_DIR, "input", "parameter_provenance.toml")
const DEFAULT_OUTPUT_DIR = joinpath(EXAMPLE_DIR, "output")

const CANONICAL_SEED = 2026
const COFFEE_EXAMPLE_RECORD_SCHEMA_VERSION = 3
const COFFEE_SVG_DIMENSIONS = (width=820, height=900)
const COFFEE_SVG_CAMERAS = (
    stage=(azimuth=0.78, elevation=0.38),
    front=(azimuth=0.0, elevation=0.12),
    side=(azimuth=π / 2, elevation=0.12),
    top=(azimuth=0.0, elevation=π / 2 - 0.03),
    perspective=(azimuth=0.78, elevation=0.38),
)
const COFFEE_FINAL_SVG_VIEWS = (:front, :side, :top, :perspective)
const COFFEE_REFERENCE_SVG_VIEWS = (:front, :perspective)
const COFFEE_SVG_RENDERERS = (
    snapshot="render_snapshot/vector-svg-v1",
    plantgeom_reference="render_plantgeom_reference/vector-svg-v1",
)
const COFFEE_LEAF_PRODUCTION_INDEX = 3
const COFFEE_LEAF_PRODUCTION_NAME = "Opposite leaf pairs"
const DEVELOPMENTAL_HORIZONS = (1, 2, 3)
const FINAL_HORIZON = last(DEVELOPMENTAL_HORIZONS)
const PLANTGEOM_COMPARISON_HORIZON = 5
const CONTINUATION_AUDIT_HORIZON = 8
const ENSEMBLE_SEEDS = collect(CANONICAL_SEED:(CANONICAL_SEED + 19))
const LEAF_EXPANSION_HORIZON = 1.0
const PLANTGEOM_RUBI_OPF_PATH = joinpath(
    pkgdir(PlantGeom),
    "test",
    "files",
    "coffee.opf",
)
const RUBI_S3_TARGETS = (
    sample_size=10,
    days_after_planting=352,
    trunk_metamers=(mean=22.8, se=0.6),
    primary_branches=(mean=27.8, se=0.7),
    primary_metamers=(mean=242.4, se=10.1),
    secondary_branches=(mean=16.7, se=3.3),
    secondary_metamers=(mean=53.8, se=5.6),
    leaves=(mean=638.0, se=34.4),
    leaf_area_m2=(mean=1.56, se=0.10),
    trunk_basal_area_cm2=(mean=4.1, se=0.35),
)
const RUBI_S3_95_CI_MULTIPLIER = quantile(
    TDist(RUBI_S3_TARGETS.sample_size - 1),
    0.975,
)
const PLANTGEOM_RUBI_TARGETS = (
    trunk_metamers=40,
    primary_branches=66,
    primary_metamers=1182,
    primary_metamer_median=18.0,
    primary_metamer_maximum=38,
    primary_length_cm_median=56.0,
    primary_length_cm_maximum=119.9,
    secondary_branches=91,
    secondary_metamers=631,
    secondary_metamer_median=6.0,
    secondary_metamer_maximum=21,
    woody_metamers=1853,
    leaves=2179,
    leaf_area_m2=7.7961477327,
    leaf_length_cm_median=15.345,
    leaf_width_cm_median=8.8215,
    trunk_basal_diameter_cm=4.1765,
    trunk_apical_diameter_cm=0.5,
    height_cm=160.4674272008375,
    crown_width_x_cm=168.66808884066642,
    crown_width_y_cm=208.21384462009727,
)
const COFFEE_PIPE_MODEL = (
    demand_attribute=:EstimatedLeafAreaCm2,
    demand_scale=1.0e-4,
    area_coefficient=2.400041799384522,
    demand_exponent=0.8250499944422907,
    woody_physiological_ages=(1, 2, 3),
)

"Mean primary-axis metamer count measured for irrigated Rubi coffee."
rubi_primary_metamer_mean(metamers_above_insertion::Real) = max(
    0.0,
    -1.0 + 1.2 * metamers_above_insertion - 0.01 * metamers_above_insertion^2,
)

"Leaf-area allometry measured for Rubi coffee, with length and area in centimetres."
rubi_leaf_area_cm2(blade_length_cm::Real) =
    0.4616 * blade_length_cm + 0.3067 * blade_length_cm^2

function coffee_leaf_trait_distributions(;
    mature_length_scale=truncated(Normal(0.93, 0.06), 0.80, 1.06),
    mature_width_scale=truncated(Normal(1.0, 0.05), 0.88, 1.12),
    curvature_scale=Uniform(0.75, 1.25),
    pitch_offset=truncated(
        Normal(deg2rad(30.0), deg2rad(8.0)),
        deg2rad(10.0),
        deg2rad(50.0),
    ),
    roll_offset=truncated(
        Normal(0.0, deg2rad(6.0)),
        deg2rad(-15.0),
        deg2rad(15.0),
    ),
    lifespan=truncated(Normal(3.7, 0.45), 3.05, 5.0),
)
    return [
        AMAPSim.AttributeDistribution(:MatureLengthScale, mature_length_scale),
        AMAPSim.AttributeDistribution(:MatureWidthScale, mature_width_scale),
        AMAPSim.AttributeDistribution(:LeafCurvatureScale, curvature_scale),
        AMAPSim.AttributeDistribution(:LeafPitchOffset, pitch_offset),
        AMAPSim.AttributeDistribution(:LeafRollOffset, roll_offset),
        AMAPSim.AttributeDistribution(:Lifespan, lifespan),
    ]
end

const COFFEE_LEAF_TRAIT_DISTRIBUTIONS = coffee_leaf_trait_distributions()

function coffee_axis_posture_distributions(;
    primary_insertion=truncated(
        Normal(deg2rad(48.0), deg2rad(7.5)),
        deg2rad(45.0),
        deg2rad(75.0),
    ),
    secondary_insertion=truncated(
        Normal(deg2rad(60.0), deg2rad(3.0)),
        deg2rad(52.0),
        deg2rad(68.0),
    ),
    primary_upturn=truncated(
        Normal(deg2rad(7.0), deg2rad(4.0)),
        0.0,
        deg2rad(20.0),
    ),
    secondary_upturn=truncated(
        Normal(deg2rad(1.5), deg2rad(1.0)),
        0.0,
        deg2rad(6.0),
    ),
)
    distribution_by_pa(primary, secondary) = axis -> begin
        pa = get(_attributes(axis), :InitialPhysiologicalAge, nothing)
        pa == 2 && return primary
        pa == 3 && return secondary
        throw(ArgumentError("coffee posture rules require a PA2 or PA3 axis"))
    end
    return [
        AMAPSim.AttributeDistribution(
            :PostureInsertionAngle,
            distribution_by_pa(primary_insertion, secondary_insertion),
        ),
        AMAPSim.AttributeDistribution(
            :TropicUpturnAngle,
            distribution_by_pa(primary_upturn, secondary_upturn),
        ),
    ]
end

const COFFEE_AXIS_POSTURE_DISTRIBUTIONS = coffee_axis_posture_distributions()

_attributes(node) = MultiScaleTreeGraph.node_attributes(node)

function _coffee_primary_pair_centre(members)
    length(members) == 2 || throw(ArgumentError(
        "coffee primary-branch pairs must contain exactly two axes",
    ))
    slots = sort([member[:WhorlSlot] for member in members])
    slots == [1, 2] || throw(ArgumentError(
        "coffee primary-branch pairs must contain WhorlSlot one and two",
    ))
    slot_one = only(filter(member -> member[:WhorlSlot] == 1, members))
    stored_centres = [
        get(_attributes(member), :PairCentrePhyllotaxy, nothing) for
        member in members
    ]
    present = map(stored_centres) do centre
        centre !== nothing && !ismissing(centre)
    end
    if any(present)
        all(present) || throw(ArgumentError(
            "coffee primary-branch PairCentrePhyllotaxy must be present on both axes or neither",
        ))
        all(stored_centres) do centre
            centre isa Real && !(centre isa Bool) && isfinite(centre)
        end || throw(ArgumentError(
            "coffee primary-branch PairCentrePhyllotaxy must be finite and real",
        ))
        centres = Float64.(stored_centres)
        all(==(first(centres)), centres) || throw(ArgumentError(
            "coffee primary-branch PairCentrePhyllotaxy must agree within a pair",
        ))
        0.0 <= first(centres) < 2π || throw(DomainError(
            first(centres),
            "coffee primary-branch PairCentrePhyllotaxy must lie in [0, 2π)",
        ))
        return first(centres)
    end
    return mod(slot_one[:Phyllotaxy] + π / 2, 2π)
end

function coffee_primary_pair_distributions(;
    opposition_residual=Uniform(deg2rad(-5.0), deg2rad(5.0)),
)
    return [
        AMAPSim.GroupedAttributeDistribution(
            (
                :PairOppositionResidual,
                :PairCentrePhyllotaxy,
                :Phyllotaxy,
            ),
            opposition_residual,
            axis -> axis[:BearerInternodeID];
            transform=(residual, axis, members) -> begin
                centre = _coffee_primary_pair_centre(members)
                direction = axis[:WhorlSlot] == 1 ? -1.0 : 1.0
                return (
                    PairOppositionResidual=residual,
                    PairCentrePhyllotaxy=centre,
                    Phyllotaxy=mod(
                        centre + direction * (π / 2 + residual / 2),
                        2π,
                    ),
                )
            end,
        ),
    ]
end

const COFFEE_PRIMARY_PAIR_DISTRIBUTIONS = coffee_primary_pair_distributions()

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

function _owning_growth_unit(node)
    current = MultiScaleTreeGraph.parent(node)
    while current !== nothing && MultiScaleTreeGraph.symbol(current) != :GrowthUnit
        current = MultiScaleTreeGraph.parent(current)
    end
    return current
end

function _developed_internodes(root)
    return filter(MultiScaleTreeGraph.traverse(root, identity)) do node
        MultiScaleTreeGraph.symbol(node) == :Internode || return false
        get(_attributes(node), :RuntimeScaffold, false) === true && return false
        axis = _owning_axis(node)
        return AMAPSim.organ_is_active(node) &&
               (axis === nothing || AMAPSim.organ_is_active(axis))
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

function _growth_unit_internodes(growth_unit)
    return filter(_developed_internodes(growth_unit)) do node
        _owning_growth_unit(node) === growth_unit
    end
end

function _axes(result)
    scene = result.topology.scene
    axes = typeof(scene)[]
    MultiScaleTreeGraph.traverse!(scene) do node
        MultiScaleTreeGraph.symbol(node) == :Axis && push!(axes, node)
    end
    return axes
end

function _coffee_leaf_profile(parameters::AMAPSimParameters)
    profiles = parameters.lateral_productions
    length(profiles) >= COFFEE_LEAF_PRODUCTION_INDEX || throw(ArgumentError(
        "coffee requires lateral production profile " *
        "$COFFEE_LEAF_PRODUCTION_INDEX",
    ))
    profile = profiles[COFFEE_LEAF_PRODUCTION_INDEX]
    profile.name == COFFEE_LEAF_PRODUCTION_NAME || throw(ArgumentError(
        "coffee leaf development is restricted to profile " *
        "$COFFEE_LEAF_PRODUCTION_INDEX named " *
        "$(repr(COFFEE_LEAF_PRODUCTION_NAME)); got $(repr(profile.name))",
    ))
    return profile
end

_coffee_leaf_profile(result) = _coffee_leaf_profile(result.parameters)

"""
    coffee_parameters([source=PARAMETER_PATH])

Read the published coffee FPA and explicitly map its validated third lateral
production to the native `Leaf` botanical symbol. The legacy parser remains
unchanged and therefore continues to return the compatibility default
`:Internode`; no identity is inferred from `Nature` or another numeric field.
"""
function coffee_parameters(parameters::AMAPSimParameters)
    profile = _coffee_leaf_profile(parameters)
    profile.organ_symbol in (:Internode, :Leaf) || throw(ArgumentError(
        "coffee leaf profile already declares incompatible botanical symbol " *
        repr(profile.organ_symbol),
    ))
    profiles = copy(parameters.lateral_productions)
    profiles[COFFEE_LEAF_PRODUCTION_INDEX] =
        AMAPSim.Modeling.LateralProductionParameters(
            profile.name,
            profile.global_parameters,
            profile.branching_models,
            profile.zones;
            organ_symbol=:Leaf,
        )
    return AMAPSimParameters(
        parameters.source,
        parameters.initialization,
        parameters.axis,
        profiles,
        parameters.legacy,
    )
end

coffee_parameters(source::AbstractString=PARAMETER_PATH) =
    coffee_parameters(read_parameters(source))

function _coffee_leaf_program_axes(result)
    profile = _coffee_leaf_profile(result)
    profile.organ_symbol in (:Internode, :Leaf) || throw(ArgumentError(
        "coffee leaf profile must emit Internode compatibility products or " *
        "native Leaves; got $(repr(profile.organ_symbol))",
    ))
    axes = filter(_axes(result)) do axis
        get(
            _attributes(axis),
            :LateralProductionIndex,
            nothing,
        ) == COFFEE_LEAF_PRODUCTION_INDEX
    end
    for axis in axes
        slot = _coffee_integral(
            get(_attributes(axis), :WhorlSlot, nothing),
            "coffee leaf-program WhorlSlot",
        )
        slot in (1, 2) || throw(DomainError(
            slot,
            "coffee leaf-program WhorlSlot must be one or two",
        ))
        _coffee_integral(
            get(_attributes(axis), :WhorlSize, nothing),
            "coffee leaf-program WhorlSize",
        ) == 2 || throw(ArgumentError(
            "coffee leaf program requires opposite pairs with WhorlSize=2",
        ))
    end
    sort!(axes; by=MultiScaleTreeGraph.node_id)
    return axes
end

function _coffee_axis_direct_leaf_product(axis, traversal_stack)
    empty!(traversal_stack)
    push!(traversal_stack, axis)
    product = nothing
    while !isempty(traversal_stack)
        node = pop!(traversal_stack)
        if node !== axis && MultiScaleTreeGraph.symbol(node) == :Axis
            continue
        end
        if MultiScaleTreeGraph.symbol(node) == :Phytomer &&
           _owning_axis(node) === axis
            for child in MultiScaleTreeGraph.children(node)
                child_symbol = MultiScaleTreeGraph.symbol(child)
                child_symbol in (:Bud, :Axis) && continue
                product === nothing || throw(ArgumentError(
                    "coffee leaf-program Axis " *
                    "$(MultiScaleTreeGraph.node_id(axis)) realized more than " *
                    "one direct botanical product",
                ))
                product = child
            end
        end
        node_children = MultiScaleTreeGraph.children(node)
        @inbounds for index in lastindex(node_children):-1:firstindex(node_children)
            child = node_children[index]
            child_symbol = MultiScaleTreeGraph.symbol(child)
            child_symbol == :Axis && continue
            push!(traversal_stack, child)
        end
    end
    product === nothing && return nothing
    return _validate_coffee_leaf_program_product(axis, product)
end

function _coffee_axis_direct_leaf_product(axis)
    return _coffee_axis_direct_leaf_product(axis, typeof(axis)[])
end

function _coffee_axis_direct_leaf_products(axis)
    product = _coffee_axis_direct_leaf_product(axis)
    products = typeof(axis)[]
    product === nothing || push!(products, product)
    return products
end

function _validate_coffee_leaf_program_product(axis, product)
    product_symbol = MultiScaleTreeGraph.symbol(product)
    product_symbol === :Leaf || throw(ArgumentError(
        "coffee leaf-program Axis $(MultiScaleTreeGraph.node_id(axis)) " *
        "must realize :Leaf, not $(repr(product_symbol))",
    ))
    MultiScaleTreeGraph.scale(product) == AMAPSim.AMAPSIM_MTG_SCALES.organ ||
        throw(ArgumentError(
            "coffee leaf-program product must use the organ MTG scale",
        ))
    MultiScaleTreeGraph.link(product) == :/ || throw(ArgumentError(
        "coffee leaf-program product must use the / link from its Phytomer",
    ))
    MultiScaleTreeGraph.index(product) == 1 || throw(ArgumentError(
        "coffee leaf-program product MTG index must equal one",
    ))
    _coffee_integral(
        get(_attributes(product), :OrganIndex, nothing),
        "coffee leaf-program product OrganIndex",
    ) == 1 || throw(ArgumentError(
        "coffee leaf-program product OrganIndex must equal one",
    ))
    return product
end

function _coffee_leaf_program_view(result)
    profile = _coffee_leaf_profile(result)
    profile.organ_symbol === :Leaf || throw(ArgumentError(
        "coffee leaf consumers require profile $COFFEE_LEAF_PRODUCTION_INDEX " *
        "to emit :Leaf directly; got $(repr(profile.organ_symbol))",
    ))
    leaf_program_axes = _coffee_leaf_program_axes(result)
    node_type = typeof(result.topology.scene)
    realized_type = NamedTuple{
        (:axis, :leaf),
        Tuple{node_type,node_type},
    }
    realized = realized_type[]
    leaves = node_type[]
    traversal_stack = node_type[]
    for axis in leaf_program_axes
        leaf = _coffee_axis_direct_leaf_product(axis, traversal_stack)
        leaf === nothing && continue
        push!(realized, (; axis, leaf))
        push!(leaves, leaf)
    end
    sort!(realized; by=pair -> MultiScaleTreeGraph.node_id(pair.axis))
    sort!(leaves; by=MultiScaleTreeGraph.node_id)
    return (; axes=leaf_program_axes, realized, leaves)
end

function _coffee_leaf_variability_view(result)
    _coffee_leaf_profile(result).organ_symbol === :Leaf &&
        return _coffee_leaf_program_view(result)
    axes = _coffee_leaf_program_axes(result)
    node_type = typeof(result.topology.scene)
    realized_type = NamedTuple{
        (:axis, :leaf),
        Tuple{node_type,node_type},
    }
    return (;
        axes,
        realized=realized_type[],
        leaves=node_type[],
    )
end

function _coffee_leaves(result; active_only::Bool=false)
    leaves = _coffee_leaf_program_view(result).leaves
    active_only && filter!(AMAPSim.organ_is_active, leaves)
    return leaves
end

function _coffee_integral(value, context::AbstractString)
    value isa Real && !(value isa Bool) || throw(ArgumentError(
        "$context must be a real integer value",
    ))
    isfinite(value) || throw(ArgumentError("$context must be finite"))
    isinteger(value) || throw(ArgumentError("$context must be integer-valued"))
    typemin(Int) <= value <= typemax(Int) || throw(ArgumentError(
        "$context does not fit in Int",
    ))
    return Int(value)
end

function _coffee_finite_real(value, context::AbstractString)
    value isa Real && !(value isa Bool) || throw(ArgumentError(
        "$context must be real",
    ))
    isfinite(value) || throw(ArgumentError("$context must be finite"))
    return Float64(value)
end

function _coffee_leaf_lifecycle_state(target, horizon::Real)
    attributes = _attributes(target)
    birth_time = _coffee_finite_real(
        get(attributes, :BirthTime, nothing),
        "coffee leaf BirthTime",
    )
    lifespan = _coffee_finite_real(
        get(attributes, :Lifespan, nothing),
        "coffee leaf Lifespan",
    )
    lifespan >= 0 || throw(DomainError(
        lifespan,
        "coffee leaf Lifespan cannot be negative",
    ))
    time = _coffee_finite_real(horizon, "coffee leaf horizon")
    age = time - birth_time
    return age < 0 ? :not_emerged : age < lifespan ? :active : :abscised
end

function _coffee_leaf_status(result, leaf)
    status = PlantSimEngine.model_status(result.model, leaf)
    status isa PlantSimEngine.Status || throw(ArgumentError(
        "coffee Leaf must have a PlantSimEngine Status registered by its model",
    ))
    return status
end

function _validate_coffee_leaf_dimension_inputs(result, leaf)
    attributes = _attributes(leaf)
    status = _coffee_leaf_status(result, leaf)
    _coffee_finite_real(
        get(attributes, :BirthTime, nothing),
        "coffee leaf BirthTime",
    )
    _coffee_finite_real(
        get(attributes, :MatureLengthScale, nothing),
        "coffee leaf MatureLengthScale",
    )
    _coffee_finite_real(
        get(attributes, :MatureWidthScale, nothing),
        "coffee leaf MatureWidthScale",
    )
    _coffee_finite_real(
        get(attributes, :LeafCurvatureScale, nothing),
        "coffee leaf LeafCurvatureScale",
    )
    _coffee_finite_real(
        get(attributes, :LeafPitchOffset, nothing),
        "coffee leaf LeafPitchOffset",
    )
    _coffee_finite_real(
        get(attributes, :LeafRollOffset, nothing),
        "coffee leaf LeafRollOffset",
    )
    return status
end

@inline function _set_coffee_leaf_derived_field!(
    attributes,
    ::Val{name},
    value::Float64,
) where {name}
    isequal(get(attributes, name, nothing), value) && return false
    attributes[name] = value
    return true
end

@inline function _sync_existing_coffee_status_field!(
    status::S,
    ::Val{name},
    value::Float64,
) where {S<:PlantSimEngine.Status,name}
    hasproperty(status, name) || return false
    current = getproperty(status, name)
    # A ColumnarAttrs bucket can expose a column created by an older Leaf when a
    # later developmental event is registered. PlantSimEngine then correctly
    # captures that row's `nothing` as `Ref{Nothing}`; it cannot be extended to
    # the eventual post-simulation trait type. The MTG remains authoritative for
    # such late traits, while concrete event-time Status fields stay synchronized.
    (current === nothing || ismissing(current)) && return false
    value isa typeof(current) || return false
    isequal(current, value) && return false
    setproperty!(status, name, value)
    return true
end

function _primary_branch_axes(result)
    return filter(_axes(result)) do axis
        get(_attributes(axis), :LateralProductionIndex, nothing) == 1
    end
end

function _secondary_branch_axes(result)
    return filter(_axes(result)) do axis
        get(_attributes(axis), :LateralProductionIndex, nothing) == 2
    end
end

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
        Vector{Float64}(geometry.transformation.linear[:, 1])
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

function _axis_apical_bud(axis)
    buds = filter(MultiScaleTreeGraph.traverse(axis, identity)) do node
        MultiScaleTreeGraph.symbol(node) == :Bud || return false
        return _owning_axis(node) === axis
    end
    length(buds) == 1 || error("Expected exactly one apical bud on each coffee axis.")
    return only(buds)
end

function _axis_apical_bud_state(result, axis)
    plant_status = PlantSimEngine.model_status(result.model, result.topology.plant)
    bud_id = UInt64(MultiScaleTreeGraph.node_id(_axis_apical_bud(axis)))
    haskey(plant_status.bud_states, bud_id) ||
        error("Coffee axis apical bud has no AMAPSim developmental state.")
    return plant_status.bud_states[bud_id]
end

function _coffee_leaf_trait_names(leaf_rules)
    trait_names = Symbol[]
    for rule in leaf_rules
        hasproperty(rule, :attribute) || throw(ArgumentError(
            "coffee leaf trait rules must declare one attribute",
        ))
        name = getproperty(rule, :attribute)
        name isa Symbol || throw(ArgumentError(
            "coffee leaf trait attributes must be Symbols",
        ))
        push!(trait_names, name)
    end
    allunique(trait_names) || throw(ArgumentError(
        "coffee leaf trait rules must target distinct attributes",
    ))
    return trait_names
end

function _project_coffee_leaf_traits!(result, trait_names, leaf_program_view)
    _coffee_leaf_profile(result).organ_symbol === :Leaf || return false

    # Validate the complete projection before the first Leaf mutation. Trait
    # sampling already happened on the program Axes so the pending axes keep
    # their deterministic RNG positions, but a malformed realized value cannot
    # leave only a prefix of Leaves updated or the scene version stale.
    for pair in leaf_program_view.realized
        axis_attributes = _attributes(pair.axis)
        for name in trait_names
            value = get(axis_attributes, name, nothing)
            (value === nothing || ismissing(value)) && throw(ArgumentError(
                "coffee leaf-program Axis " *
                "$(MultiScaleTreeGraph.node_id(pair.axis)) has no realized " *
                "$name trait",
            ))
        end
    end

    changed = false
    for pair in leaf_program_view.realized
        axis = pair.axis
        leaf = pair.leaf
        axis_attributes = _attributes(axis)
        leaf_attributes = _attributes(leaf)
        for name in trait_names
            value = axis_attributes[name]
            if !isequal(get(leaf_attributes, name, nothing), value)
                leaf_attributes[name] = value
                changed = true
            end
        end
    end
    changed && PlantGeom.bump_scene_version!(result.topology.scene)
    return changed
end

function _realize_coffee_variability!(
    result,
    leaf_rules,
    leaf_program_view;
    primary_pair_rules=COFFEE_PRIMARY_PAIR_DISTRIBUTIONS,
    axis_posture_rules=COFFEE_AXIS_POSTURE_DISTRIBUTIONS,
)
    leaf_program_axes = leaf_program_view.axes
    trait_names = _coffee_leaf_trait_names(leaf_rules)
    # Model identity is independent of sampling. Validate every realized Leaf
    # before mutating the program Axes so a foreign MTG node fails atomically.
    foreach(
        pair -> _coffee_leaf_status(result, pair.leaf),
        leaf_program_view.realized,
    )
    AMAPSim.realize_attributes!(
        leaf_program_axes,
        leaf_rules;
        seed=result.seed,
        stream=:coffee_leaf_traits,
        overwrite=true,
    )
    _project_coffee_leaf_traits!(result, trait_names, leaf_program_view)
    primary_groups = _group_axes_by_bearer(_primary_branch_axes(result))
    paired_axes = sort(
        reduce(
            vcat,
            filter(group -> length(group) == 2, collect(values(primary_groups)));
            init=Any[],
        );
        by=MultiScaleTreeGraph.node_id,
    )
    AMAPSim.realize_grouped_attributes!(
        paired_axes,
        primary_pair_rules;
        seed=result.seed,
        stream=:coffee_primary_pairs,
        overwrite=true,
    )
    structural_laterals = sort(
        vcat(_primary_branch_axes(result), _secondary_branch_axes(result));
        by=MultiScaleTreeGraph.node_id,
    )
    AMAPSim.realize_attributes!(
        structural_laterals,
        axis_posture_rules;
        seed=result.seed,
        stream=:coffee_axis_posture,
        overwrite=true,
    )
    for axis in structural_laterals
        insertion = Float64(axis[:PostureInsertionAngle])
        0.0 <= insertion <= π || throw(DomainError(
            insertion,
            "coffee posture insertion angles must lie between zero and pi radians",
        ))
        upturn = Float64(axis[:TropicUpturnAngle])
        0.0 <= upturn <= π || throw(DomainError(
            upturn,
            "coffee tropic upturn angles must lie between zero and pi radians",
        ))
        axis[:YInsertionAngle] = insertion
        internodes = _axis_internodes(axis)
        isempty(internodes) || (first(internodes)[:YInsertionAngle] = insertion)
    end
    for axis in paired_axes
        for internode in Iterators.take(_axis_internodes(axis), 1)
            for attribute in (
                :PairOppositionResidual,
                :PairCentrePhyllotaxy,
                :Phyllotaxy,
            )
                internode[attribute] = axis[attribute]
            end
        end
    end
    return result
end

function realize_coffee_variability!(
    result,
    leaf_rules=COFFEE_LEAF_TRAIT_DISTRIBUTIONS;
    primary_pair_rules=COFFEE_PRIMARY_PAIR_DISTRIBUTIONS,
    axis_posture_rules=COFFEE_AXIS_POSTURE_DISTRIBUTIONS,
)
    return _realize_coffee_variability!(
        result,
        leaf_rules,
        _coffee_leaf_variability_view(result);
        primary_pair_rules,
        axis_posture_rules,
    )
end

function apply_coffee_tropic_upturn!(result)
    axes = vcat(_primary_branch_axes(result), _secondary_branch_axes(result))
    for axis in axes
        internodes = _axis_internodes(axis)
        isempty(internodes) && continue
        total_upturn = Float64(axis[:TropicUpturnAngle])
        increment = if length(internodes) == 1
            0.0
        else
            total_upturn / (length(internodes) - 1)
        end
        for (position, internode) in enumerate(internodes)
            realized = position == 1 ? 0.0 : increment
            internode[:TropicUpturnAngle] = total_upturn
            internode[:TropicUpturnIncrement] = realized
            internode[:GravityBendingAngle] = realized
        end
    end
    return result
end

function _update_coffee_leaf_states!(result, horizon::Real, leaves)
    foreach(leaf -> _coffee_leaf_status(result, leaf), leaves)
    previous_states = [
        get(_attributes(leaf), :OrganState, nothing) for leaf in leaves
    ]
    AMAPSim.update_organ_states!(leaves, horizon)
    any(
        !isequal(previous, leaf[:OrganState]) for
        (previous, leaf) in zip(previous_states, leaves)
    ) && PlantGeom.bump_scene_version!(result.topology.scene)
    return result
end

function update_coffee_leaf_states!(result, horizon::Real)
    return _update_coffee_leaf_states!(
        result,
        horizon,
        _coffee_leaf_program_view(result).leaves,
    )
end

function _apply_leaf_dimensions!(result, horizon::Real, leaves)
    time = _coffee_finite_real(horizon, "coffee leaf horizon")
    statuses = map(
        leaf -> _validate_coffee_leaf_dimension_inputs(result, leaf),
        leaves,
    )

    mtg_changed = false
    for (leaf, status) in zip(leaves, statuses)
        attributes = _attributes(leaf)
        birth_time = Float64(get(attributes, :BirthTime, nothing))
        mature_length_scale = Float64(get(
            attributes,
            :MatureLengthScale,
            nothing,
        ))
        mature_width_scale = Float64(get(
            attributes,
            :MatureWidthScale,
            nothing,
        ))
        curvature_scale = Float64(get(
            attributes,
            :LeafCurvatureScale,
            nothing,
        ))
        maturity = clamp(
            (time - birth_time) / LEAF_EXPANSION_HORIZON,
            0.35,
            1.0,
        )
        blade_length =
            COFFEE_LEAF_BLADE_LENGTH_CM * maturity * mature_length_scale
        estimated_area_cm2 = rubi_leaf_area_cm2(blade_length)
        petiole_length =
            (COFFEE_LEAF_TOTAL_LENGTH_CM - COFFEE_LEAF_BLADE_LENGTH_CM) *
            maturity * mature_length_scale
        length = COFFEE_LEAF_TOTAL_LENGTH_CM * maturity * mature_length_scale
        width = COFFEE_LEAF_WIDTH_CM *
                (0.55 + 0.45 * maturity) * mature_width_scale
        thickness = COFFEE_LEAF_CURVATURE_DEPTH_CM * curvature_scale

        mtg_changed |= _set_coffee_leaf_derived_field!(
            attributes,
            Val(:MaturityScale),
            maturity,
        )
        mtg_changed |= _set_coffee_leaf_derived_field!(
            attributes,
            Val(:LeafBladeLength),
            blade_length,
        )
        mtg_changed |= _set_coffee_leaf_derived_field!(
            attributes,
            Val(:EstimatedLeafAreaCm2),
            estimated_area_cm2,
        )
        mtg_changed |= _set_coffee_leaf_derived_field!(
            attributes,
            Val(:PetioleLength),
            petiole_length,
        )
        mtg_changed |= _set_coffee_leaf_derived_field!(
            attributes,
            Val(:Length),
            length,
        )
        mtg_changed |= _set_coffee_leaf_derived_field!(
            attributes,
            Val(:Width),
            width,
        )
        mtg_changed |= _set_coffee_leaf_derived_field!(
            attributes,
            Val(:Thickness),
            thickness,
        )

        _sync_existing_coffee_status_field!(
            status,
            Val(:Length),
            length,
        )
        _sync_existing_coffee_status_field!(
            status,
            Val(:Width),
            width,
        )
        _sync_existing_coffee_status_field!(
            status,
            Val(:Thickness),
            thickness,
        )
    end
    mtg_changed && PlantGeom.bump_scene_version!(result.topology.scene)
    return result
end


function apply_leaf_dimensions!(result, horizon::Real)
    return _apply_leaf_dimensions!(
        result,
        horizon,
        _coffee_leaf_program_view(result).leaves,
    )
end

function apply_coffee_secondary_growth!(result)
    AMAPSim.apply_pipe_model!(
        result;
        demand_attribute=COFFEE_PIPE_MODEL.demand_attribute,
        woody_physiological_ages=COFFEE_PIPE_MODEL.woody_physiological_ages,
        demand_scale=COFFEE_PIPE_MODEL.demand_scale,
        area_coefficient=COFFEE_PIPE_MODEL.area_coefficient,
        demand_exponent=COFFEE_PIPE_MODEL.demand_exponent,
        include_inactive_demand=true,
        irreversible=true,
    )
    return result
end

function finalize_coffee!(
    result,
    horizon::Real;
    leaf_trait_distributions=COFFEE_LEAF_TRAIT_DISTRIBUTIONS,
    primary_pair_distributions=COFFEE_PRIMARY_PAIR_DISTRIBUTIONS,
    axis_posture_distributions=COFFEE_AXIS_POSTURE_DISTRIBUTIONS,
)
    leaf_program_view = _coffee_leaf_program_view(result)
    _realize_coffee_variability!(
        result,
        leaf_trait_distributions,
        leaf_program_view;
        primary_pair_rules=primary_pair_distributions,
        axis_posture_rules=axis_posture_distributions,
    )
    _apply_leaf_dimensions!(result, horizon, leaf_program_view.leaves)
    _update_coffee_leaf_states!(result, horizon, leaf_program_view.leaves)
    apply_coffee_secondary_growth!(result)
    return result
end

function orient_leaf_laminae!(result)
    world_up = [0.0, 0.0, 1.0]
    for leaf in _coffee_leaves(result; active_only=true)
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

function reconstruct_coffee_geometry!(result; parameters=result.parameters, seed=result.seed)
    build_geometry!(
        result;
        parameters,
        rng=AMAPSim.stochastic_stream(seed, :coffee_geometry),
        internode_sides=8,
        cap_ends=true,
        organ_prototypes=Dict(:Leaf => coffee_leaf_prototype()),
    )
    apply_coffee_tropic_upturn!(result)
    build_geometry!(
        result;
        parameters=nothing,
        rng=AMAPSim.stochastic_stream(seed, :coffee_geometry),
        internode_sides=8,
        cap_ends=true,
        organ_prototypes=Dict(:Leaf => coffee_leaf_prototype()),
    )
    orient_leaf_laminae!(result)
    return result
end

function grow_coffee(
    horizon::Real=FINAL_HORIZON;
    seed::Integer=CANONICAL_SEED,
    parameters=coffee_parameters(),
    reconstruct_geometry::Bool=true,
    leaf_trait_distributions=COFFEE_LEAF_TRAIT_DISTRIBUTIONS,
    primary_pair_distributions=COFFEE_PRIMARY_PAIR_DISTRIBUTIONS,
    axis_posture_distributions=COFFEE_AXIS_POSTURE_DISTRIBUTIONS,
    outputs=:none,
)
    result = generate_plant(parameters; stage=horizon, seed, outputs)
    finalize_coffee!(
        result,
        horizon;
        leaf_trait_distributions,
        primary_pair_distributions,
        axis_posture_distributions,
    )
    if reconstruct_geometry
        reconstruct_coffee_geometry!(result; parameters, seed)
    end
    return (; horizon=Float64(horizon), seed=Int(seed), parameters, result)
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

function _group_axes_by_bearer(axes)
    groups = Dict{Int,Vector{Any}}()
    for axis in axes
        bearer = Int(get(_attributes(axis), :BearerInternodeID, 0))
        push!(get!(groups, bearer, Any[]), axis)
    end
    return groups
end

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
    35 <= metrics.secondary_branch_metamer_count <= 80 ||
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
    0.60 * target.secondary_branches <= metrics.secondary_branch_count <=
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

function parameter_summary(parameters)
    axis = parameters.axis
    primary, secondary, leaves = parameters.lateral_productions
    effective_organ_declarations = [
        "$(production_index):$(profile.name)=$(profile.organ_symbol)" for
        (production_index, profile) in enumerate(parameters.lateral_productions)
    ]
    return [
        (
            name="effective lateral-production organ symbols",
            value=join(effective_organ_declarations, " / "),
            unit="MTG symbols",
            evidence="raw FPA compatibility defaults plus the explicit coffee-scoped profile-3 mapping",
        ),
        (
            name="trunk/primary/secondary/leaf maximum growth-unit count",
            value="1 / 64 / 64 / 1",
            unit="growth units",
            evidence="one continuous PA1 unit; non-limiting PA2/PA3 operational bounds",
        ),
        (
            name="trunk/primary/secondary/leaf tests per growth unit",
            value="160 / 3 / 3 / 1",
            unit="metamers or organs",
            evidence="20-horizon PA1 capacity; three-metamers-per-lateral-unit law",
        ),
        (
            name="trunk/primary/secondary/leaf local growth rhythm",
            value="0.05 / 2.85 / 2.3 / 100",
            unit="relative rate",
            evidence="tuned to Rubi S3 architecture",
        ),
        (
            name="trunk/primary/secondary/leaf organ length",
            value="4 / 3.3 / 2.2 / 13",
            unit="cm",
            evidence="PlantGeom specimen scale plus authored",
        ),
        (
            name="trunk/primary/secondary/leaf width or diameter",
            value="0.9 / 0.45 / 0.28 / 5",
            unit="cm",
            evidence="primary diameter before secondary-growth allometry",
        ),
        (
            name="pipe-model cross-section coefficient",
            value=string(COFFEE_PIPE_MODEL.area_coefficient),
            unit="cm2 / m2^p of historically supported leaf area",
            evidence="derived from Rubi S3 basal area and PlantGeom specimen",
        ),
        (
            name="pipe-model demand exponent",
            value=string(COFFEE_PIPE_MODEL.demand_exponent),
            unit="p",
            evidence="derived from Rubi S3 basal area and PlantGeom specimen",
        ),
        (
            name="PA2 insertion angle",
            value=string(round(
                rad2deg(valueat(axis.geometry.initial_organ_insertion_angle, 1.0));
                digits=1,
            )),
            unit="degrees",
            evidence="specimen-derived central fallback; distribution overrides it",
        ),
        (
            name="PA3 secondary insertion angle",
            value=string(round(
                rad2deg(valueat(axis.geometry.initial_organ_insertion_angle, 2.0));
                digits=1,
            )),
            unit="degrees",
            evidence="specimen-derived central fallback; distribution overrides it",
        ),
        (
            name="PA2 / PA3 sampled insertion",
            value="Truncated Normal around 48 / 60",
            unit="degrees",
            evidence="measured PlantGeom transforms; AMAPSim-owned distributions",
        ),
        (
            name="PA2 / PA3 total tropic upturn",
            value="Truncated Normal around 7 / 1.5",
            unit="degrees per axis",
            evidence="specimen-informed temporary proxy; not light-driven",
        ),
        (
            name="first primary branch rank",
            value=string(valueat(primary.global_parameters.production_start, 0.0)),
            unit="trunk rank",
            evidence="tuned",
        ),
        (
            name="primary branches per eligible rank",
            value=string(valueat(primary.global_parameters.axillary_count, 0.0)),
            unit="axes",
            evidence="coffee opposite-node organization",
        ),
        (
            name="primary branch realization probability",
            value=string(valueat(primary.global_parameters.axillary_probability, 0.0)),
            unit="probability",
            evidence="tuned to S3 primary branch count",
        ),
        (
            name="primary metamer-position relationship",
            value="-1 + 1.2x - 0.01x^2",
            unit="metamers; x=trunk metamers above insertion",
            evidence="measured Rubi irrigated relationship (R2=0.94)",
        ),
        (
            name="secondary branch realization probability",
            value=string(valueat(secondary.global_parameters.axillary_probability, 1.0)),
            unit="probability per eligible primary metamer",
            evidence="tuned to S3 secondary branch count",
        ),
        (
            name="secondary branch type",
            value="delayed type 1 (proleptic)",
            unit="AMAPSim branching pathway",
            evidence="coffee architecture description",
        ),
        (
            name="secondary proleptic dormancy",
            value="NegativeBinomial(2, 0.65)",
            unit="PA3 metamer-emission intervals",
            evidence="Snoeck law family; authored illustrative parameters",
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
            name="primary-pair opposition residual",
            value="Uniform(-5, 5)",
            unit="degrees",
            evidence="authored naturalism tolerance",
        ),
        (
            name="leaf lifespan",
            value="Truncated(Normal(3.7, 0.45), 3.05, 5.0)",
            unit="developmental horizons",
            evidence="authored pending calendar-time calibration",
        ),
        (
            name="Rubi leaf-area allometry",
            value="0.4616l + 0.3067l^2",
            unit="cm2; l in cm",
            evidence="measured relationship (R2=0.994)",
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
        passed = metrics.trunk_internode_count == 24 &&
                 20 <= metrics.primary_branch_count <= 34 &&
                 180 <= metrics.primary_branch_metamer_count <= 300 &&
                 metrics.first_primary_branch_rank == 7 &&
                 22 <= metrics.last_primary_branch_rank <= 24 &&
                 metrics.primary_metamer_curve_rmse <= 2.0 &&
                 1 <= metrics.secondary_branch_count <= 30 &&
                 1 <= metrics.secondary_branch_metamer_count <= 110 &&
                 450 <= metrics.developed_leaf_count <= 850 &&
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
    azimuth=COFFEE_SVG_CAMERAS.stage.azimuth,
    elevation=COFFEE_SVG_CAMERAS.stage.elevation,
    width::Integer=COFFEE_SVG_DIMENSIONS.width,
    height::Integer=COFFEE_SVG_DIMENSIONS.height,
)
    endswith(lowercase(path), ".svg") ||
        throw(ArgumentError("the dependency-free coffee renderer writes SVG files"))
    right, up, view = _projection_basis(azimuth, elevation)
    leaf_outline = _leaf_outline_coordinates(COFFEE_LEAF_PROTOTYPE.ref_mesh)
    geometry_rows = geometry_table(snapshot.result)
    shapes = NamedTuple[]

    for row in geometry_rows
        node = MultiScaleTreeGraph.get_node(
            snapshot.result.topology.scene,
            row.organ_id,
        )
        node === nothing && error("geometry row refers to an unknown organ")
        geometry = node[:geometry]
        kind = row.organ_kind
        if kind == :leaf
            world = [_transformed_point(geometry, point) for point in leaf_outline]
            projected = [(_dot3(point, right), _dot3(point, up)) for point in world]
            depth = sum(_dot3(point, view) for point in world) / length(world)
            push!(shapes, (; kind=:leaf, projected, depth, model_width=0.0))
        else
            world = [
                (row.base_x, row.base_y, row.base_z),
                (row.tip_x, row.tip_y, row.tip_z),
            ]
            projected = [(_dot3(point, right), _dot3(point, up)) for point in world]
            depth = sum(_dot3(point, view) for point in world) / length(world)
            model_width = (Float64(row.base_width) + Float64(row.top_width)) / 2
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
                line_width = clamp(shape.model_width * scale * 0.55, 0.65, 14.0)
                write(io, "<line x1=\"$(number(start[1]))\" y1=\"$(number(start[2]))\" x2=\"$(number(stop[1]))\" y2=\"$(number(stop[2]))\" stroke=\"#735139\" stroke-width=\"$(number(line_width))\"/>\n")
            end
        end
        write(io, "</g>\n</svg>\n")
    end
    return path
end

_cross2(origin, a, b) =
    (a[1] - origin[1]) * (b[2] - origin[2]) -
    (a[2] - origin[2]) * (b[1] - origin[1])

function _convex_hull(points)
    ordered = sort!(unique(collect(points)); by=point -> (point[1], point[2]))
    length(ordered) <= 2 && return ordered
    lower = Tuple{Float64,Float64}[]
    for point in ordered
        while length(lower) >= 2 && _cross2(lower[end - 1], lower[end], point) <= 0
            pop!(lower)
        end
        push!(lower, point)
    end
    upper = Tuple{Float64,Float64}[]
    for point in Iterators.reverse(ordered)
        while length(upper) >= 2 && _cross2(upper[end - 1], upper[end], point) <= 0
            pop!(upper)
        end
        push!(upper, point)
    end
    return vcat(lower[1:(end - 1)], upper[1:(end - 1)])
end

function render_plantgeom_reference(
    path;
    source_path::AbstractString=PLANTGEOM_RUBI_OPF_PATH,
    azimuth=COFFEE_SVG_CAMERAS.perspective.azimuth,
    elevation=COFFEE_SVG_CAMERAS.perspective.elevation,
    width::Integer=COFFEE_SVG_DIMENSIONS.width,
    height::Integer=COFFEE_SVG_DIMENSIONS.height,
)
    endswith(lowercase(path), ".svg") || throw(ArgumentError(
        "the dependency-free PlantGeom reference renderer writes SVG files",
    ))
    isfile(source_path) || throw(ArgumentError(
        "PlantGeom Rubi OPF not found at $source_path",
    ))
    reference = PlantGeom.read_opf(source_path)
    right, up, view = _projection_basis(azimuth, elevation)
    shapes = NamedTuple[]
    for node in MultiScaleTreeGraph.traverse(reference, identity)
        symbol = MultiScaleTreeGraph.symbol(node)
        symbol in (:Metamer, :Leaf) || continue
        mesh = PlantGeom.refmesh_to_mesh(node)
        coordinates = PlantGeom.GeometryBasics.coordinates(mesh)
        world = [(point[1], point[2], point[3]) for point in coordinates]
        projected = Tuple{Float64,Float64}[
            (_dot3(point, right), _dot3(point, up)) for point in world
        ]
        hull = _convex_hull(projected)
        length(hull) >= 3 || continue
        depth = sum(_dot3(point, view) for point in world) / length(world)
        push!(shapes, (; kind=symbol == :Leaf ? :leaf : :wood, projected=hull, depth))
    end
    isempty(shapes) && error("Cannot render an empty PlantGeom reference plant.")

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
<title id="title">PlantGeom shipped Rubi coffee specimen</title>
<desc id="description">Vector projection regenerated from the geometry embedded in PlantGeom's shipped coffee OPF specimen.</desc>
<metadata>generator=examples/coffee/run.jl; source=$(basename(source_path)); units=m</metadata>
<rect width="100%" height="100%" fill="#f7f5ed"/>
<text x="$(width / 2)" y="25" text-anchor="middle" font-family="system-ui,sans-serif" font-size="17" fill="#263126">PlantGeom Rubi specimen</text>
<g stroke-linejoin="round" stroke-linecap="round">
""")
        for shape in sort(shapes; by=shape -> shape.depth)
            points = screen.(shape.projected)
            coordinates = join(
                ("$(number(point[1])),$(number(point[2]))" for point in points),
                " ",
            )
            if shape.kind == :leaf
                write(io, "<polygon points=\"$coordinates\" fill=\"#2f7d45\" fill-opacity=\"0.86\" stroke=\"#205b32\" stroke-width=\"0.35\"/>\n")
            else
                write(io, "<polygon points=\"$coordinates\" fill=\"#735139\" fill-opacity=\"0.94\" stroke=\"#5e402d\" stroke-width=\"0.25\"/>\n")
            end
        end
        write(io, "</g>\n</svg>\n")
    end
    return path
end

file_sha256(path) = bytes2hex(SHA.sha256(read(path)))

function _relative_file_record(path::AbstractString, root::AbstractString)
    isfile(path) || throw(ArgumentError("provenance source not found at $path"))
    relative_path = relpath(abspath(path), abspath(root))
    isabspath(relative_path) && error("provenance paths must be relative")
    return Dict(
        "relative_path" => relative_path,
        "sha256" => file_sha256(path),
    )
end

function _example_environment_file_records()
    records = Dict{String,Any}()
    for filename in ("Project.toml", "Manifest.toml")
        path = joinpath(EXAMPLE_DIR, filename)
        isfile(path) || continue
        records[filename] = _relative_file_record(path, EXAMPLE_DIR)
    end
    return records
end

function _coffee_package_versions()
    return Dict(
        "AMAPSim" => string(pkgversion(AMAPSim)),
        "Distributions" => string(pkgversion(parentmodule(Normal))),
        "MultiScaleTreeGraph" => string(pkgversion(MultiScaleTreeGraph)),
        "PlantGeom" => string(pkgversion(PlantGeom)),
        "PlantSimEngine" => string(pkgversion(PlantSimEngine)),
        "Tables" => string(pkgversion(Tables)),
    )
end

function _effective_lateral_production_records(parameters)
    return [
        Dict(
            "lateral_production_index" => production_index,
            "name" => profile.name,
            "organ_symbol" => string(profile.organ_symbol),
        ) for (production_index, profile) in
        enumerate(parameters.lateral_productions)
    ]
end

function _svg_rendering_descriptor(
    path::AbstractString;
    seed,
    horizon,
    renderer::AbstractString,
    camera_name::Symbol,
    camera,
    source::AbstractString,
    width::Integer=COFFEE_SVG_DIMENSIONS.width,
    height::Integer=COFFEE_SVG_DIMENSIONS.height,
)
    return (
        path=String(path),
        seed=isnothing(seed) ? "not_applicable" : string(seed),
        horizon=isnothing(horizon) ? "not_applicable" : string(horizon),
        renderer=String(renderer),
        camera_name=string(camera_name),
        camera_azimuth_radians=Float64(camera.azimuth),
        camera_elevation_radians=Float64(camera.elevation),
        width_px=Int(width),
        height_px=Int(height),
        source=String(source),
    )
end

function _svg_rendering_records(renderings, artifacts, record_directory)
    expected_paths = sort!(
        unique([
            abspath(artifact) for artifact in artifacts if
            isfile(artifact) && endswith(lowercase(artifact), ".svg")
        ]),
    )
    described_paths = sort!(unique([
        abspath(rendering.path) for rendering in renderings
    ]))
    described_paths == expected_paths || throw(ArgumentError(
        "every retained SVG artifact must have exactly one provenance record",
    ))
    length(described_paths) == length(renderings) || throw(ArgumentError(
        "SVG provenance records must not repeat an artifact",
    ))

    records = Dict{String,Any}[]
    for rendering in renderings
        endswith(lowercase(rendering.path), ".svg") || throw(ArgumentError(
            "coffee visual provenance records vector SVG artifacts only",
        ))
        isfile(rendering.path) || throw(ArgumentError(
            "rendered SVG not found at $(rendering.path)",
        ))
        relative_path = relpath(abspath(rendering.path), abspath(record_directory))
        isabspath(relative_path) && error("rendered SVG paths must be relative")
        push!(records, Dict(
            "relative_path" => relative_path,
            "sha256" => file_sha256(rendering.path),
            "format" => "SVG vector",
            "seed" => rendering.seed,
            "horizon" => rendering.horizon,
            "renderer" => rendering.renderer,
            "source" => rendering.source,
            "camera" => Dict(
                "name" => rendering.camera_name,
                "azimuth_radians" => rendering.camera_azimuth_radians,
                "elevation_radians" => rendering.camera_elevation_radians,
            ),
            "dimensions" => Dict(
                "width_px" => rendering.width_px,
                "height_px" => rendering.height_px,
            ),
        ))
    end
    sort!(records; by=record -> record["relative_path"])
    return records
end

function write_example_record(
    path,
    snapshots,
    ensemble,
    artifacts;
    svg_renderings=NamedTuple[],
    comparison_snapshot=nothing,
    continuation_snapshot=nothing,
    reference_metrics=nothing,
)
    final_architecture = architecture_metrics(last(snapshots))
    final_geometry = geometry_metrics(last(snapshots))
    record = Dict(
        "schema_version" => COFFEE_EXAMPLE_RECORD_SCHEMA_VERSION,
        "example" => "Coffea arabica cv. Rubi, irrigated S3 structural example",
        "scope" => "thesis-backed structural target; developmental time is not mapped to days after planting",
        "canonical_seed" => CANONICAL_SEED,
        "developmental_horizons" => collect(DEVELOPMENTAL_HORIZONS),
        "ensemble_seeds" => collect(getfield.(ensemble, :seed)),
        "ensemble_passed" => all(getfield.(ensemble, :passed)),
        "parameter_sha256" => file_sha256(PARAMETER_PATH),
        "provenance_sha256" => file_sha256(PROVENANCE_PATH),
        "driver_sha256" => file_sha256(@__FILE__),
        "effective_lateral_productions" =>
            _effective_lateral_production_records(last(snapshots).parameters),
        "leaf_reference_mesh" => Dict(
            "name" => COFFEE_LEAF_PROTOTYPE.ref_mesh.name,
            "shared_by_all_leaves" => true,
            "vertex_count" => length(PlantGeom.GeometryBasics.coordinates(COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh)),
            "triangle_count" => length(PlantGeom.GeometryBasics.faces(COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh)),
            "source" => _relative_file_record(
                COFFEE_LEAF_MESH_SOURCE_PATH,
                EXAMPLE_DIR,
            ),
        ),
        "plantgeom_coffee_opf" => merge(
            Dict("package" => "PlantGeom"),
            _relative_file_record(PLANTGEOM_RUBI_OPF_PATH, pkgdir(PlantGeom)),
        ),
        "final_architecture" => Dict(string(name) => value for (name, value) in pairs(final_architecture)),
        "final_geometry" => Dict(string(name) => value for (name, value) in pairs(final_geometry)),
        "environment" => Dict(
            "julia_version" => string(VERSION),
            "amapsim_version" => string(pkgversion(AMAPSim)),
            "plantgeom_version" => string(pkgversion(PlantGeom)),
            "package_versions" => _coffee_package_versions(),
            "project_files" => _example_environment_file_records(),
        ),
        "artifacts" => Dict(
            basename(artifact) => Dict(
                "sha256" => file_sha256(artifact),
                "bytes" => filesize(artifact),
            ) for artifact in artifacts if isfile(artifact)
        ),
        "svg_renderings" => _svg_rendering_records(
            svg_renderings,
            artifacts,
            dirname(path),
        ),
    )
    if comparison_snapshot !== nothing
        record["plantgeom_comparison"] = Dict(
            "horizon" => comparison_snapshot.horizon,
            "plantgeom_rubi_targets" => Dict(
                string(name) => value for
                (name, value) in pairs(PLANTGEOM_RUBI_TARGETS)
            ),
            "realized_amapsim" => Dict(
                string(name) => value for
                (name, value) in pairs(coffee_comparison_metrics(comparison_snapshot))
            ),
            "measured_plantgeom" => Dict(
                string(name) => value for
                (name, value) in pairs(reference_metrics)
            ),
        )
    end
    if continuation_snapshot !== nothing
        record["continuation_audit"] = Dict(
            "horizon" => continuation_snapshot.horizon,
            "realized_architecture" => Dict(
                string(name) => value for
                (name, value) in pairs(late_architecture_metrics(continuation_snapshot))
            ),
        )
    end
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
    ensemble = ensemble_summary(
        smoke ? ENSEMBLE_SEEDS[1:3] : ENSEMBLE_SEEDS;
        validate_population=!smoke,
    )
    comparison_snapshot = smoke ? nothing : grow_coffee(
        PLANTGEOM_COMPARISON_HORIZON;
        reconstruct_geometry=true,
    )
    reference_metrics = isnothing(comparison_snapshot) ? nothing :
                        plantgeom_reference_metrics()
    comparison_architecture = isnothing(comparison_snapshot) ? nothing :
                              validate_plantgeom_comparison(comparison_snapshot)
    comparison_rows = isnothing(comparison_snapshot) ? nothing :
                      plantgeom_comparison_rows(comparison_snapshot, reference_metrics)
    continuation_snapshot = smoke ? nothing : grow_coffee(
        CONTINUATION_AUDIT_HORIZON;
        reconstruct_geometry=false,
    )
    continuation_architecture = isnothing(continuation_snapshot) ? nothing :
                                validate_continuing_architecture(
        continuation_snapshot,
        comparison_snapshot,
    )

    parameter_path = joinpath(output_dir, "coffee-parameter-summary.csv")
    topology_path = joinpath(output_dir, "coffee-topology-summary.csv")
    geometry_summary_path = joinpath(output_dir, "coffee-geometry-summary.csv")
    geometry_table_path = joinpath(output_dir, "coffee-final-organs.csv")
    ensemble_path = joinpath(output_dir, "coffee-ensemble-summary.csv")
    manifest_path = joinpath(output_dir, "coffee-run-manifest.toml")
    record_path = joinpath(output_dir, "coffee-example-record.toml")
    mtg_path = joinpath(output_dir, "coffee-final.mtg")
    opf_path = joinpath(output_dir, "coffee-final.opf")
    comparison_path = joinpath(output_dir, "coffee-plantgeom-comparison.csv")
    continuation_path = joinpath(output_dir, "coffee-continuation-audit.csv")

    write_csv(parameter_path, parameter_summary(first(snapshots).parameters))
    write_csv(topology_path, architecture_rows)
    write_csv(geometry_summary_path, geometry_rows)
    write_csv(geometry_table_path, geometry_table(last(snapshots).result))
    write_csv(ensemble_path, ensemble)
    if comparison_rows !== nothing
        write_csv(comparison_path, comparison_rows)
    end
    if continuation_architecture !== nothing
        write_csv(continuation_path, [continuation_architecture])
    end
    manifest_outputs = [
        parameter_path,
        topology_path,
        geometry_summary_path,
        geometry_table_path,
        ensemble_path,
    ]
    comparison_rows !== nothing && push!(manifest_outputs, comparison_path)
    continuation_architecture !== nothing && push!(manifest_outputs, continuation_path)
    write_run_manifest(
        manifest_path,
        last(snapshots).result;
        outputs=manifest_outputs,
        include_geometry=true,
        include_lateral_geometry=true,
        include_mesh_summary=true,
        overwrite=true,
    )
    write_plant(mtg_path, last(snapshots).result; overwrite=true)
    write_plant(opf_path, last(snapshots).result; overwrite=true)

    image_paths = String[]
    svg_renderings = NamedTuple[]
    if render
        for snapshot in snapshots
            camera = COFFEE_SVG_CAMERAS.stage
            image_path = joinpath(
                output_dir,
                "coffee-horizon-$(Int(snapshot.horizon)).svg",
            )
            render_snapshot(
                snapshot,
                image_path;
                azimuth=camera.azimuth,
                elevation=camera.elevation,
                width=COFFEE_SVG_DIMENSIONS.width,
                height=COFFEE_SVG_DIMENSIONS.height,
            )
            push!(image_paths, image_path)
            push!(svg_renderings, _svg_rendering_descriptor(
                image_path;
                seed=snapshot.seed,
                horizon=snapshot.horizon,
                renderer=COFFEE_SVG_RENDERERS.snapshot,
                camera_name=:stage,
                camera,
                source="AMAPSim developmental snapshot",
            ))
        end
        for view_name in COFFEE_FINAL_SVG_VIEWS
            camera = getproperty(COFFEE_SVG_CAMERAS, view_name)
            name = string(view_name)
            image_path = joinpath(output_dir, "coffee-final-$name.svg")
            render_snapshot(
                last(snapshots),
                image_path;
                azimuth=camera.azimuth,
                elevation=camera.elevation,
                width=COFFEE_SVG_DIMENSIONS.width,
                height=COFFEE_SVG_DIMENSIONS.height,
            )
            push!(image_paths, image_path)
            push!(svg_renderings, _svg_rendering_descriptor(
                image_path;
                seed=last(snapshots).seed,
                horizon=last(snapshots).horizon,
                renderer=COFFEE_SVG_RENDERERS.snapshot,
                camera_name=view_name,
                camera,
                source="AMAPSim final developmental snapshot",
            ))
        end
        if comparison_snapshot !== nothing
            for view_name in COFFEE_FINAL_SVG_VIEWS
                camera = getproperty(COFFEE_SVG_CAMERAS, view_name)
                name = string(view_name)
                image_path = joinpath(output_dir, "coffee-comparison-$name.svg")
                render_snapshot(
                    comparison_snapshot,
                    image_path;
                    azimuth=camera.azimuth,
                    elevation=camera.elevation,
                    width=COFFEE_SVG_DIMENSIONS.width,
                    height=COFFEE_SVG_DIMENSIONS.height,
                )
                push!(image_paths, image_path)
                push!(svg_renderings, _svg_rendering_descriptor(
                    image_path;
                    seed=comparison_snapshot.seed,
                    horizon=comparison_snapshot.horizon,
                    renderer=COFFEE_SVG_RENDERERS.snapshot,
                    camera_name=view_name,
                    camera,
                    source="AMAPSim PlantGeom-comparison snapshot",
                ))
            end
            for view_name in COFFEE_REFERENCE_SVG_VIEWS
                camera = getproperty(COFFEE_SVG_CAMERAS, view_name)
                name = string(view_name)
                image_path = joinpath(
                    output_dir,
                    "coffee-plantgeom-reference-$name.svg",
                )
                render_plantgeom_reference(
                    image_path;
                    azimuth=camera.azimuth,
                    elevation=camera.elevation,
                    width=COFFEE_SVG_DIMENSIONS.width,
                    height=COFFEE_SVG_DIMENSIONS.height,
                )
                push!(image_paths, image_path)
                push!(svg_renderings, _svg_rendering_descriptor(
                    image_path;
                    seed=nothing,
                    horizon=nothing,
                    renderer=COFFEE_SVG_RENDERERS.plantgeom_reference,
                    camera_name=view_name,
                    camera,
                    source="static PlantGeom shipped coffee OPF; seed and horizon do not apply",
                ))
            end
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
    comparison_rows !== nothing && push!(artifacts, comparison_path)
    continuation_architecture !== nothing && push!(artifacts, continuation_path)
    write_example_record(
        record_path,
        snapshots,
        ensemble,
        artifacts;
        svg_renderings,
        comparison_snapshot,
        continuation_snapshot,
        reference_metrics,
    )
    return (;
        snapshots,
        ensemble,
        final_architecture=last(architecture_rows),
        final_geometry=last(geometry_rows),
        comparison_snapshot,
        comparison_architecture,
        reference_metrics,
        continuation_snapshot,
        continuation_architecture,
        output_dir=abspath(output_dir),
        artifacts=(artifacts..., record_path),
    )
end

if abspath(PROGRAM_FILE) == @__FILE__
    main()
end
