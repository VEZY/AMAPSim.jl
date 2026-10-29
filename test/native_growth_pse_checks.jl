module NativeGrowthPSEChecks

using Test
using AMAPSim
using PlantSimEngine

include(joinpath(@__DIR__, "native_pse_checks.jl"))
include(joinpath(pkgdir(AMAPSim), "examples", "growth_demand", "models.jl"))
const Fixtures = NativePSEChecks
const Native = Fixtures.Native
const Adapter = Fixtures.Adapter
const G = GrowthDemandModels
const UNBRANCHED = joinpath(@__DIR__, "fixtures", "reference",
    "synthetic_unbranched_stage1", "input", "synthetic.fpa")
const ORGANS = (
    Internode=(potential_dry_mass_g=0.5, construction_cost_gC_per_gDM=0.5),
    Leaf=(potential_dry_mass_g=0.25, construction_cost_gC_per_gDM=0.5),
)
const BEFORE_GROWTH = (demand=One(within=Self(), application=:demand),)

function demand_spec(; organs=ORGANS)
    return ModelSpec(G.MassConstructionDemand(; organs); name=:demand,
        on=Many(scale=:Plant), inputs=(growth_intents=One(within=Self(),
            application=:native_architecture, var=:growth_intents),))
end

function allocation_spec(reserve; name=:allocation, on=Many(scale=:Plant))
    return ModelSpec(G.CarbonReserveAllocation(initial_reserve_gC=reserve);
        name, on, inputs=(
            growth_intents=One(within=Self(), application=:native_architecture,
                var=:growth_intents),
            realized_growth_intents=One(within=Self(), application=:native_architecture,
                var=:realized_growth_intents),
            demand_history=One(within=Self(), application=:demand, var=:demand_history),
        ))
end

function build(input=UNBRANCHED; id=:p1, seed=61, increment=0.5,
    reserve=nothing, organs=ORGANS, product_symbols=NamedTuple(),
    environment=(cumulative_carbon_supply_gC=0.0,), applications=(), kwargs...)
    plant = Adapter.NativePlant(id, input; seed, development_increment=increment,
        product_symbols)
    specs = reserve === nothing ? (demand_spec(; organs), applications...) :
        (demand_spec(; organs), allocation_spec(reserve), applications...)
    return Adapter.scenario((plant,); applications=specs, environment,
        before_growth_calls=BEFORE_GROWTH,
        growth_allocation_call=reserve === nothing ? nothing :
            One(within=Self(), application=:allocation), kwargs...)
end

function check_slots(model, id=:p1; allocation=true)
    status = model_status(model, id)
    state = Adapter.native_state(model, id)
    @test isempty(status.growth_intents)
    allocation && @test isempty(status.realized_growth_intents)
    @test state.growth_control !== nothing
    @test state.growth_runtime[] === nothing
    @test status.pending_growth_count == length(Native.pending_growth(state.growth_control))
    return nothing
end

function check_balance(model, initial; id=:p1)
    status = model_status(model, id)
    @test initial + status.credited_carbon_supply_gC ≈
        status.remaining_carbon_gC + status.spent_carbon_gC
    @test status.spent_carbon_gC == sum((row.allocated_gC
        for row in status.allocation_history); init=zero(initial))
    keys = getfield.(status.allocation_history, :intent_key)
    @test length(unique(keys)) == length(keys)
    @test status.remaining_carbon_gC >= 0
    @test all(row -> row.intent_key.plant_id == ObjectId(id), status.demand_history)
    @test all(row -> row.intent_key.plant_id == ObjectId(id), status.allocation_history)
    return nothing
end

function check_demand_only_and_abundant()
    @testset "Native PSE demand and abundant allocation preserve direct native botany" begin
        for reserve in (nothing, 32.0)
            for (input, seed, increment, steps) in (
                (Fixtures.BRANCH46, 1, 0.25, 4),
                (Fixtures.MERISIER, 17, 0.5, 3),
            )
                model = build(input; seed, increment, reserve)
                direct = Native.NativeModel(input; seed)
                compiled = Advanced.refresh_bindings!(model)
                schedule = Dict(row.application_id => row
                    for row in Diagnostics.explain_schedule(compiled))
                @test schedule[:demand].manual_call_only
                reserve === nothing || @test schedule[:allocation].manual_call_only
                simulation = nothing
                for step in 1:steps
                    simulation = step == 1 ? run!(model; steps=1, outputs=:none) :
                        (step!(simulation); simulation)
                    Native.advance_to!(direct, increment * step)
                    @test isequal(Fixtures.native_snapshot(Fixtures.native(model)),
                        Fixtures.native_snapshot(direct))
                    @test Native.observations(Fixtures.native(model)) == Native.observations(direct)
                    check_slots(model; allocation=reserve !== nothing)
                    status = model_status(model, :p1)
                    @test iszero(status.deferred_growth_count)
                    @test iszero(status.pending_growth_count)
                    @test length(status.demand_history) == length(direct.plant.organs)
                    @test isempty(model_objects(model; scale=:Internode))
                    @test isempty(model_objects(model; scale=:Leaf))
                    reserve === nothing || check_balance(model, reserve)
                end
                @test !isempty(model_status(model, :p1).demand_history)
            end
        end
    end
end

function check_credit_without_growth()
    @testset "Native PSE credits cumulative carbon even without a due organ" begin
        supplies = [0.125, 0.125, 0.25]
        model = build(; increment=0.125, reserve=0.25, environment=[
            (duration=1.0, cumulative_carbon_supply_gC=supply) for supply in supplies])
        before = Fixtures.native_snapshot(Fixtures.native(model))
        simulation = nothing
        for (step, supply) in pairs(supplies)
            simulation = step == 1 ? run!(model; steps=1, outputs=:none) :
                (step!(simulation); simulation)
            status = model_status(model, :p1)
            @test status.credited_carbon_supply_gC == supply
            @test status.remaining_carbon_gC == 0.25 + supply
            @test iszero(status.spent_carbon_gC)
            @test isempty(status.demand_history)
            @test isempty(status.allocation_history)
            @test isempty(status.organ_allocation_decisions)
            @test isempty(Fixtures.native(model).plant.organs)
            @test isempty(Fixtures.native(model).plant.trace)
            @test Fixtures.native(model).plant.events ==
                Native.NativeModel(UNBRANCHED; seed=61).plant.events
            @test Fixtures.native_snapshot(Fixtures.native(model)).rng == before.rng
            check_slots(model)
            check_balance(model, 0.25)
        end
    end
end

function check_deferred_credit_and_numeric_types()
    @testset "Native PSE retries one organ without duplicated demand or debit" begin
        for T in (Float32, Float64)
            organs = map(ORGANS) do config
                (potential_dry_mass_g=T(config.potential_dry_mass_g),
                    construction_cost_gC_per_gDM=T(config.construction_cost_gC_per_gDM))
            end
            supplies = T[0, 0, 0.25]
            # This historical synthetic fixture has unsupported bearer
            # deviation. Exercise allocation without bypassing geometry guards.
            model = build(; reserve=zero(T), organs, increment=0.5, geometry=false,
                environment=[(duration=1.0, cumulative_carbon_supply_gC=supply)
                    for supply in supplies])
            simulation = run!(model; steps=1, outputs=:none)
            status = model_status(model, :p1)
            state = Adapter.native_state(model, :p1)
            key = only(status.demand_history).intent_key
            first_intent = only(Native.pending_growth(state.growth_control))
            prepared_rng = Fixtures.snapshot(state.native.plant.rng)
            @test isempty(state.native.plant.organs)
            @test isempty(status.allocation_history)
            @test status.deferred_growth_count == 1
            @test status.pending_growth_count == 1
            check_slots(model)
            step!(simulation)
            @test only(status.demand_history).intent_key == key
            @test only(Native.pending_growth(state.growth_control)) == first_intent
            @test Fixtures.snapshot(state.native.plant.rng) == prepared_rng
            @test isempty(status.allocation_history)
            @test status.deferred_growth_count == 2
            @test iszero(status.spent_carbon_gC)
            check_slots(model)
            step!(simulation)
            @test count(row -> row.intent_key == key, status.demand_history) == 1
            @test count(row -> row.intent_key == key, status.allocation_history) == 1
            @test only(status.allocation_history).allocated_gC === T(0.25)
            @test status.spent_carbon_gC === T(0.25)
            @test status.remaining_carbon_gC === zero(T)
            @test status.credited_carbon_supply_gC === T(0.25)
            @test length(state.native.plant.organs) == 1
            @test only(state.native.plant.trace).time == first_intent.development_time
            @test status.pending_growth_count == 1 # Next organ has its own quote.
            @test status.deferred_growth_count == 3
            check_slots(model)
            check_balance(model, zero(T))
        end
    end
end

function check_leaf_intents_without_leaf_exposure()
    @testset "Native leaf roles receive organ funding without requesting PSE leaf objects" begin
        model = build(Fixtures.BRANCH46; seed=1, increment=1.0, reserve=32.0,
            product_symbols=Dict(1 => :Leaf))
        run!(model; steps=1, outputs=:none)
        status = model_status(model, :p1)
        native = Fixtures.native(model)
        direct = Native.simulate(Fixtures.BRANCH46, 1.0; seed=1)
        @test isequal(Fixtures.native_snapshot(native), Fixtures.native_snapshot(direct))
        @test length(native.plant.organs) == 46
        @test length(status.demand_history) == length(status.allocation_history) == 46
        @test Set(row.organ_symbol for row in status.demand_history) == Set((:Internode, :Leaf))
        for row in status.allocation_history
            @test row.allocated_gC == (row.organ_symbol === :Leaf ? 0.125 : 0.25)
        end
        @test isempty(model_objects(model; scale=:Leaf))
        @test isempty(model_objects(model; scale=:Internode))
        @test isempty(model_objects(model; scale=:Axis))
        @test isempty(model_objects(model; scale=:GrowthUnit))
        @test length(model_objects(model)) == 2
        check_slots(model)
        check_balance(model, 32.0)
    end
end

function check_independent_plant_reserves()
    @testset "Native PSE plant identities own independent organ keys and reserves" begin
        # Equal display spellings retain distinct raw ID types.
        first_id, second_id = 1, Symbol("1")
        plants = (
            Adapter.NativePlant(first_id, UNBRANCHED; seed=61, development_increment=0.5),
            Adapter.NativePlant(second_id, UNBRANCHED; seed=61, development_increment=0.5),
        )
        # One shared parameter model supplies separate runtime banks. Both
        # plants must fund an organ; a shared 0.25 pool would fund only one.
        model = Adapter.scenario(plants;
            applications=(demand_spec(), allocation_spec(0.25)),
            geometry=false, before_growth_calls=BEFORE_GROWTH,
            growth_allocation_call=One(within=Self(), application=:allocation),
            environment=[(duration=1.0, cumulative_carbon_supply_gC=supply)
                for supply in (0.0, 0.25)])
        simulation = run!(model; steps=1, outputs=:none)
        first_status = model_status(model, first_id)
        second_status = model_status(model, second_id)
        first_key = only(first_status.demand_history).intent_key
        second_key = only(second_status.demand_history).intent_key
        @test first_key != second_key
        @test first_key.plant_id.value isa Int
        @test second_key.plant_id.value isa Symbol
        @test first_key.bud_id == second_key.bud_id
        @test first_key.event_id == second_key.event_id
        @test first_status !== second_status
        @test first_status.allocation_history !== second_status.allocation_history
        @test first_status.demand_history !== second_status.demand_history
        @test length(first_status.allocation_history) == 1
        @test length(second_status.allocation_history) == 1
        @test length(Fixtures.native(model, first_id).plant.organs) == 1
        @test length(Fixtures.native(model, second_id).plant.organs) == 1
        @test Adapter.native_state(model, first_id).growth_control !==
            Adapter.native_state(model, second_id).growth_control
        check_slots(model, first_id)
        check_slots(model, second_id)
        check_balance(model, 0.25; id=first_id)
        check_balance(model, 0.25; id=second_id)
        step!(simulation)
        @test count(row -> row.intent_key == first_key, first_status.allocation_history) == 1
        @test count(row -> row.intent_key == second_key, second_status.allocation_history) == 1
        @test first_status.spent_carbon_gC == 0.5
        @test second_status.spent_carbon_gC == 0.5
        @test length(Fixtures.native(model, first_id).plant.organs) == 2
        @test length(Fixtures.native(model, second_id).plant.organs) == 2
        check_slots(model, first_id)
        check_slots(model, second_id)
        check_balance(model, 0.25; id=first_id)
        check_balance(model, 0.25; id=second_id)
    end
end

function check_preflight_before_credit()
    @testset "Native PSE rejects poisoned controls and overflowing horizons before credit" begin
        model = build(; reserve=0.25)
        run!(model; steps=0, outputs=:none)
        status = model_status(model, :p1)
        state = Adapter.native_state(model, :p1)
        control = state.growth_control
        architecture = only(spec for spec in model.applications
            if spec.name === :native_architecture).model
        ledger() = deepcopy((
            credited=status.credited_carbon_supply_gC,
            remaining=status.remaining_carbon_gC,
            spent=status.spent_carbon_gC,
            decisions=status.organ_allocation_decisions,
            demands=status.demand_history,
            allocations=status.allocation_history,
            revision=status.native_revision,
            pending=status.pending_growth_count,
            deferred=status.deferred_growth_count,
        ))
        before_ledger = ledger()
        before_native = Fixtures.native_snapshot(state.native)
        for field in (:failed, :running)
            setproperty!(control, field, true)
            try
                # No context is supplied: reaching any hard call would raise a
                # MethodError rather than the required preflight ArgumentError.
                @test_throws ArgumentError PlantSimEngine.run!(architecture,
                    status, nothing, nothing, nothing)
                @test isequal(ledger(), before_ledger)
                @test isequal(Fixtures.native_snapshot(state.native), before_native)
                @test state.growth_runtime[] === nothing
            finally
                setproperty!(control, field, false)
            end
        end
        saved_time = state.native.plant.time
        saved_increment = status.development_increment
        try
            state.native.plant.time = floatmax(Float64)
            status.development_increment = floatmax(Float64)
            overflow_native = Fixtures.native_snapshot(state.native)
            @test_throws ArgumentError PlantSimEngine.run!(architecture,
                status, nothing, nothing, nothing)
            @test isequal(ledger(), before_ledger)
            @test isequal(Fixtures.native_snapshot(state.native), overflow_native)
            @test state.growth_runtime[] === nothing
        finally
            state.native.plant.time = saved_time
            status.development_increment = saved_increment
        end
        @test isequal(Fixtures.native_snapshot(state.native), before_native)
        check_slots(model)
    end
end

function run_checks()
    @testset "Native PSE organ carbon intentions and allocation" begin
        check_demand_only_and_abundant()
        check_credit_without_growth()
        check_deferred_credit_and_numeric_types()
        check_leaf_intents_without_leaf_exposure()
        check_independent_plant_reserves()
        check_preflight_before_credit()
    end
end

end # module NativeGrowthPSEChecks
