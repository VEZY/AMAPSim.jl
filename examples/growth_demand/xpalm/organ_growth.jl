"""Illustrative construction targets for woody internodes and flat leaves in the Merisier FPA."""
Base.@kwdef struct MerisierOrganMass <: PlantSimEngine.Examples.AbstractCarbon_DemandModel
    wood::Adapter.FrustumGrowthDemand{Float64} = Adapter.FrustumGrowthDemand(;
        density_gDM_per_cm3=0.5, construction_cost_gC_per_gDM=0.5, cm_per_native_unit=1.0)
    # Transverse span of the normalized merisier 'feumeri' mesh.
    leaf_width_per_native_diameter::Float64 = 0.378184
    leaf_mass_per_area_gDM_per_cm2::Float64 = 0.005
    leaf_construction_cost_gC_per_gDM::Float64 = 0.5
end
PlantSimEngine.inputs_(::MerisierOrganMass) = (
    native_id=Required(Integer), botanical_role=Required(Symbol),
    potential_length=Required(Real), potential_diameter_top=Required(Real),
    potential_diameter_bottom=Required(Real))
PlantSimEngine.outputs_(::MerisierOrganMass) = (
    organ_growth_id=0, target_mass_gDM=0.0, construction_cost_gC_per_gDM=0.0)
PlantSimEngine.variable_contracts_(::MerisierOrganMass) = (
    organ_growth_id=Adapter.ORGAN_GROWTH_ID_CONTRACT,
    target_mass_gDM=Adapter.ORGAN_TARGET_MASS_CONTRACT,
    construction_cost_gC_per_gDM=Adapter.ORGAN_CONSTRUCTION_COST_CONTRACT)

function PlantSimEngine.run!(model::MerisierOrganMass, status, env, constants, context)
    status.organ_growth_id = status.native_id
    if status.botanical_role === :Leaf
        length_cm = Float64(status.potential_length)
        width_cm = model.leaf_width_per_native_diameter * status.potential_diameter_bottom
        area_cm2 = length_cm * width_cm / 2
        status.target_mass_gDM = area_cm2 * model.leaf_mass_per_area_gDM_per_cm2
        status.construction_cost_gC_per_gDM = model.leaf_construction_cost_gC_per_gDM
    else
        dimensions = NativeAMAP.OrganDimensions(status.potential_length,
            status.potential_diameter_top, status.potential_diameter_bottom)
        volume_cm3 = Adapter.potential_frustum_volume(model.wood, dimensions)
        status.target_mass_gDM = volume_cm3 * model.wood.density_gDM_per_cm3
        status.construction_cost_gC_per_gDM = model.wood.construction_cost_gC_per_gDM
    end
    return nothing
end

"""Preserve wood density and one-sided leaf mass per area during partial funding."""
struct MerisierExpansion <: PlantSimEngine.Examples.AbstractGrowthModel end
PlantSimEngine.inputs_(::MerisierExpansion) = merge(PlantSimEngine.inputs_(Adapter.IsometricExpansion()),
    (leaf_ids=Required(AbstractVector),))
PlantSimEngine.outputs_(::MerisierExpansion) = PlantSimEngine.outputs_(Adapter.IsometricExpansion())
PlantSimEngine.variable_contracts_(::MerisierExpansion) = merge(
    PlantSimEngine.variable_contracts_(Adapter.IsometricExpansion()),
    (leaf_ids=Adapter.ORGAN_GROWTH_ID_CONTRACT,))

function PlantSimEngine.run!(::MerisierExpansion, status, env, constants, context)
    leaf_ids = Set(status.leaf_ids)
    function funded_dimensions(demand, mass, previous)
        fraction = min(1.0, mass / demand.target_mass_gDM)
        scale = demand.organ_id in leaf_ids ? sqrt(fraction) : cbrt(fraction)
        d = demand.target_dimensions
        return NativeAMAP.OrganDimensions(scale * d.length,
            scale * d.diameter_top, scale * d.diameter_bottom)
    end
    balance = Adapter.realize_growth!(status._native_pse_state, status.growth_allocation,
        funded_dimensions)
    for (name, value) in pairs(balance)
        setproperty!(status, name, value)
    end
    status.actual_geometry_revision += 1
    return nothing
end
