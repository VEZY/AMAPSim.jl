module NativeCoupledModesChecks

using Test
using AMAPSim
using PlantSimEngine

include(joinpath(@__DIR__, "native_pse_checks.jl"))
const Fixtures = NativePSEChecks
const Native = Fixtures.Native
const Adapter = Fixtures.Adapter
const BRANCH46 = Fixtures.BRANCH46
const MERISIER = Fixtures.MERISIER
const RAUH = joinpath(@__DIR__, "fixtures", "native_originals", "mod_Rauh.fpa")

PlantSimEngine.@process "coupled_development_control" verbose=false
PlantSimEngine.@process "coupled_management_schedule" verbose=false
PlantSimEngine.@process "coupled_realized_length_probe" verbose=false
PlantSimEngine.@process "coupled_selective_axis_control" verbose=false
PlantSimEngine.@process "coupled_potential_mass_probe" verbose=false
PlantSimEngine.@process "coupled_axis_time_probe" verbose=false

"""A deterministic test producer; the rates are illustrative, not calibrated."""
struct DevelopmentControl{R,A} <: AbstractCoupled_Development_ControlModel
    rates::R
    overrides::A
end
DevelopmentControl(; rates=(1.0,), overrides=(Dict{Int,Float64}(),)) =
    DevelopmentControl(rates, overrides)
PlantSimEngine.inputs_(::DevelopmentControl) = NamedTuple()
PlantSimEngine.outputs_(::DevelopmentControl) = (
    development_rate=1.0,
    axis_development_rates=Dict{Int,Float64}(),
    control_calls=0,
)
PlantSimEngine.variable_contracts_(::DevelopmentControl) = (
    development_rate=Adapter.DEVELOPMENT_RATE_CONTRACT,
    axis_development_rates=Adapter.AXIS_DEVELOPMENT_RATES_CONTRACT,
)
function PlantSimEngine.run!(model::DevelopmentControl, status, environment,
    constants, context)
    status.control_calls += 1
    index = status.control_calls
    status.development_rate = model.rates[min(index, length(model.rates))]
    status.axis_development_rates = copy(model.overrides[min(index, length(model.overrides))])
    return nothing
end

struct SelectiveAxisControl <: AbstractCoupled_Selective_Axis_ControlModel end
PlantSimEngine.inputs_(::SelectiveAxisControl) =
    (_native_pse_state=Required(Adapter.NativePSEState),)
PlantSimEngine.outputs_(::SelectiveAxisControl) = (
    development_rate=1.0, axis_development_rates=Dict{Int,Float64}(),
    selective_calls=0, selected_axis=0)
PlantSimEngine.variable_contracts_(::SelectiveAxisControl) = (
    development_rate=Adapter.DEVELOPMENT_RATE_CONTRACT,
    axis_development_rates=Adapter.AXIS_DEVELOPMENT_RATES_CONTRACT)
function PlantSimEngine.run!(::SelectiveAxisControl, status, environment, constants, context)
    status.selective_calls += 1
    status.development_rate = 1.0
    if status.selective_calls == 2
        status.selected_axis = min(2, length(status._native_pse_state.native.plant.axes))
        status.axis_development_rates = Dict(status.selected_axis=>0.0)
    else
        status.axis_development_rates = Dict{Int,Float64}()
    end
    return nothing
end

function control_spec(; name=:development_control, on=Many(scale=:Plant), kwargs...)
    return ModelSpec(DevelopmentControl(; kwargs...); name, on)
end

struct ManagementSchedule{S} <: AbstractCoupled_Management_ScheduleModel
    cuts::S
end
PlantSimEngine.inputs_(::ManagementSchedule) = NamedTuple()
PlantSimEngine.outputs_(::ManagementSchedule) = (management_cuts=Int[], management_calls=0)
PlantSimEngine.variable_contracts_(::ManagementSchedule) =
    (management_cuts=Adapter.MANAGEMENT_CUTS_CONTRACT,)
function PlantSimEngine.run!(model::ManagementSchedule, status, environment, constants, context)
    status.management_calls += 1
    status.management_cuts = copy(model.cuts[min(status.management_calls, length(model.cuts))])
    return nothing
end

struct RealizedLengthProbe <: AbstractCoupled_Realized_Length_ProbeModel end
PlantSimEngine.inputs_(::RealizedLengthProbe) = (length=Required(Real),)
PlantSimEngine.outputs_(::RealizedLengthProbe) = (realized_length_seen=0.0,)
function PlantSimEngine.run!(::RealizedLengthProbe, status, environment, constants, context)
    status.realized_length_seen = status.length
    return nothing
end

struct PotentialMassProbe <: AbstractCoupled_Potential_Mass_ProbeModel end
PlantSimEngine.inputs_(::PotentialMassProbe) = (
    potential_length=Required(Real), potential_diameter_top=Required(Real),
    potential_diameter_bottom=Required(Real), length=Required(Real),
    structural_mass_gDM=Required(Real))
PlantSimEngine.outputs_(::PotentialMassProbe) = (
    seen_potential_length=0.0, seen_potential_top=0.0, seen_potential_bottom=0.0,
    seen_actual_length=0.0, seen_structural_mass=0.0)
PlantSimEngine.variable_contracts_(::PotentialMassProbe) =
    (structural_mass_gDM=Adapter.STRUCTURAL_MASS_CONTRACT,)
function PlantSimEngine.run!(::PotentialMassProbe, status, environment, constants, context)
    status.seen_potential_length = status.potential_length
    status.seen_potential_top = status.potential_diameter_top
    status.seen_potential_bottom = status.potential_diameter_bottom
    status.seen_actual_length = status.length
    status.seen_structural_mass = status.structural_mass_gDM
    return nothing
end

struct AxisTimeProbe <: AbstractCoupled_Axis_Time_ProbeModel end
PlantSimEngine.inputs_(::AxisTimeProbe) = (development_time=Required(Real),)
PlantSimEngine.outputs_(::AxisTimeProbe) = (seen_development_time=0.0,)
PlantSimEngine.variable_contracts_(::AxisTimeProbe) =
    (development_time=Adapter.AXIS_DEVELOPMENT_TIME_CONTRACT,)
function PlantSimEngine.run!(::AxisTimeProbe, status, environment, constants, context)
    status.seen_development_time = status.development_time
    return nothing
end

"""A separately defined PSE model verifies that scenario assembly is not type-locked."""
struct DelegatedDemand{M} <: PlantSimEngine.Examples.AbstractCarbon_DemandModel
    kernel::M
end
PlantSimEngine.inputs_(model::DelegatedDemand) = PlantSimEngine.inputs_(model.kernel)
PlantSimEngine.outputs_(model::DelegatedDemand) = PlantSimEngine.outputs_(model.kernel)
PlantSimEngine.variable_contracts_(model::DelegatedDemand) =
    PlantSimEngine.variable_contracts_(model.kernel)
function PlantSimEngine.run!(model::DelegatedDemand, status, environment, constants, context)
    PlantSimEngine.run!(model.kernel, status, environment, constants, context)
    return nothing
end

"""Illustrative length-only expansion, independently selected through PSE."""
struct AxialExpansion{T<:AbstractFloat} <: PlantSimEngine.Examples.AbstractGrowthModel end
AxialExpansion(::Type{T}=Float64) where {T} = AxialExpansion{T}()
PlantSimEngine.inputs_(::AxialExpansion{T}) where {T} =
    PlantSimEngine.inputs_(Adapter.IsometricExpansion(T))
PlantSimEngine.outputs_(::AxialExpansion{T}) where {T} =
    PlantSimEngine.outputs_(Adapter.IsometricExpansion(T))
PlantSimEngine.variable_contracts_(::AxialExpansion{T}) where {T} =
    PlantSimEngine.variable_contracts_(Adapter.IsometricExpansion(T))
function axial_dimensions(demand, mass, previous)
    target = demand.target_dimensions
    return Native.OrganDimensions(target.length * mass / demand.target_mass_gDM,
        target.diameter_top, target.diameter_bottom)
end
function PlantSimEngine.run!(::AxialExpansion, status, environment, constants, context)
    summary = Adapter.realize_growth!(status._native_pse_state,
        status.growth_allocation, axial_dimensions)
    for (name, value) in pairs(summary)
        setproperty!(status, name, value)
    end
    status.actual_geometry_revision += 1
    return nothing
end

function build(input=BRANCH46; id=:p1, seed=1, duration=0.25,
    applications=(), environment=nothing, product_symbols=NamedTuple(), kwargs...)
    plant = Adapter.NativePlant(id, input; seed, development_increment=99.0,
        product_symbols, status=(development_rate=1.0,))
    env = environment === nothing ? (duration=duration, duration_seconds=duration,) : environment
    return Adapter.scenario((plant,); mode=:coupled, applications,
        environment=env, kwargs...)
end

function check_reference_and_identity()
    @testset "Coupled identity advancement preserves the reference botanical engine" begin
        for (input, horizon) in ((BRANCH46, 1.0), (MERISIER, 2.0), (RAUH, 2.0))
            model = build(input; duration=horizon / 4,
                applications=(control_spec(),))
            direct = Native.NativeModel(input; seed=1)
            simulation = nothing
            for step in 1:4
                simulation = step == 1 ? run!(model; steps=1, outputs=:none) :
                    (step!(simulation); simulation)
                Native.advance_to!(direct, horizon * step / 4)
                native = Adapter.native_state(model, :p1).native
                @test isequal(Fixtures.native_snapshot(native),
                    Fixtures.native_snapshot(direct))
                @test model_status(model, :p1).control_calls == step
                @test isempty(model_objects(model; scale=:Axis))
                @test isempty(model_objects(model; scale=:Internode))
                @test isempty(model_objects(model; scale=:Leaf))
            end
        end
    end
end

function check_plant_clock_producer()
    @testset "A declared PSE control model drives the native developmental horizon" begin
        rates = (0.5, 1.5, 0.0, 2.0)
        duration = 0.25
        model = build(; duration, applications=(control_spec(; rates),))
        direct = Native.NativeModel(BRANCH46; seed=1)
        simulation = nothing
        horizon = 0.0
        for (step, rate) in pairs(rates)
            simulation = step == 1 ? run!(model; steps=1, outputs=:none) :
                (step!(simulation); simulation)
            horizon += rate * duration
            Native.advance_to!(direct, horizon)
            state = Adapter.native_state(model, :p1)
            @test state.native.plant.time == horizon
            @test model_status(model, :p1).development_rate == rate
            @test model_status(model, :p1).control_calls == step
            @test isequal(Fixtures.native_snapshot(state.native),
                Fixtures.native_snapshot(direct))
        end
    end
end

function check_local_override_fallback()
    @testset "Sparse local rate replaces the default and retains accumulated delay" begin
        duration = 0.25
        model = build(; duration, applications=(control_spec(
            rates=(1.0,), overrides=(Dict(1=>0.0), Dict{Int,Float64}(),
                Dict{Int,Float64}())),))
        simulation = run!(model; steps=1, outputs=:none)
        state = Adapter.native_state(model, :p1)
        @test state.development.physical_time == duration
        @test Native.axis_development(state.development, 1) == 0.0
        @test isempty(state.native.plant.organs)
        before_rng = Fixtures.snapshot(state.native.plant.rng)
        step!(simulation)
        @test state.development.physical_time == 2duration
        @test Native.axis_development(state.development, 1) == duration
        @test model_status(model, :p1).axis_development_rates == Dict{Int,Float64}()
        # Removing an override changes future speed, not the accumulated phase.
        @test Native.axis_development(state.development, 1) < state.development.physical_time
        step!(simulation)
        @test Native.axis_development(state.development, 1) == 2duration
        @test state.development.physical_time == 3duration
        @test !isempty(state.native.plant.organs)
        # This authored branching case is deterministic: growth itself does
        # not require a draw, and resuming must not invent one.
        @test Fixtures.snapshot(state.native.plant.rng) == before_rng
    end
end

function growth_models(::Type{T}=Float64; reserve=1.0e6, density=0.5,
    cost=0.5, scale=0.01) where {T}
    return (
        demand=Adapter.FrustumGrowthDemand(; density_gDM_per_cm3=T(density),
            construction_cost_gC_per_gDM=T(cost), cm_per_native_unit=T(scale)),
        allocation=Adapter.SequentialGrowthAllocation(; initial_reserve_gC=T(reserve)),
        expansion=Adapter.IsometricExpansion(T),
    )
end

function growth_balance(model; initial=0.0, id=:p1)
    status = model_status(model, id)
    state = Adapter.native_state(model, id)
    growth = state.organ_growth
    @test initial + status.credited_carbon_supply_gC ≈
        status.remaining_carbon_gC + status.spent_carbon_gC
    @test status.remaining_carbon_gC >= 0
    @test status.living_dry_mass_gDM ≈ sum(growth.structural_mass_gDM)
    @test status.removed_dry_mass_gDM == growth.removed_dry_mass_gDM
    @test all(>=(0), growth.structural_mass_gDM)
    @test all(id -> growth.active[id] || iszero(growth.structural_mass_gDM[id]),
        eachindex(growth.active))
    return nothing
end

function check_growth_pipeline()
    @testset "PSE demand, allocation and expansion own realized native geometry" begin
        for T in (Float32, Float64)
            models = growth_models(T; reserve=0.0, scale=1.0)
            supplies = T[0, 0.001, 0.001, 1.0e4]
            model = build(; duration=0.25, growth_models=models,
                environment=[(duration=0.25, duration_seconds=0.25, cumulative_carbon_supply_gC=s)
                    for s in supplies])
            simulation = nothing
            spent = zero(T)
            for (step, supply) in pairs(supplies)
                simulation = step == 1 ? run!(model; steps=1, outputs=:none) :
                    (step!(simulation); simulation)
                status = model_status(model, :p1)
                state = Adapter.native_state(model, :p1)
                growth = state.organ_growth
                @test status.credited_carbon_supply_gC === supply
                @test status.spent_carbon_gC >= spent
                @test status.actual_geometry_revision == step
                @test status.native_geometry_revision == step
                @test growth.committed_revision == growth.revision
                @test !growth.failed
                @test state.growth_control === nothing
                @test all(id -> !growth.active[id] ||
                    state.native.plant.organs[id].length == growth.realized[id].length,
                    eachindex(growth.active))
                @test isempty(model_objects(model; scale=:Leaf))
                @test isempty(model_objects(model; scale=:Internode))
                @test isempty(model_objects(model; scale=:Axis))
                growth_balance(model)
                spent = status.spent_carbon_gC
            end
            state = Adapter.native_state(model, :p1)
            @test !isempty(state.organ_growth.potential)
            @test any(>(zero(T)), state.organ_growth.structural_mass_gDM)
            @test all(row -> row.organ_id in eachindex(state.native.plant.organs),
                model_status(model, :p1).growth_demands.rows)
        end
    end
end

function botanical_snapshot(native)
    snapshot = Fixtures.native_snapshot(native)
    return merge(snapshot, (organs=[(site=o.site, axis=o.axis,
        rank=o.rank, active=o.active) for o in native.plant.organs],))
end

function check_original_growth_prefixes()
    @testset "Original Rauh and Merisier separate botanical potential from actual growth" begin
        for (input, horizon) in ((MERISIER, 1.5), (RAUH, 2.0)), reserve in (0.0, 32.0)
            models = growth_models(; reserve)
            model = build(input; duration=horizon/3, growth_models=models,
                environment=(duration=horizon/3, duration_seconds=horizon/3, cumulative_carbon_supply_gC=0.0,))
            direct = Native.NativeModel(input; seed=1)
            simulation = nothing
            for step in 1:3
                simulation = step == 1 ? run!(model; steps=1, outputs=:none) :
                    (step!(simulation); simulation)
                Native.advance_to!(direct, horizon*step/3)
                state = Adapter.native_state(model, :p1)
                growth = state.organ_growth
                @test isequal(botanical_snapshot(state.native), botanical_snapshot(direct))
                for (id, organ) in enumerate(direct.plant.organs)
                    organ.active || continue
                    @test growth.potential[id] == Native.OrganDimensions(organ.length,
                        organ.diameter_top, organ.diameter_bottom)
                end
                if iszero(reserve)
                    @test all(iszero, growth.structural_mass_gDM)
                    @test all(o -> !o.active ||
                        o.length == o.diameter_top == o.diameter_bottom == 0,
                        state.native.plant.organs)
                else
                    @test model_status(model, :p1).spent_carbon_gC > 0 ||
                        isempty(state.native.plant.organs)
                end
                growth_balance(model; initial=reserve)
                @test isempty(model_objects(model; scale=:Internode))
                @test isempty(model_objects(model; scale=:Leaf))
            end
        end
    end
end

function check_original_local_stress()
    @testset "Local axis stress on original FPA plants preserves progress and finite geometry" begin
        for input in (MERISIER, RAUH)
            model = build(input; duration=0.5, growth_models=growth_models(; reserve=32.0),
                applications=(ModelSpec(SelectiveAxisControl(); name=:local_stress,
                    on=Many(scale=:Plant)),),
                environment=[(duration=duration, duration_seconds=duration, cumulative_carbon_supply_gC=0.0)
                    for duration in (1.0, 1.0, 1.0)])
            simulation = run!(model; steps=1, outputs=:none)
            state = Adapter.native_state(model, :p1)
            selected = min(2, length(state.native.plant.axes))
            attained = Native.axis_development(state.development, selected)
            step!(simulation)
            @test model_status(model, :p1).selected_axis == selected
            @test Native.axis_development(state.development, selected) == attained
            @test state.development.default_development == 2.0
            @test state.development.physical_time == 2.0
            @test !state.development.failed && !state.organ_growth.failed
            @test all(o -> all(isfinite, (o.length, o.diameter_top, o.diameter_bottom,
                o.base..., o.tip...)), state.native.plant.organs)
            growth_balance(model; initial=32.0)
            step!(simulation)
            @test Native.axis_development(state.development, selected) == attained+1.0
            @test isempty(state.development.overrides)
            @test state.development.default_development == 3.0
            @test !state.development.failed && !state.organ_growth.failed
            @test all(o -> all(isfinite, (o.length, o.diameter_top, o.diameter_bottom,
                o.base..., o.tip...)), state.native.plant.organs)
            growth_balance(model; initial=32.0)
        end
    end
end

function check_no_growth_double_debit()
    @testset "Repeated potential target and cumulative supply do not spend twice" begin
        models = growth_models(; reserve=1.0e6)
        model = build(; duration=0.5, growth_models=models,
            applications=(control_spec(; rates=(1.0, 0.0, 0.0)),),
            environment=(duration=0.5, duration_seconds=0.5, cumulative_carbon_supply_gC=0.125,))
        simulation = run!(model; steps=1, outputs=:none)
        status = model_status(model, :p1)
        state = Adapter.native_state(model, :p1)
        mass = copy(state.organ_growth.structural_mass_gDM)
        realized = copy(state.organ_growth.realized)
        spent, remaining = status.spent_carbon_gC, status.remaining_carbon_gC
        rng = Fixtures.snapshot(state.native.plant.rng)
        @test spent > 0
        for _ in 1:2
            step!(simulation)
            @test status.spent_carbon_gC == spent
            @test status.remaining_carbon_gC == remaining
            @test status.credited_carbon_supply_gC == 0.125
            @test state.organ_growth.structural_mass_gDM == mass
            @test state.organ_growth.realized == realized
            @test Fixtures.snapshot(state.native.plant.rng) == rng
            growth_balance(model; initial=1.0e6)
        end
    end
end

function check_management_cut_lifecycle()
    @testset "Management removes native axes, biomass and projected objects once" begin
        models = growth_models(; reserve=1.0e6)
        probe = ModelSpec(RealizedLengthProbe(); name=:actual_length,
            on=Many(scale=:Internode))
        model = build(; duration=0.5, growth_models=models, applications=(probe,),
            environment=(duration=0.5, duration_seconds=0.5, cumulative_carbon_supply_gC=0.0,))
        simulation = run!(model; steps=1, outputs=:none)
        state = Adapter.native_state(model, :p1)
        status = model_status(model, :p1)
        @test length(state.native.plant.axes) >= 2
        @test !isempty(model_objects(model; scale=:Internode))
        for object in model_objects(model; scale=:Internode)
            id = Int(object.id.value[3])
            @test object.status.realized_length_seen == state.native.plant.organs[id].length
        end
        removed_ids = copy(state.native.plant.axes[2].organ_ids)
        @test !isempty(removed_ids)
        expected_removed_mass = sum(state.organ_growth.structural_mass_gDM[id]
            for id in removed_ids)
        mass_before = sum(state.organ_growth.structural_mass_gDM)
        spent = state.organ_growth.spent_carbon_gC
        result = Adapter.cut_axis!(model, :p1, 2)
        @test result.removed
        @test !state.native.plant.axes[2].active
        @test all(!state.native.plant.organs[id].active for id in removed_ids)
        @test state.organ_growth.removed_dry_mass_gDM ≈ expected_removed_mass
        @test sum(state.organ_growth.structural_mass_gDM) ≈ mass_before-expected_removed_mass
        @test state.organ_growth.spent_carbon_gC == spent
        @test all(Adapter.native_object_id(:p1, :Internode, id) ∉
            Set(object.id for object in model_objects(model; scale=:Internode))
            for id in removed_ids)
        @test !Adapter.cut_axis!(model, :p1, 2).removed
        @test state.organ_growth.removed_dry_mass_gDM ≈ expected_removed_mass
        step!(simulation)
        @test !state.native.plant.axes[2].active
        @test all(!state.native.plant.organs[id].active for id in removed_ids)
        @test all(iszero(state.organ_growth.structural_mass_gDM[id]) for id in removed_ids)
        @test all(row -> row.organ_id ∉ removed_ids, model_status(model, :p1).growth_demands.rows)
        growth_balance(model; initial=1.0e6)
        @test model_status(model, :p1).spent_carbon_gC >= spent
        @test model_status(model, :p1).removed_dry_mass_gDM ≈ expected_removed_mass
        @test isempty(model_objects(model; scale=:Leaf))
    end
end

function check_scheduled_management_and_independent_plants()
    @testset "PSE management commands and developmental rates remain plant-local" begin
        first_id, second_id = 1, Symbol("1")
        plants = (
            Adapter.NativePlant(first_id, BRANCH46; seed=1),
            Adapter.NativePlant(second_id, BRANCH46; seed=1),
        )
        first = Many(scale=:Plant, id=ObjectId(first_id))
        second = Many(scale=:Plant, id=ObjectId(second_id))
        model = Adapter.scenario(plants; mode=:coupled,
            growth_models=growth_models(; reserve=1.0),
            applications=(
                control_spec(; name=:first_control, on=first, rates=(1.0, 0.0, 0.0)),
                control_spec(; name=:second_control, on=second, rates=(1.0, 1.0, 1.0)),
                ModelSpec(ManagementSchedule((Int[], [1], [1]));
                    name=:first_cut, on=first),
            ), environment=(duration=0.5, duration_seconds=0.5, cumulative_carbon_supply_gC=0.0,))
        simulation = run!(model; steps=1, outputs=:none)
        a, b = Adapter.native_state(model, first_id), Adapter.native_state(model, second_id)
        @test a.development !== b.development
        @test a.organ_growth !== b.organ_growth
        @test isequal(Fixtures.native_snapshot(a.native), Fixtures.native_snapshot(b.native))
        @test model_status(model, first_id).spent_carbon_gC ==
            model_status(model, second_id).spent_carbon_gC
        first_spent = model_status(model, first_id).spent_carbon_gC
        first_mass = sum(a.organ_growth.structural_mass_gDM)
        step!(simulation)
        @test !a.native.plant.axes[1].active
        @test b.native.plant.axes[1].active
        @test all(!organ.active for organ in a.native.plant.organs)
        @test sum(a.organ_growth.structural_mass_gDM) == 0
        @test a.organ_growth.removed_dry_mass_gDM ≈ first_mass
        @test model_status(model, first_id).spent_carbon_gC == first_spent
        @test model_status(model, second_id).spent_carbon_gC >= first_spent
        growth_balance(model; initial=1.0, id=first_id)
        growth_balance(model; initial=1.0, id=second_id)
        step!(simulation)
        @test a.organ_growth.removed_dry_mass_gDM ≈ first_mass
        @test model_status(model, first_id).spent_carbon_gC == first_spent
        @test all(!axis.active for axis in a.native.plant.axes)
        @test b.development.physical_time == 1.5
        @test isempty(model_objects(model; scale=:Leaf))
        @test isempty(model_objects(model; scale=:Internode))
    end
end

function check_model_substitution()
    @testset "A compatible independently declared PSE demand model can be substituted" begin
        models = growth_models(; reserve=1.0)
        ordinary = build(; duration=0.5, growth_models=models,
            environment=(duration=0.5, duration_seconds=0.5, cumulative_carbon_supply_gC=0.0,))
        alternative = build(; duration=0.5,
            growth_models=merge(models, (demand=DelegatedDemand(models.demand),)),
            growth_numeric_type=Float64,
            environment=(duration=0.5, duration_seconds=0.5, cumulative_carbon_supply_gC=0.0,))
        a_sim, b_sim = run!(ordinary; steps=1, outputs=:none),
            run!(alternative; steps=1, outputs=:none)
        for step in 1:2
            if step > 1
                step!(a_sim); step!(b_sim)
            end
            a, b = Adapter.native_state(ordinary, :p1), Adapter.native_state(alternative, :p1)
            @test isequal(Fixtures.native_snapshot(a.native), Fixtures.native_snapshot(b.native))
            @test a.organ_growth.structural_mass_gDM == b.organ_growth.structural_mass_gDM
            @test a.organ_growth.realized == b.organ_growth.realized
            for field in (:remaining_carbon_gC, :spent_carbon_gC,
                :credited_carbon_supply_gC, :living_dry_mass_gDM, :removed_dry_mass_gDM)
                @test getproperty(model_status(ordinary, :p1), field) ==
                    getproperty(model_status(alternative, :p1), field)
            end
            growth_balance(alternative; initial=1.0)
        end
    end
end

function check_alternative_expansion()
    @testset "Replaceable PSE expansion laws share conservative settlement" begin
        models = growth_models(; reserve=1.0e-8, scale=1.0)
        isotropic = build(; duration=0.5, growth_models=models,
            environment=(duration=0.5, duration_seconds=0.5, cumulative_carbon_supply_gC=0.0,))
        axial = build(; duration=0.5,
            growth_models=merge(models, (expansion=AxialExpansion(),)),
            environment=(duration=0.5, duration_seconds=0.5, cumulative_carbon_supply_gC=0.0,))
        run!(isotropic; steps=1, outputs=:none)
        run!(axial; steps=1, outputs=:none)
        a, b = Adapter.native_state(isotropic, :p1), Adapter.native_state(axial, :p1)
        @test a.organ_growth.structural_mass_gDM == b.organ_growth.structural_mass_gDM
        @test a.organ_growth.spent_carbon_gC == b.organ_growth.spent_carbon_gC
        @test a.organ_growth.realized != b.organ_growth.realized
        @test a.organ_growth.potential == b.organ_growth.potential
        @test Fixtures.snapshot(a.native.plant.rng) == Fixtures.snapshot(b.native.plant.rng)
        @test a.native.plant.trace == b.native.plant.trace
        @test a.native.plant.events == b.native.plant.events
        for state in (a, b)
            for id in eachindex(state.organ_growth.active)
                state.organ_growth.active[id] || continue
                mass = state.organ_growth.structural_mass_gDM[id]
                represented = Adapter.potential_frustum_volume(models.demand,
                    state.organ_growth.realized[id]) * models.demand.density_gDM_per_cm3
                @test isapprox(represented, mass; rtol=2e-6, atol=0.0)
            end
        end
        growth_balance(isotropic; initial=1.0e-8)
        growth_balance(axial; initial=1.0e-8)
        @test isempty(model_objects(axial; scale=:Internode))
        @test isempty(model_objects(axial; scale=:Leaf))
    end
end

function check_mode_contracts()
    @testset "Reference and coupled-mode contracts reject inconsistent declarations" begin
        plant = Adapter.NativePlant(:p1, BRANCH46)
        @test_throws ArgumentError Adapter.scenario((plant,); mode=:unknown)
        @test_throws ArgumentError Adapter.scenario((plant,); mode=:reference,
            growth_models=growth_models())
        @test_throws ArgumentError Adapter.scenario((plant,); mode=:coupled,
            carbon_policy=Adapter.FixedCarbonPolicy(
                organs=(Internode=(potential_dry_mass_g=0.25,
                    construction_cost_gC_per_gDM=0.5),), initial_reserve_gC=0.0))
        @test_throws ArgumentError Adapter.scenario((plant,); mode=:coupled,
            growth_models=growth_models(), geometry=false)
        @test_throws ArgumentError Adapter.scenario((plant,); mode=:coupled,
            pruning_clock=:physical)
        reference = Adapter.scenario((plant,))
        @test_throws ArgumentError Adapter.cut_axis!(reference, :p1, 1)

        model = build(; duration=0.25,
            applications=(control_spec(; overrides=(Dict(2=>0.0),)),))
        before = Fixtures.native_snapshot(Adapter.native_state(model, :p1).native)
        exception = try
            run!(model; steps=1, outputs=:none)
            nothing
        catch error
            error
        end
        @test exception !== nothing
        @test isequal(Fixtures.native_snapshot(Adapter.native_state(model, :p1).native), before)
        @test Adapter.native_state(model, :p1).development.physical_time == 0.0
    end
end

function check_declared_coupled_properties()
    @testset "Declared PSE consumers receive current potential, mass and local axis time" begin
        for T in (Float32, Float64)
            models = growth_models(T; reserve=1.0e-8, scale=1.0)
            model = build(; duration=0.5, growth_models=models,
                applications=(
                    ModelSpec(SelectiveAxisControl(); name=:local_stress, on=Many(scale=:Plant)),
                    ModelSpec(PotentialMassProbe(); name=:organ_reader, on=Many(scale=:Internode)),
                    ModelSpec(AxisTimeProbe(); name=:axis_reader, on=Many(scale=:Axis)),
                ), environment=(duration=0.5, duration_seconds=0.5, cumulative_carbon_supply_gC=zero(T),))
            simulation = nothing
            previous = Dict{ObjectId,Any}()
            for step in 1:3
                simulation = step == 1 ? run!(model; steps=1, outputs=:none) :
                    (step!(simulation); simulation)
                state = Adapter.native_state(model, :p1)
                @test !isempty(model_objects(model; scale=:Internode))
                for object in model_objects(model; scale=:Internode)
                    id = Int(object.id.value[3])
                    status = object.status
                    @test status.seen_potential_length == state.organ_growth.potential[id].length
                    @test status.seen_potential_top == state.organ_growth.potential[id].diameter_top
                    @test status.seen_potential_bottom == state.organ_growth.potential[id].diameter_bottom
                    @test status.seen_actual_length == state.organ_growth.realized[id].length
                    @test status.seen_structural_mass == state.organ_growth.structural_mass_gDM[id]
                    @test status.structural_mass_gDM isa T
                    haskey(previous, object.id) && @test status === previous[object.id]
                    previous[object.id] = status
                end
                for object in model_objects(model; scale=:Axis)
                    id = Int(object.id.value[3])
                    @test object.status.seen_development_time ==
                        Native.axis_development(state.development, id)
                end
                @test isempty(model_objects(model; scale=:Leaf))
                @test isempty(model_objects(model; scale=:GrowthUnit))
                growth_balance(model; initial=T(1.0e-8))
            end
        end
        @test :potential_length ∉ Adapter.native_properties(:Internode)
        @test :structural_mass_gDM ∉ Adapter.native_properties(:Internode; coupled=true)
        @test :structural_mass_gDM ∈ Adapter.native_properties(:Internode;
            coupled=true, growth=true)
        @test :development_time ∈ Adapter.native_properties(:Axis; coupled=true)
    end
end

function check_physical_timeline_agreement()
    @testset "PSE scheduling and native physical development use the same duration" begin
        # The public coupled adapter fills PSE's timeline duration from the
        # explicit seconds input; it cannot silently retain PSE's one-second
        # fallback for a different physical exchange interval.
        environment = NamedTuple{(:duration_seconds,)}((0.25,))
        model = build(; environment)
        compiled = Advanced.refresh_bindings!(model)
        schedule = Diagnostics.explain_schedule(compiled)
        @test all(row -> row.dt_seconds == 0.25, schedule)
        run!(model; steps=3, outputs=:none)
        @test Adapter.native_state(model, :p1).development.physical_time == 0.75
        @test model_status(model, :p1).physical_time_seconds == 0.75
        plant = Adapter.NativePlant(:p1, BRANCH46)
        @test_throws ArgumentError Adapter.scenario((plant,); mode=:coupled,
            environment=(duration=1.0, duration_seconds=0.25))
    end
end

function run_checks()
    @testset "Native standalone and PSE-controlled structural-functional modes" begin
        check_reference_and_identity()
        check_plant_clock_producer()
        check_local_override_fallback()
        check_growth_pipeline()
        check_original_growth_prefixes()
        check_original_local_stress()
        check_no_growth_double_debit()
        check_management_cut_lifecycle()
        check_scheduled_management_and_independent_plants()
        check_model_substitution()
        check_alternative_expansion()
        check_mode_contracts()
        check_declared_coupled_properties()
        check_physical_timeline_agreement()
    end
end

end # module NativeCoupledModesChecks
