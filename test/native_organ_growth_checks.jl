module NativeOrganGrowthChecks

using Test
using AMAPSim
using PlantSimEngine
include(joinpath(@__DIR__, "native_pse_checks.jl"))
const Fixtures = NativePSEChecks
const Native = Fixtures.Native
const Adapter = Fixtures.Adapter

dimensions(organ) = Native.OrganDimensions(organ.length,
    organ.diameter_top, organ.diameter_bottom)

function check_potential_actual_geometry()
    @testset "Nominal organ targets remain separate from realized dimensions" begin
        reference = Native.simulate(Fixtures.BRANCH46, 1.0; seed=1)
        expected = dimensions.(reference.plant.organs)
        model = Native.NativeModel(Fixtures.BRANCH46; seed=1)
        Native.advance_to!(model, 1.0; geometry=false)
        rng_before = Fixtures.snapshot(model.plant.rng)
        growth = Native.OrganGrowthState()
        Native.refresh_potential!(growth, model)
        @test growth.revision == 1
        @test growth.potential == expected
        @test all(organ -> organ.length == organ.diameter_top == organ.diameter_bottom == 0,
            model.plant.organs)
        @test all(iszero, growth.structural_mass_gDM)
        @test Fixtures.snapshot(model.plant.rng) == rng_before
        for id in eachindex(growth.realized)
            nominal = growth.potential[id]
            growth.realized[id] = Native.OrganDimensions(nominal.length / 2,
                nominal.diameter_top / 2, nominal.diameter_bottom / 2)
        end
        Native.project_realized!(growth, model)
        for (id, organ) in enumerate(model.plant.organs)
            @test dimensions(organ) == growth.realized[id]
            expected_tip = ntuple(i -> organ.base[i] + organ.frame[1][i] * organ.length, 3)
            @test organ.tip == expected_tip
            @test organ.length == expected[id].length / 2
        end
        for axis in model.plant.axes
            for index in 2:length(axis.organ_ids)
                previous = model.plant.organs[axis.organ_ids[index-1]]
                current = model.plant.organs[axis.organ_ids[index]]
                @test current.base == previous.tip
            end
        end
        realized = copy(growth.realized)
        Native.refresh_potential!(growth, model)
        @test growth.potential == expected # funding never changes nominal taper
        @test growth.realized == realized
        @test dimensions.(model.plant.organs) == realized
        @test Fixtures.snapshot(model.plant.rng) == rng_before
        Native.copy_potential_to_realized!(growth, model)
        @test dimensions.(model.plant.organs) == expected
        @test Native.observations(model) == Native.observations(reference)
        @test all(iszero, growth.structural_mass_gDM) # geometry-only is not a biomass law
    end
end

function check_removed_mass_and_ownership()
    @testset "Removed biomass is counted once without refunding construction carbon" begin
        for T in (Float32, Float64)
            model = Native.simulate(Fixtures.BRANCH46, 1.0; seed=1)
            growth = Native.OrganGrowthState(T)
            Native.refresh_potential!(growth, model)
            growth.structural_mass_gDM .= one(T)
            growth.spent_carbon_gC = T(10)
            removed = length(model.plant.axes[2].organ_ids)
            @test removed > 0
            Native.NativeAMAPPlantEngine.remove_axis!(model.plant, 2)
            Native.refresh_potential!(growth, model)
            @test growth.removed_dry_mass_gDM === T(removed)
            @test sum(growth.structural_mass_gDM) == T(length(model.plant.organs)-removed)
            @test growth.spent_carbon_gC === T(10)
            Native.refresh_potential!(growth, model)
            @test growth.removed_dry_mass_gDM === T(removed)
            @test growth.spent_carbon_gC === T(10)
            other = Native.NativeModel(Fixtures.BRANCH46; seed=1)
            @test_throws ArgumentError Native.refresh_potential!(growth, other)
            growth.failed = true
            @test_throws ArgumentError Native.project_realized!(growth, model)
        end
        @test_throws ArgumentError Native.OrganDimensions(-1.0f0, 1.0f0, 1.0f0)
        @test_throws ArgumentError Native.OrganDimensions(1.0, Inf, 1.0)
    end
end

function check_explicit_frustum_units()
    @testset "Demand volume uses explicit native-to-cm conversion" begin
        dimensions = Native.OrganDimensions(2.0f0, 2.0f0, 2.0f0)
        for T in (Float32, Float64)
            unit = Adapter.FrustumGrowthDemand(density_gDM_per_cm3=T(0.5),
                construction_cost_gC_per_gDM=T(2), cm_per_native_unit=one(T))
            volume = Adapter.potential_frustum_volume(unit, dimensions)
            @test volume isa T
            @test volume ≈ T(2)*T(pi)
            doubled = Adapter.FrustumGrowthDemand(density_gDM_per_cm3=T(0.5),
                construction_cost_gC_per_gDM=T(2), cm_per_native_unit=T(2))
            @test Adapter.potential_frustum_volume(doubled, dimensions) ≈ T(8)*volume
            @test Adapter._growth_numeric_type(unit) === T
            @test Adapter._growth_numeric_type(Adapter.SequentialGrowthAllocation(
                initial_reserve_gC=zero(T))) === T
            @test Adapter._growth_numeric_type(Adapter.IsometricExpansion(T)) === T
        end
        @test_throws ArgumentError Adapter.FrustumGrowthDemand(
            density_gDM_per_cm3=0.5, construction_cost_gC_per_gDM=2.0,
            cm_per_native_unit=0.0)
        @test_throws DomainError Adapter.FrustumGrowthDemand(
            density_gDM_per_cm3=-0.5, construction_cost_gC_per_gDM=2.0,
            cm_per_native_unit=1.0)
        @test_throws ArgumentError Adapter.FrustumGrowthDemand(
            density_gDM_per_cm3=0.0, construction_cost_gC_per_gDM=2.0,
            cm_per_native_unit=1.0)
    end
end

function run_checks()
    check_potential_actual_geometry()
    check_removed_mass_and_ownership()
    check_explicit_frustum_units()
end

end
