module NativeOrganDemandBridgeChecks

using Test
using AMAPSim
using PlantSimEngine
include(joinpath(@__DIR__, "native_pse_checks.jl"))
const Fixtures = NativePSEChecks
const Native = Fixtures.Native
const Adapter = Fixtures.Adapter

"""An organ-scale scientific model, independent of the plant batch demand model."""
struct OrganFrustumDemand{M} <: PlantSimEngine.Examples.AbstractCarbon_DemandModel
    coefficients::M
end
PlantSimEngine.inputs_(::OrganFrustumDemand) = (
    native_id=Required(Integer), potential_length=Required(Real),
    potential_diameter_top=Required(Real), potential_diameter_bottom=Required(Real))
PlantSimEngine.outputs_(model::OrganFrustumDemand) = (
    organ_growth_id=0,
    potential_mass_gDM=zero(model.coefficients.density_gDM_per_cm3),
    construction_cost_gC_per_gDM=model.coefficients.construction_cost_gC_per_gDM,
    demand_calls=0)
PlantSimEngine.variable_contracts_(::OrganFrustumDemand) = (
    organ_growth_id=Adapter.ORGAN_GROWTH_ID_CONTRACT,
    potential_mass_gDM=Adapter.ORGAN_TARGET_MASS_CONTRACT,
    construction_cost_gC_per_gDM=Adapter.ORGAN_CONSTRUCTION_COST_CONTRACT)
function PlantSimEngine.run!(model::OrganFrustumDemand, status, environment, constants, context)
    dimensions = Native.OrganDimensions(status.potential_length,
        status.potential_diameter_top, status.potential_diameter_bottom)
    status.organ_growth_id = status.native_id
    status.potential_mass_gDM = Adapter.potential_frustum_volume(model.coefficients,
        dimensions) * model.coefficients.density_gDM_per_cm3
    status.construction_cost_gC_per_gDM = model.coefficients.construction_cost_gC_per_gDM
    status.demand_calls += 1
    return nothing
end

function coefficients(::Type{T}) where {T}
    return Adapter.FrustumGrowthDemand(density_gDM_per_cm3=T(0.5),
        construction_cost_gC_per_gDM=T(0.7), cm_per_native_unit=one(T))
end

function organ_specs(::Type{T}, reserve; scale=:Internode) where {T}
    source = ModelSpec(OrganFrustumDemand(coefficients(T));
        name=:organ_demand, on=Many(scale=scale))
    selector(var) = Many(scale=scale, within=Subtree(), application=:organ_demand, var=var)
    collector = ModelSpec(Adapter.OrganDemandCollector(T);
        name=:native_demand, on=Many(scale=:Plant), inputs=(
            native_ids=selector(:organ_growth_id),
            target_masses_gDM=selector(:potential_mass_gDM),
            construction_costs_gC_per_gDM=selector(:construction_cost_gC_per_gDM)))
    allocation = ModelSpec(Adapter.SequentialGrowthAllocation(initial_reserve_gC=T(reserve));
        name=:native_allocation, on=Many(scale=:Plant), inputs=(
            growth_demands=One(within=Self(), application=:native_demand, var=:growth_demands),))
    expansion = ModelSpec(Adapter.IsometricExpansion(T);
        name=:native_expansion, on=Many(scale=:Plant), inputs=(
            growth_allocation=One(within=Self(), application=:native_allocation,
                var=:growth_allocation),))
    return (source, collector, allocation, expansion)
end

function build_bridge(::Type{T}, reserve; ids=(:tree,), rate=0.25) where {T}
    plants = Tuple(Adapter.NativePlant(id, Fixtures.BRANCH46; seed=1) for id in ids)
    rates = ModelSpec(Adapter.ConstantDevelopmentRate(rate_per_second=rate);
        name=:rate, on=Many(scale=:Plant))
    return Adapter.scenario(plants; mode=:coupled, realization=:models,
        growth_numeric_type=T, applications=(rates, organ_specs(T, reserve)...),
        environment=(duration_seconds=1.0, cumulative_carbon_supply_gC=zero(T)))
end

function check_organ_models_drive_growth()
    @testset "Organ-scale PSE potential demand feeds allocation and actual expansion" begin
        for T in (Float32, Float64), reserve in (zero(T), T(0.01), T(100))
            bridge = build_bridge(T, reserve)
            bulk = Adapter.scenario((Adapter.NativePlant(:tree, Fixtures.BRANCH46; seed=1),);
                mode=:coupled,
                applications=(ModelSpec(Adapter.ConstantDevelopmentRate(rate_per_second=0.25);
                    name=:rate, on=Many(scale=:Plant)),),
                growth_models=(demand=coefficients(T),
                    allocation=Adapter.SequentialGrowthAllocation(initial_reserve_gC=reserve),
                    expansion=Adapter.IsometricExpansion(T)),
                environment=(duration_seconds=1.0, cumulative_carbon_supply_gC=zero(T)))
            bridge_sim = bulk_sim = nothing
            for step in 1:4
                bridge_sim = step == 1 ? run!(bridge; steps=1, outputs=:none) :
                    (step!(bridge_sim); bridge_sim)
                bulk_sim = step == 1 ? run!(bulk; steps=1, outputs=:none) :
                    (step!(bulk_sim); bulk_sim)
                state = Adapter.native_state(bridge, :tree)
                other = Adapter.native_state(bulk, :tree)
                @test isequal(Fixtures.native_snapshot(state.native),
                    Fixtures.native_snapshot(other.native))
                @test state.organ_growth.potential == other.organ_growth.potential
                @test state.organ_growth.realized == other.organ_growth.realized
                @test state.organ_growth.structural_mass_gDM == other.organ_growth.structural_mass_gDM
                @test state.organ_growth.spent_carbon_gC === other.organ_growth.spent_carbon_gC
                @test !state.coupled_pending
                status = model_status(bridge, :tree)
                @test status.actual_geometry_revision == step
                @test reserve + status.credited_carbon_supply_gC ≈
                    status.remaining_carbon_gC + status.spent_carbon_gC
                for object in model_objects(bridge; scale=:Internode)
                    values = model_status(bridge, object)
                    id = values.native_id
                    @test values.organ_growth_id == id
                    @test values.demand_calls > 0 # newly created objects run in this exchange
                    @test values.potential_mass_gDM ≈ Adapter.potential_frustum_volume(
                        coefficients(T), state.organ_growth.potential[id]) * T(0.5)
                end
            end
            final = model_status(bridge, :tree)
            @test !isempty(model_objects(bridge; scale=:Internode))
            @test isempty(model_objects(bridge; scale=:Leaf))
            if reserve > 0
                @test final.spent_carbon_gC > 0
                @test final.living_dry_mass_gDM > 0
                @test any(>(zero(T)), Adapter.native_state(bridge, :tree).organ_growth.structural_mass_gDM)
            else
                @test iszero(final.spent_carbon_gC)
                @test iszero(final.living_dry_mass_gDM)
            end
        end
    end
end

function check_plant_scoped_collection()
    @testset "Equal raw organ IDs are collected independently within each plant" begin
        ids = (1, Symbol("1"))
        reserve = 1.0e-8
        model = build_bridge(Float64, reserve; ids=ids, rate=1.0)
        run!(model; steps=1, outputs=:none)
        first = Adapter.native_state(model, ids[1])
        second = Adapter.native_state(model, ids[2])
        @test first.organ_growth !== second.organ_growth
        @test first.organ_growth.spent_carbon_gC ≈ reserve
        @test first.organ_growth.spent_carbon_gC === second.organ_growth.spent_carbon_gC
        @test first.organ_growth.structural_mass_gDM == second.organ_growth.structural_mass_gDM
        for id in ids
            status = model_status(model, id)
            organ_ids = [model_status(model, object).organ_growth_id
                for object in model_objects(model; scale=:Internode)
                if object.parent == ObjectId(id)]
            @test length(organ_ids) == count(organ -> organ.active,
                Adapter.native_state(model, id).native.plant.organs)
            @test length(organ_ids) == length(unique(organ_ids))
            @test all(row -> row.organ_id in organ_ids, status.growth_demands.rows)
            @test status.growth_demands.plant_id == ObjectId(id)
            @test status.growth_allocation.plant_id == ObjectId(id)
            @test status.spent_carbon_gC + status.remaining_carbon_gC ≈ reserve
        end
    end
end

function run_checks()
    check_organ_models_drive_growth()
    check_plant_scoped_collection()
end

end
