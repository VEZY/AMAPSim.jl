# Coffee parameter profile, empirical targets, and replaceable distributions.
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
