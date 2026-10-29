module NativePhysiologyLedgerChecks

using Test
using AMAPSim
using PlantSimEngine
include(joinpath(@__DIR__, "native_pse_checks.jl"))
const Fixtures = NativePSEChecks
const Native = Fixtures.Native
const Adapter = Fixtures.Adapter

function fresh_state(::Type{T}) where {T<:AbstractFloat}
    model = Adapter.scenario((Adapter.NativePlant(:tree, Fixtures.BRANCH46;
        status=(development_rate=1.0,)),); mode=:coupled,
        growth_models=(
            demand=Adapter.FrustumGrowthDemand(density_gDM_per_cm3=T(0.5),
                construction_cost_gC_per_gDM=T(0.5), cm_per_native_unit=T(0.01)),
            allocation=Adapter.SequentialGrowthAllocation(initial_reserve_gC=zero(T)),
            expansion=Adapter.IsometricExpansion(T)),
        environment=(duration_seconds=1.0,))
    state = Adapter.native_state(model, :tree)
    Native.refresh_potential!(state.organ_growth, state.native)
    return state
end

empty_demands(state, ::Type{T}) where {T} = Adapter.OrganDemandBatch(
    state.plant_id, state.organ_growth.revision, Adapter.OrganGrowthDemand{T}[])

function ledger_snapshot(state)
    g = state.organ_growth
    return (potential=copy(g.potential), realized=copy(g.realized),
        mass=copy(g.structural_mass_gDM), active=copy(g.active),
        removed=g.removed_dry_mass_gDM, revision=g.revision,
        committed_revision=g.committed_revision, initialized=g.bank_initialized,
        initial=g.initial_reserve_gC, supply=g.credited_supply_gC,
        spent=g.spent_carbon_gC, loss=g.paid_carbon_loss_gC,
        failed=g.failed, native=Fixtures.native_snapshot(state.native))
end

settle(state, allocation) = Adapter.realize_growth!(state, allocation,
    (demand, mass, previous) -> previous)

function check_signed_exchange_settlement()
    @testset "Signed photosynthetic exchange settles once without implicit debt" begin
        for T in (Float32, Float64)
            state = fresh_state(T)
            rng = Fixtures.snapshot(state.native.plant.rng)
            initial, supply, loss = T(2), T(1), T(0.25)
            before = ledger_snapshot(state)
            allocation = Adapter._quote_growth_allocation(state, empty_demands(state,T),
                initial, supply, loss)
            @test isequal(ledger_snapshot(state), before) # allocation is a pure allocation
            result = settle(state, allocation)
            @test result.remaining_carbon_gC === T(2.75)
            @test result.spent_carbon_gC === zero(T)
            @test result.credited_carbon_supply_gC === supply
            @test result.paid_carbon_loss_gC === loss
            @test initial + supply ≈ result.remaining_carbon_gC +
                result.spent_carbon_gC + result.paid_carbon_loss_gC
            @test state.organ_growth.paid_carbon_loss_gC === loss
            @test Fixtures.snapshot(state.native.plant.rng) == rng

            # A later committed revision reuses cumulative exchange without
            # recrediting supply or repaying the already-accounted dark loss.
            Native.refresh_potential!(state.organ_growth, state.native)
            repeated = Adapter._quote_growth_allocation(state, empty_demands(state,T),
                initial, supply, loss)
            result2 = settle(state, repeated)
            @test result2 == result
            @test state.organ_growth.paid_carbon_loss_gC === loss
            @test Fixtures.snapshot(state.native.plant.rng) == rng

            Native.refresh_potential!(state.organ_growth, state.native)
            demands = empty_demands(state,T)
            before = ledger_snapshot(state)
            @test_throws ArgumentError Adapter._quote_growth_allocation(state,
                demands, initial, supply, prevfloat(loss))
            @test_throws ArgumentError Adapter._quote_growth_allocation(state,
                demands, initial, prevfloat(supply), loss)
            @test_throws ArgumentError Adapter._quote_growth_allocation(state,
                demands, initial, supply, T(3.5))
            @test isequal(ledger_snapshot(state), before)

            # Settlement checks cannot rely on callers using the allocation helper.
            forged_loss = Adapter.OrganAllocationBatch(state.plant_id,
                state.organ_growth.revision, initial, supply, T(3.5), loss,
                zero(T), zero(T), Adapter.AllocatedOrganGrowth{T}[])
            @test_throws ArgumentError settle(state, forged_loss)
            stale_loss = Adapter.OrganAllocationBatch(state.plant_id,
                state.organ_growth.revision, initial, supply, loss, zero(T),
                zero(T), zero(T), Adapter.AllocatedOrganGrowth{T}[])
            @test_throws ArgumentError settle(state, stale_loss)
            old_zero_loss = Adapter.OrganAllocationBatch(state.plant_id,
                state.organ_growth.revision, initial, supply, zero(T), zero(T),
                Adapter.AllocatedOrganGrowth{T}[])
            @test_throws ArgumentError settle(state, old_zero_loss)
            @test isequal(ledger_snapshot(state), before)

            increased = Adapter._quote_growth_allocation(state, demands,
                initial, supply, T(1))
            result3 = settle(state, increased)
            @test result3.remaining_carbon_gC === T(2)
            @test result3.paid_carbon_loss_gC === T(1)
            @test iszero(result3.spent_carbon_gC)
            @test initial + supply ≈ result3.remaining_carbon_gC +
                result3.paid_carbon_loss_gC + result3.spent_carbon_gC

            # The old seven-argument proposal remains compatible for the
            # construction-only case where no signed losses have been paid.
            old_state = fresh_state(T)
            old_quote = Adapter.OrganAllocationBatch(old_state.plant_id,
                old_state.organ_growth.revision, initial, supply, zero(T), zero(T),
                Adapter.AllocatedOrganGrowth{T}[])
            old_result = settle(old_state, old_quote)
            @test iszero(old_result.paid_carbon_loss_gC)
            @test old_result.remaining_carbon_gC === T(3)
        end
    end
end

mutable struct DemandStatus{S,B}
    _native_pse_state::S
    growth_demands::B
end

function check_loss_priority_and_tampering()
    @testset "Net losses have explicit priority over new construction" begin
        for T in (Float32, Float64)
            state = fresh_state(T)
            Native.advance_development!(state.native, state.development, 0.5;
                default_rate=1.0, geometry=false)
            Native.refresh_potential!(state.organ_growth, state.native)
            # A centimetre per native unit keeps these tiny fixture organs'
            # construction demand above Float32's ULP at the .125 gC bank.
            demand_model = Adapter.FrustumGrowthDemand(density_gDM_per_cm3=T(0.5),
                construction_cost_gC_per_gDM=T(0.5), cm_per_native_unit=one(T))
            status = DemandStatus(state, empty_demands(state,T))
            PlantSimEngine.run!(demand_model, status, nothing, nothing, nothing)
            demands = status.growth_demands
            @test !isempty(demands.rows)
            total_demand = sum(row.carbon_gC for row in demands.rows)
            @test total_demand > 0
            # Precisely no carbon remains for construction after the loss.
            reserve, supply, loss = T(0.125), T(0.125), T(0.25)
            rng = Fixtures.snapshot(state.native.plant.rng)
            allocation = Adapter._quote_growth_allocation(state, demands, reserve, supply, loss)
            @test all(row -> iszero(row.increment_gDM) && iszero(row.carbon_gC), allocation.rows)
            result = settle(state, allocation)
            @test iszero(result.remaining_carbon_gC)
            @test iszero(result.spent_carbon_gC)
            @test result.paid_carbon_loss_gC === loss
            @test all(iszero, state.organ_growth.structural_mass_gDM)
            @test Fixtures.snapshot(state.native.plant.rng) == rng
            @test_throws ArgumentError settle(state, allocation) # duplicate revision

            # New supply now permits construction; the old loss is not paid twice.
            Native.refresh_potential!(state.organ_growth, state.native)
            status.growth_demands = empty_demands(state,T)
            PlantSimEngine.run!(demand_model, status, nothing, nothing, nothing)
            more_supply = supply + total_demand
            quote2 = Adapter._quote_growth_allocation(state, status.growth_demands,
                reserve, more_supply, loss)
            @test any(row -> row.increment_gDM > 0, quote2.rows)
            result2 = Adapter.realize_growth!(state, quote2, Adapter._IsometricDimensionLaw())
            @test result2.spent_carbon_gC > 0
            @test result2.paid_carbon_loss_gC === loss
            @test result2.remaining_carbon_gC >= 0
            @test reserve + more_supply ≈ result2.remaining_carbon_gC +
                result2.spent_carbon_gC + result2.paid_carbon_loss_gC
            @test Fixtures.snapshot(state.native.plant.rng) == rng
        end
    end
end

function run_checks()
    check_signed_exchange_settlement()
    check_loss_priority_and_tampering()
end

end
