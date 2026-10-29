module NativeCarbonPolicyChecks

using Test
using AMAPSim
using PlantSimEngine

# Keep the previous demand/quote/settlement implementation as an independent
# executable reference. Both scenarios share only the native botanical engine.
include(joinpath(@__DIR__, "native_growth_pse_checks.jl"))
const Reference = NativeGrowthPSEChecks
const Fixtures = Reference.Fixtures
const Native = Reference.Native
const Adapter = Reference.Adapter
const ORGANS = Reference.ORGANS
const UNBRANCHED = Reference.UNBRANCHED
const RAUH = joinpath(@__DIR__, "fixtures", "native_originals", "mod_Rauh.fpa")

typed_organs(::Type{T}; organs=ORGANS) where {T} = map(organs) do configuration
    (potential_dry_mass_g=T(configuration.potential_dry_mass_g),
        construction_cost_gC_per_gDM=T(configuration.construction_cost_gC_per_gDM))
end

function build(input=UNBRANCHED; id=:p1, seed=61, increment=0.5,
    reserve=0.0, organs=ORGANS, product_symbols=NamedTuple(),
    environment=(cumulative_carbon_supply_gC=0.0,), applications=(), kwargs...)
    plant = Adapter.NativePlant(id, input; seed, development_increment=increment,
        product_symbols)
    policy = Adapter.FixedCarbonPolicy(; organs, initial_reserve_gC=reserve)
    return Adapter.scenario((plant,); applications, environment,
        carbon_policy=policy, kwargs...)
end

function carbon_snapshot(model, id=:p1)
    status = model_status(model, id)
    return (remaining=status.remaining_carbon_gC, spent=status.spent_carbon_gC,
        credited=status.credited_carbon_supply_gC,
        pending=status.pending_growth_count, deferred=status.deferred_growth_count,
        allocated=status.allocated_organ_count, revision=status.native_revision,
        policy_revision=status.carbon_policy_revision)
end

function check_summary(model, reserve; id=:p1, revision=nothing)
    status = model_status(model, id)
    state = Adapter.native_state(model, id)
    @test reserve + status.credited_carbon_supply_gC ≈
        status.remaining_carbon_gC + status.spent_carbon_gC
    @test status.remaining_carbon_gC >= zero(reserve)
    @test status.allocated_organ_count <= length(state.native.plant.organs)
    @test status.pending_growth_count == length(Native.pending_growth(state.growth_control))
    @test state.growth_runtime[] === nothing
    for field in (:growth_intents, :realized_growth_intents, :demand_history,
        :allocation_history, :organ_allocation_decisions)
        @test field ∉ keys(status)
    end
    revision === nothing || @test status.carbon_policy_revision == revision
    return nothing
end

function check_reference_equivalence()
    @testset "Cached carbon policy matches per-organ PSE decisions and native states" begin
        for T in (Float32, Float64)
            for (input, seed, increment, supplies, reserve, geometry, roles) in (
                (UNBRANCHED, 61, 0.5, (0, 0, 0.25, 0.25), 0, false, NamedTuple()),
                (Fixtures.BRANCH46, 1, 0.25, (0, 0.25, 0.5, 32), 0, true,
                    Dict(1 => :Leaf)),
                (Fixtures.MERISIER, 17, 0.5, (0, 0, 0.25, 32), 0, true,
                    Dict("feuilles" => :Leaf)),
                (Fixtures.BRANCH46, 1, 0.25, (0, 0, 0, 0), 32, true,
                    Dict(1 => :Leaf)),
            )
                organs = typed_organs(T)
                environment = [(duration=1.0, cumulative_carbon_supply_gC=T(supply))
                    for supply in supplies]
                fast = build(input; seed, increment, reserve=T(reserve), organs,
                    environment, geometry, product_symbols=roles)
                slow = Reference.build(input; seed, increment, reserve=T(reserve),
                    organs, environment, geometry, product_symbols=roles)
                fast_sim = slow_sim = nothing
                for step in eachindex(supplies)
                    fast_sim = step == 1 ? run!(fast; steps=1, outputs=:none) :
                        (step!(fast_sim); fast_sim)
                    slow_sim = step == 1 ? run!(slow; steps=1, outputs=:none) :
                        (step!(slow_sim); slow_sim)
                    fast_status, slow_status = model_status(fast, :p1), model_status(slow, :p1)
                    @test isequal(Fixtures.native_snapshot(Fixtures.native(fast)),
                        Fixtures.native_snapshot(Fixtures.native(slow)))
                    @test Native.pending_growth(Adapter.native_state(fast, :p1).growth_control) ==
                        Native.pending_growth(Adapter.native_state(slow, :p1).growth_control)
                    for field in (:remaining_carbon_gC, :spent_carbon_gC,
                        :credited_carbon_supply_gC, :pending_growth_count, :deferred_growth_count)
                        @test getproperty(fast_status, field) === getproperty(slow_status, field)
                    end
                    @test fast_status.allocated_organ_count == length(slow_status.allocation_history)
                    check_summary(fast, T(reserve); revision=step)
                    @test isempty(model_objects(fast; scale=:Leaf))
                    @test isempty(model_objects(fast; scale=:Internode))
                end
            end
        end
    end
end

function check_decimal_and_zero_demand()
    @testset "Cached policy preserves reserve arithmetic and explicit zero demand" begin
        for T in (Float32, Float64)
            for mass in (zero(T), T(0.03))
                organs = (Internode=(potential_dry_mass_g=mass,
                    construction_cost_gC_per_gDM=T(0.7)),)
                reserve = iszero(mass) ? zero(T) : one(T)
                fast = build(Fixtures.BRANCH46; seed=1, increment=0.25,
                    reserve, organs)
                slow = Reference.build(Fixtures.BRANCH46; seed=1, increment=0.25,
                    reserve, organs)
                fast_sim, slow_sim = run!(fast; steps=1, outputs=:none),
                    run!(slow; steps=1, outputs=:none)
                for step in 1:4
                    if step > 1
                        step!(fast_sim)
                        step!(slow_sim)
                    end
                    a, b = model_status(fast, :p1), model_status(slow, :p1)
                    @test a.spent_carbon_gC === b.spent_carbon_gC
                    @test a.remaining_carbon_gC === b.remaining_carbon_gC
                    @test a.credited_carbon_supply_gC === b.credited_carbon_supply_gC
                    @test isequal(Fixtures.native_snapshot(Fixtures.native(fast)),
                        Fixtures.native_snapshot(Fixtures.native(slow)))
                    @test a.allocated_organ_count == length(b.allocation_history)
                    check_summary(fast, reserve; revision=step)
                end
                status = model_status(fast, :p1)
                @test status.allocated_organ_count == 46
                @test iszero(status.pending_growth_count)
                iszero(mass) && @test iszero(status.spent_carbon_gC)
            end
        end
    end
end

function check_abundant_originals()
    @testset "Abundant cached policy preserves larger original Rauh and Merisier" begin
        for (input, horizon, roles) in (
            (Fixtures.MERISIER, 6.0, Dict("feuilles" => :Leaf)),
            (RAUH, 8.0, NamedTuple()),
        )
            model = build(input; seed=1, increment=horizon / 4,
                reserve=1.0e6, product_symbols=roles)
            direct = Native.NativeModel(input; seed=1)
            simulation = nothing
            for step in 1:4
                simulation = step == 1 ? run!(model; steps=1, outputs=:none) :
                    (step!(simulation); simulation)
                Native.advance_to!(direct, horizon * step / 4)
                @test isequal(Fixtures.native_snapshot(Fixtures.native(model)),
                    Fixtures.native_snapshot(direct))
                status = model_status(model, :p1)
                @test status.allocated_organ_count == length(direct.plant.organs)
                @test iszero(status.pending_growth_count)
                @test iszero(status.deferred_growth_count)
                check_summary(model, 1.0e6; revision=step)
            end
            @test length(direct.plant.organs) > 100
        end
    end
end

function check_supply_and_retry()
    @testset "Cached supply credits once without growth; retries do not resample" begin
        model = build(; reserve=0.25, increment=0.125, environment=[
            (duration=1.0, cumulative_carbon_supply_gC=supply)
            for supply in (0.125, 0.125, 0.25)])
        before = Fixtures.native_snapshot(Fixtures.native(model))
        simulation = nothing
        for (step, supply) in pairs((0.125, 0.125, 0.25))
            simulation = step == 1 ? run!(model; steps=1, outputs=:none) :
                (step!(simulation); simulation)
            status = model_status(model, :p1)
            @test status.credited_carbon_supply_gC == supply
            @test status.remaining_carbon_gC == 0.25 + supply
            @test iszero(status.spent_carbon_gC)
            @test iszero(status.allocated_organ_count)
            @test isempty(Fixtures.native(model).plant.organs)
            @test Fixtures.native_snapshot(Fixtures.native(model)).rng == before.rng
            check_summary(model, 0.25; revision=step)
        end
        limited = build(; reserve=0.0, increment=0.5, geometry=false,
            environment=[(duration=1.0, cumulative_carbon_supply_gC=supply)
                for supply in (0.0, 0.0, 0.25)])
        simulation = run!(limited; steps=1, outputs=:none)
        state = Adapter.native_state(limited, :p1)
        original = only(Native.pending_growth(state.growth_control))
        sampled_rng = Fixtures.snapshot(state.native.plant.rng)
        step!(simulation)
        @test only(Native.pending_growth(state.growth_control)) == original
        @test Fixtures.snapshot(state.native.plant.rng) == sampled_rng
        @test isempty(state.native.plant.organs)
        @test iszero(model_status(limited, :p1).spent_carbon_gC)
        step!(simulation)
        @test length(state.native.plant.organs) == 1
        @test only(state.native.plant.trace).time == original.development_time
        @test model_status(limited, :p1).spent_carbon_gC == 0.25
        @test model_status(limited, :p1).allocated_organ_count == 1
        check_summary(limited, 0.0; revision=3)
    end
end

function check_invalid_supply()
    @testset "Invalid boundary supply cannot mutate the native plant or carbon bank" begin
        for supply in (-1.0, NaN, Inf, true, 0.125)
            model = build(; reserve=0.25, increment=0.125, environment=[
                (duration=1.0, cumulative_carbon_supply_gC=value)
                for value in (0.25, supply)])
            simulation = run!(model; steps=1, outputs=:none)
            before = Fixtures.native_snapshot(Fixtures.native(model))
            status = model_status(model, :p1)
            # The policy producer may publish a rejected input frame; its own
            # revision is not a financial or botanical acceptance counter.
            ledger() = (remaining=status.remaining_carbon_gC,
                spent=status.spent_carbon_gC,
                credited=status.credited_carbon_supply_gC,
                allocated=status.allocated_organ_count,
                native_revision=status.native_revision)
            before_ledger = ledger()
            exception = try
                step!(simulation)
                nothing
            catch error
                error
            end
            @test exception !== nothing
            @test ledger() == before_ledger
            @test isequal(Fixtures.native_snapshot(Fixtures.native(model)), before)
            @test Adapter.native_state(model, :p1).growth_runtime[] === nothing
        end
        # This remains positive as Float64 but disappears in the bank's
        # explicitly requested Float32 arithmetic; credit must reject it.
        underflow = build(; reserve=0.0f0, organs=typed_organs(Float32),
            increment=0.125, environment=(cumulative_carbon_supply_gC=1.0e-100,))
        before = Fixtures.native_snapshot(Fixtures.native(underflow))
        exception = try
            run!(underflow; steps=1, outputs=:none)
            nothing
        catch error
            error
        end
        @test exception !== nothing
        @test isequal(Fixtures.native_snapshot(Fixtures.native(underflow)), before)
        @test iszero(model_status(underflow, :p1).credited_carbon_supply_gC)
        @test iszero(model_status(underflow, :p1).spent_carbon_gC)
    end
end

function check_missing_cost_and_pruning()
    @testset "Missing cost keeps one prepared intention; pruning drops waiting quotes" begin
        missing = build(; reserve=0.25, geometry=false,
            organs=(Leaf=ORGANS.Leaf,))
        run!(missing; steps=0, outputs=:none)
        state = Adapter.native_state(missing, :p1)
        control = state.growth_control
        bank = control.before_growth.bank
        event = only(state.native.plant.events)
        @test_throws ArgumentError Native.advance_to!(state.native, event.time;
            geometry=false, growth_control=control)
        intention = only(Native.pending_growth(control))
        sampled_rng = Fixtures.snapshot(state.native.plant.rng)
        @test_throws ArgumentError Native.advance_to!(state.native, event.time;
            geometry=false, growth_control=control)
        @test only(Native.pending_growth(control)) == intention
        @test Fixtures.snapshot(state.native.plant.rng) == sampled_rng
        @test isempty(state.native.plant.organs)
        @test isempty(bank.quotes)
        @test iszero(bank.spent_gC)
        @test iszero(bank.allocated_count)
        @test !control.failed

        pruned = build(; reserve=0.0, increment=0.5, geometry=false,
            environment=[(duration=1.0, cumulative_carbon_supply_gC=supply)
                for supply in (0.0, 0.0, 1.0)])
        state = Adapter.native_state(pruned, :p1)
        event = only(state.native.plant.events)
        simulation = run!(pruned; steps=1, outputs=:none)
        bank = state.growth_control.before_growth.bank
        @test length(bank.quotes) == 1
        @test length(Native.pending_growth(state.growth_control)) == 1
        Engine = Native.NativeAMAPPlantEngine
        Engine.enqueue!(state.native.plant, 1, event.time + 0.125, Engine.TOTAL_PRUNING)
        sampled_rng = Fixtures.snapshot(state.native.plant.rng)
        step!(simulation)
        @test !only(state.native.plant.axes).active
        @test isempty(Native.pending_growth(state.growth_control))
        @test isempty(bank.quotes)
        @test isempty(state.native.plant.organs)
        @test Fixtures.snapshot(state.native.plant.rng) == sampled_rng
        @test iszero(model_status(pruned, :p1).spent_carbon_gC)
        step!(simulation)
        @test isempty(bank.quotes)
        @test isempty(state.native.plant.events)
        @test iszero(model_status(pruned, :p1).allocated_organ_count)
        @test model_status(pruned, :p1).remaining_carbon_gC == 1.0
        check_summary(pruned, 0.0; revision=3)
    end
end

function check_independent_plants_and_exposure()
    @testset "Each typed plant identity owns its bank and only modeled organs are exposed" begin
        first_id, second_id = 1, Symbol("1")
        policy = Adapter.FixedCarbonPolicy(; organs=ORGANS, initial_reserve_gC=0.25)
        plants = (
            Adapter.NativePlant(first_id, UNBRANCHED; seed=61, development_increment=0.5),
            Adapter.NativePlant(second_id, UNBRANCHED; seed=61, development_increment=0.5),
        )
        model = Adapter.scenario(plants; carbon_policy=policy, geometry=false,
            environment=[(duration=1.0, cumulative_carbon_supply_gC=supply)
                for supply in (0.0, 0.25)])
        simulation = run!(model; steps=1, outputs=:none)
        a, b = model_status(model, first_id), model_status(model, second_id)
        @test a !== b
        @test Adapter.native_state(model, first_id).growth_control !==
            Adapter.native_state(model, second_id).growth_control
        for (step, expected) in ((1, 0.25), (2, 0.5))
            step == 1 || step!(simulation)
            for id in (first_id, second_id)
                status = model_status(model, id)
                @test status.spent_carbon_gC == expected
                @test iszero(status.remaining_carbon_gC)
                @test status.allocated_organ_count == step
                @test length(Fixtures.native(model, id).plant.organs) == step
                check_summary(model, 0.25; id, revision=step)
            end
            @test isequal(Fixtures.native_snapshot(Fixtures.native(model, first_id)),
                Fixtures.native_snapshot(Fixtures.native(model, second_id)))
        end
        @test isempty(model_objects(model; scale=:Leaf))
        @test isempty(model_objects(model; scale=:Internode))

        leaf_model = build(Fixtures.BRANCH46; seed=1, increment=0.5, reserve=32.0,
            product_symbols=Dict(1 => :Leaf), applications=(
                Fixtures.count_runs(; scale=:Leaf, name=:leaf_counter),))
        simulation = run!(leaf_model; steps=1, outputs=:none)
        @test !isempty(model_objects(leaf_model; scale=:Leaf))
        @test isempty(model_objects(leaf_model; scale=:Internode))
        previous = Dict(object.id => model_status(leaf_model, object)
            for object in model_objects(leaf_model; scale=:Leaf))
        previous_runs = Dict(id => status.runs for (id, status) in previous)
        step!(simulation)
        @test all(model_status(leaf_model, id) === status
            for (id, status) in previous)
        @test all(status.runs == previous_runs[id] + 1
            for (id, status) in previous)
        native = Fixtures.native(leaf_model)
        direct = Native.simulate(Fixtures.BRANCH46, 1.0; seed=1)
        @test isequal(Fixtures.native_snapshot(native), Fixtures.native_snapshot(direct))
        @test Set(object.id for object in model_objects(leaf_model; scale=:Leaf)) ==
            Fixtures.expected_product_ids(leaf_model; semantic=:Leaf, leaf_lp_indices=(1,))
        check_summary(leaf_model, 32.0; revision=2)
    end
end

function check_configuration_and_preflight()
    @testset "Invalid cached policies and preflight failures do not spend carbon" begin
        for organs in (NamedTuple(),
            (Internode=(potential_dry_mass_g=-1.0, construction_cost_gC_per_gDM=0.5),),
            (Internode=(potential_dry_mass_g=NaN, construction_cost_gC_per_gDM=0.5),),
            (Internode=(potential_dry_mass_g=1.0, construction_cost_gC_per_gDM=Inf),),
            (Internode=(potential_dry_mass_g=1.0,),))
            @test_throws Union{ArgumentError,DomainError} Adapter.FixedCarbonPolicy(;
                organs, initial_reserve_gC=0.0)
        end
        for reserve in (-1.0, NaN, Inf, true)
            @test_throws Union{ArgumentError,DomainError} Adapter.FixedCarbonPolicy(; organs=ORGANS,
                initial_reserve_gC=reserve)
        end
        plant = Adapter.NativePlant(:p1, UNBRANCHED)
        policy = Adapter.FixedCarbonPolicy(; organs=ORGANS, initial_reserve_gC=0.25)
        @test_throws ArgumentError Adapter.scenario((plant,); carbon_policy=policy,
            before_growth_calls=Reference.BEFORE_GROWTH)
        @test_throws ArgumentError Adapter.scenario((plant,); carbon_policy=policy,
            growth_allocation_call=One(within=Self(), application=:allocation))

        model = build(; reserve=0.25)
        run!(model; steps=0, outputs=:none)
        schedule = Dict(row.application_id => row
            for row in Diagnostics.explain_schedule(Advanced.refresh_bindings!(model)))
        @test !schedule[:native_carbon_policy].manual_call_only
        @test !schedule[:native_architecture].manual_call_only
        @test length(schedule) == 2
        status = model_status(model, :p1)
        state = Adapter.native_state(model, :p1)
        architecture = only(spec for spec in model.applications
            if spec.name === :native_architecture).model
        original_ledger = carbon_snapshot(model)
        original_native = Fixtures.native_snapshot(state.native)
        for field in (:failed, :running)
            setproperty!(state.growth_control, field, true)
            try
                @test_throws ArgumentError PlantSimEngine.run!(architecture,
                    status, nothing, nothing, nothing)
                @test carbon_snapshot(model) == original_ledger
                @test isequal(Fixtures.native_snapshot(state.native), original_native)
            finally
                setproperty!(state.growth_control, field, false)
            end
        end
        saved_time, saved_increment = state.native.plant.time, status.development_increment
        try
            state.native.plant.time = floatmax(Float64)
            status.development_increment = floatmax(Float64)
            overflow_native = Fixtures.native_snapshot(state.native)
            @test_throws ArgumentError PlantSimEngine.run!(architecture,
                status, nothing, nothing, nothing)
            @test carbon_snapshot(model) == original_ledger
            @test isequal(Fixtures.native_snapshot(state.native), overflow_native)
        finally
            state.native.plant.time = saved_time
            status.development_increment = saved_increment
        end
        check_summary(model, 0.25; revision=0)
    end
end

function run_checks()
    @testset "Native typed carbon policy prepared at the PSE boundary" begin
        check_reference_equivalence()
        check_decimal_and_zero_demand()
        check_abundant_originals()
        check_supply_and_retry()
        check_invalid_supply()
        check_missing_cost_and_pruning()
        check_independent_plants_and_exposure()
        check_configuration_and_preflight()
    end
end

end # module NativeCarbonPolicyChecks
