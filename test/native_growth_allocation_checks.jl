module NativeGrowthAllocationChecks

using Test
using AMAPSim
using TOML

# Reuse the retained independent C++ observations and their architecture digest.
# Loading this helper defines the native module; it starts no simulation.
include(joinpath(@__DIR__, "native_original_checks.jl"))
const Native = NativeOriginalFixtures.Arena
const Engine = Native.NativeAMAPPlantEngine
const BRANCH46 = joinpath(@__DIR__, "fixtures", "native_arena", "branch46.fpa")
const ORIGINALS = joinpath(@__DIR__, "fixtures", "native_originals")
const RAUH = joinpath(ORIGINALS, "mod_Rauh.fpa")
const MERISIER = joinpath(ORIGINALS, "merisier.fpa")
const UNBRANCHED = joinpath(@__DIR__, "fixtures", "reference",
    "synthetic_unbranched_stage1", "input", "synthetic.fpa")
const IMMEDIATE = joinpath(@__DIR__, "fixtures", "reference",
    "synthetic_immediate_stage1", "input", "synthetic.fpa")

snapshot(x::Union{Number,Symbol,AbstractString,Nothing,Missing}) = x
snapshot(x::AbstractArray) = (size(x), map(snapshot, collect(x)))
snapshot(x::Tuple) = map(snapshot, x)
snapshot(x) = NamedTuple{fieldnames(typeof(x))}(
    map(name -> snapshot(getfield(x, name)), fieldnames(typeof(x))))

"""All botanical arenas, original event records, traces and complete RNG state."""
function native_snapshot(model; except=())
    plant = model.plant
    names = Tuple(name for name in fieldnames(typeof(plant))
        if name !== :parameters && name ∉ except)
    return NamedTuple{names}(map(name -> snapshot(getfield(plant, name)), names))
end

intent_key(intent) = (intent.axis_id, intent.generation, intent.event_sequence,
    intent.organ_symbol, intent.organ_index)

"""An explicit test parameter change, using schema positions rather than FPA IDs."""
function axis_parameters(input; kwargs...)
    lines = readlines(input)
    for (name, value) in pairs(kwargs)
        index = findfirst(spec -> spec.name === name, AMAPSim.LEGACY_AXIS_SPECS)
        index === nothing && error("unknown axis test parameter $name")
        spec = AMAPSim.LEGACY_AXIS_SPECS[index]
        lines[8 + index] = spec.kind === :curve ?
            "0 1 1 $value" : "0 1 1 0 0 1 1 $value"
    end
    return read_parameters(IOBuffer(join(lines, '\n') * '\n');
        source="<native-growth-allocation-test>")
end

function check_abundant_equivalence()
    @testset "Abundant native intentions preserve every architecture field" begin
        for (input, seed, boundaries) in (
            (BRANCH46, 1, (0.25, 0.5, 1.0)),
            (RAUH, 1, (0.25, 0.5, 1.0, 2.0)),
            (MERISIER, 17, (0.5, 1.0, 2.0)),
        )
            direct = Native.NativeModel(input; seed)
            funded = Native.NativeModel(input; seed)
            quoted = Native.NativeGrowthIntent[]
            committed = Native.NativeGrowthIntent[]
            function quote_growth(intent)
                @test intent isa Native.NativeGrowthIntent
                @test intent.axis_id isa Int32
                @test intent.generation isa UInt64
                @test intent.event_sequence isa Int64
                @test intent.development_time isa Float64
                @test intent.organ_symbol === :Internode
                @test intent.organ_index == 1
                axis = funded.plant.axes[intent.axis_id]
                @test intent.generation == axis.generation
                # The planned organ has not appeared in the public arena yet.
                @test axis.state.internode_count_on_axis + 1 == intent.phytomer_rank
                @test all(oid -> funded.plant.organs[oid].rank + 1 !=
                    intent.phytomer_rank, axis.organ_ids)
                push!(quoted, intent)
                return true
            end
            function settle(intent)
                axis = funded.plant.axes[intent.axis_id]
                organ = funded.plant.organs[last(axis.organ_ids)]
                @test organ.rank + 1 == intent.phytomer_rank
                @test organ.axis == intent.axis_id
                @test funded.plant.sites[organ.site].time == intent.development_time
                @test intent_key(intent) in intent_key.(quoted)
                push!(committed, intent)
                return nothing
            end
            control = Native.GrowthControl(; before_growth=quote_growth, after_growth=settle)
            for horizon in boundaries
                Native.advance_to!(direct, horizon)
                Native.advance_to!(funded, horizon; growth_control=control)
                @test isequal(native_snapshot(funded), native_snapshot(direct))
                @test Native.observations(funded) == Native.observations(direct)
                @test isempty(Native.pending_growth(control))
                @test quoted == committed
                @test length(unique(intent_key.(committed))) == length(committed)
                @test length(committed) == length(funded.plant.organs)
            end
            @test !isempty(committed)
            # Repeated geometry and a repeated coupling boundary consume no RNG.
            before = native_snapshot(funded)
            Native.advance_to!(funded, last(boundaries); growth_control=control)
            @test isequal(native_snapshot(funded), before)
            @test quoted == committed
        end
    end
end

function check_frozen_abundant_reference()
    @testset "Abundant growth retains independent original FPA observations" begin
        reference = TOML.parsefile(joinpath(ORIGINALS, "reference.toml"))
        for case in reference["cases"]
            model = Native.NativeModel(joinpath(ORIGINALS, case["input"]); seed=1)
            control = Native.GrowthControl()
            Native.advance_to!(model, case["stage"]; growth_control=control)
            observed = Native.observations(model)
            @test observed["counts"]["axes"] == case["axes"]
            @test observed["counts"]["realized"] == case["organs"]
            @test observed["last_event_time"] == case["last_event_time"]
            paths = NativeOriginalFixtures.paths(observed["axes"])
            @test NativeOriginalFixtures.axis_digest(observed["axes"], paths) ==
                case["axis_sha256"]
            organs = Dict((paths[Int(o["axis_id"])],
                Int(o["axis_internode_index_zero_based"])) => o
                for o in observed["organs"])
            @test length(organs) == case["organs"]
            for expected in case["geometry"]
                path = Tuple(Tuple(Int.(part)) for part in expected["axis_path"])
                organ = organs[(path, Int(expected["index"]))]
                for name in ("base", "tip", "length", "diameter_bottom", "diameter_top",
                    "frame_main", "frame_secondary", "frame_normal")
                    actual, wanted = organ[name], expected[name]
                    actual_values = actual isa AbstractVector ? actual : (actual,)
                    wanted_values = wanted isa AbstractVector ? wanted : (wanted,)
                    @test length(actual_values) == length(wanted_values)
                    for (a, b) in zip(actual_values, wanted_values)
                        @test abs(a - b) <= reference["absolute_tolerance"] +
                            reference["relative_tolerance"] * abs(b)
                    end
                end
            end
        end
    end
end

function check_deferred_sample_once()
    @testset "Refused native plans retain identity and sample only once" begin
        # A near-certain survival law still consumes a real architectural draw.
        parameters = axis_parameters(UNBRANCHED; survival_probability=0.999)
        model = Native.NativeModel(parameters; seed=61)
        event = only(model.plant.events)
        before = native_snapshot(model; except=(:rng, :time, :geometry_complete))
        initial_rng = snapshot(model.plant.rng)
        funded = Ref(false)
        attempts = Native.NativeGrowthIntent[]
        committed = Native.NativeGrowthIntent[]
        control = Native.GrowthControl(
            before_growth=intent -> (push!(attempts, intent); funded[]),
            after_growth=intent -> (push!(committed, intent); nothing),
        )
        Native.advance_to!(model, event.time; growth_control=control, geometry=false)
        @test isempty(model.plant.organs)
        @test isempty(model.plant.sites)
        @test isempty(model.plant.growth_units)
        @test isempty(model.plant.trace)
        @test length(model.plant.axes) == 1
        @test model.plant.events == [event]
        @test isequal(native_snapshot(model; except=(:rng, :time, :geometry_complete)), before)
        @test snapshot(model.plant.rng) != initial_rng
        pending = Native.pending_growth(control)
        @test pending isa Tuple
        @test length(pending) == 1
        @test only(pending) == only(attempts)
        @test only(pending).development_time == event.time
        @test only(pending).event_sequence == event.sequence
        prepared_rng = snapshot(model.plant.rng)
        first_intent = only(pending)
        for horizon in (event.time, event.time + 0.125)
            Native.advance_to!(model, horizon; growth_control=control, geometry=false)
            @test Native.pending_growth(control) == pending
            @test all(==(first_intent), attempts)
            @test snapshot(model.plant.rng) == prepared_rng
            @test isequal(native_snapshot(model; except=(:rng, :time, :geometry_complete)), before)
            @test isempty(committed)
        end
        funded[] = true
        Native.advance_to!(model, model.plant.time; growth_control=control, geometry=false)
        @test committed == [first_intent]
        @test isempty(Native.pending_growth(control))
        @test length(model.plant.organs) == 1
        @test only(model.plant.trace).time == event.time
        @test model.plant.last_event_time == event.time
        @test all(e -> e.sequence != event.sequence, model.plant.events)
        # One isolated bud has no other events to reorder during refusal.
        direct = Native.NativeModel(parameters; seed=61)
        Native.advance_to!(direct, model.plant.time; geometry=false)
        @test isequal(native_snapshot(model), native_snapshot(direct))
        Native.advance_to!(model, model.plant.time; growth_control=control, geometry=false)
        @test committed == [first_intent]
    end
end

function check_independent_funding()
    @testset "An expensive deferred native axis does not stop a cheaper existing axis" begin
        parameters = axis_parameters(IMMEDIATE;
            maximum_growth_unit_count=10.0, maximum_test_count=2.0,
            first_cycle_preformed_test_count=2.0)
        model = Native.NativeModel(parameters; seed=61)
        # Exact binary costs make the whole-organ affordability boundary explicit.
        remaining = Ref(0.375)
        spent = Ref(0.0)
        attempts = Native.NativeGrowthIntent[]
        committed = Native.NativeGrowthIntent[]
        cost(intent) = intent.organ_symbol === :Leaf ? 0.125 : 0.25
        function quote_growth(intent)
            push!(attempts, intent)
            return cost(intent) <= remaining[]
        end
        function settle(intent)
            remaining[] -= cost(intent)
            spent[] += cost(intent)
            push!(committed, intent)
            return nothing
        end
        control = Native.GrowthControl(; before_growth=quote_growth, after_growth=settle,
            product_symbols=Dict(1 => :Leaf))
        first_event = only(model.plant.events)
        Native.advance_to!(model, first_event.time; growth_control=control, geometry=false)
        @test length(committed) == 1
        @test only(committed).organ_symbol === :Internode
        @test remaining[] == 0.125
        expensive = only(e for e in model.plant.events if e.axis == 1 && e.kind == Engine.APICAL)
        children = filter(e -> e.axis != 1 && e.kind == Engine.APICAL, model.plant.events)
        @test !isempty(children)
        cheap = first(children)
        @test expensive.time == cheap.time
        # The refused event is deliberately the heap head. Sorting preserves the
        # heap invariant while changing this test's explicit allocation priority.
        index = findfirst(e -> e.sequence == expensive.sequence, model.plant.events)
        expensive = Engine.PlantEvent(expensive.time, Int32(1_000_000),
            expensive.process_id, expensive.sequence, expensive.axis,
            expensive.generation, expensive.kind)
        model.plant.events[index] = expensive
        sort!(model.plant.events; lt=Engine.before)
        @test first(model.plant.events) == expensive
        Native.advance_to!(model, cheap.time; growth_control=control, geometry=false)
        @test length(committed) == 2
        @test last(committed).organ_symbol === :Leaf
        @test last(committed).axis_id != 1
        @test remaining[] == 0.0
        @test spent[] == 0.375
        @test remaining[] + spent[] == 0.375
        @test any(e -> e.sequence == expensive.sequence, model.plant.events)
        deferred_root = only(i for i in Native.pending_growth(control) if i.axis_id == 1)
        @test deferred_root.event_sequence == expensive.sequence
        @test all(i -> intent_key(i) != intent_key(deferred_root), committed)
        latest_event_time = model.plant.last_event_time
        remaining[] += 1.0
        Native.advance_to!(model, model.plant.time; growth_control=control, geometry=false)
        @test count(i -> intent_key(i) == intent_key(deferred_root), committed) == 1
        @test all(e -> e.sequence != expensive.sequence, model.plant.events)
        @test model.plant.last_event_time >= latest_event_time
        @test remaining[] >= 0
        @test remaining[] + spent[] == 1.375
        @test length(unique(intent_key.(committed))) == length(committed)
    end
end

function check_callback_failures()
    @testset "A failed pre-creation callback retries the same prepared native plan" begin
        parameters = axis_parameters(UNBRANCHED; survival_probability=0.999)
        model = Native.NativeModel(parameters; seed=61)
        event = only(model.plant.events)
        before = native_snapshot(model; except=(:rng,))
        fail = Ref(true)
        attempts = Native.NativeGrowthIntent[]
        function quote_growth(intent)
            push!(attempts, intent)
            fail[] && throw(ArgumentError("deliberate pre-creation failure"))
            return true
        end
        control = Native.GrowthControl(; before_growth=quote_growth)
        @test_throws ArgumentError Native.advance_to!(model, event.time;
            growth_control=control, geometry=false)
        @test isequal(native_snapshot(model; except=(:rng,)), before)
        prepared_rng = snapshot(model.plant.rng)
        pending = Native.pending_growth(control)
        @test only(pending) == only(attempts)
        @test_throws ArgumentError Native.advance_to!(model, event.time;
            growth_control=control, geometry=false)
        @test snapshot(model.plant.rng) == prepared_rng
        @test Native.pending_growth(control) == pending
        @test all(==(first(attempts)), attempts)
        fail[] = false
        Native.advance_to!(model, event.time; growth_control=control, geometry=false)
        @test length(model.plant.organs) == 1
        @test isempty(Native.pending_growth(control))
    end

    @testset "Native decisions must be Boolean before any materialization" begin
        for decision in (1, nothing, :realize)
            model = Native.NativeModel(UNBRANCHED; seed=61)
            event = only(model.plant.events)
            before = native_snapshot(model; except=(:rng,))
            control = Native.GrowthControl(; before_growth=_ -> decision)
            @test_throws ArgumentError Native.advance_to!(model, event.time;
                growth_control=control, geometry=false)
            @test isequal(native_snapshot(model; except=(:rng,)), before)
            @test length(Native.pending_growth(control)) == 1
        end
    end

    @testset "A prepared native event cannot change its original developmental time" begin
        model = Native.NativeModel(UNBRANCHED; seed=61)
        event = only(model.plant.events)
        attempts = Ref(0)
        control = Native.GrowthControl(; before_growth=_ -> (attempts[] += 1; false))
        Native.advance_to!(model, event.time; growth_control=control, geometry=false)
        model.plant.events[1] = Engine.PlantEvent(event.time + 0.125,
            event.priority, event.process_id, event.sequence, event.axis,
            event.generation, event.kind)
        before = native_snapshot(model)
        quoted = attempts[]
        @test_throws ArgumentError Native.advance_to!(model, event.time + 0.125;
            growth_control=control, geometry=false)
        @test attempts[] == quoted
        @test isequal(native_snapshot(model), before)
        @test only(Native.pending_growth(control)).development_time == event.time
    end

    @testset "A failed post-creation callback stops this control after commit" begin
        model = Native.NativeModel(UNBRANCHED; seed=61)
        event = only(model.plant.events)
        control = Native.GrowthControl(; after_growth=_ ->
            throw(ArgumentError("deliberate settlement failure")))
        @test_throws ArgumentError Native.advance_to!(model, event.time;
            growth_control=control, geometry=false)
        @test length(model.plant.organs) == 1
        @test control.failed
        committed = native_snapshot(model)
        @test_throws ArgumentError Native.advance_to!(model, event.time + 1;
            growth_control=control, geometry=false)
        @test isequal(native_snapshot(model), committed)
    end
end

function check_nonorgan_events_and_ownership()
    @testset "Botanical failed tests continue without organ funding" begin
        parameters = axis_parameters(UNBRANCHED;
            first_cycle_preformed_elongation_probability=0.0,
            second_cycle_preformed_elongation_probability=0.0,
            later_cycle_preformed_elongation_probability=0.0)
        direct = Native.NativeModel(parameters; seed=61)
        controlled = Native.NativeModel(parameters; seed=61)
        quotes = Ref(0)
        control = Native.GrowthControl(; before_growth=_ -> (quotes[] += 1; false))
        Native.advance_to!(direct, 1.0; geometry=false)
        Native.advance_to!(controlled, 1.0; growth_control=control, geometry=false)
        @test isequal(native_snapshot(controlled), native_snapshot(direct))
        @test isempty(controlled.plant.organs)
        @test !isempty(controlled.plant.trace)
        @test iszero(quotes[])
        @test isempty(Native.pending_growth(control))
    end

    @testset "Pruning continues and invalidates an unfunded native organ" begin
        model = Native.NativeModel(UNBRANCHED; seed=61)
        event = only(model.plant.events)
        settled = Ref(0)
        control = Native.GrowthControl(; before_growth=_ -> false,
            after_growth=_ -> (settled[] += 1; nothing))
        Native.advance_to!(model, event.time; growth_control=control, geometry=false)
        @test length(Native.pending_growth(control)) == 1
        # Schedule the actual native pruning mechanism while the older organ
        # remains unfunded. The refused event must not block this event either.
        Engine.enqueue!(model.plant, 1, event.time + 0.125, Engine.TOTAL_PRUNING)
        prepared_rng = snapshot(model.plant.rng)
        Native.advance_to!(model, event.time + 0.125; growth_control=control, geometry=false)
        @test !only(model.plant.axes).active
        @test only(model.plant.axes).generation == event.generation + 1
        @test isempty(Native.pending_growth(control))
        @test isempty(model.plant.organs)
        @test iszero(settled[])
        @test snapshot(model.plant.rng) == prepared_rng
        Native.advance_to!(model, model.plant.time; growth_control=control, geometry=false)
        @test isempty(model.plant.events)
        @test isempty(Native.pending_growth(control))
        @test iszero(settled[])
    end

    @testset "Pending native decisions belong to one plant" begin
        first_model = Native.NativeModel(UNBRANCHED; seed=61)
        second_model = Native.NativeModel(UNBRANCHED; seed=61)
        control = Native.GrowthControl(; before_growth=_ -> false)
        horizon = only(first_model.plant.events).time
        second_before = native_snapshot(second_model)
        Native.advance_to!(first_model, horizon; growth_control=control, geometry=false)
        @test isequal(native_snapshot(second_model), second_before)
        @test_throws ArgumentError Native.advance_to!(second_model, horizon;
            growth_control=control, geometry=false)
        @test isequal(native_snapshot(second_model), second_before)
        separate = Native.GrowthControl(; before_growth=_ -> true)
        Native.advance_to!(second_model, horizon; growth_control=separate, geometry=false)
        @test length(second_model.plant.organs) == 1
        @test isempty(first_model.plant.organs)
        @test length(Native.pending_growth(control)) == 1
    end
end

function run_checks()
    @testset "Native organ prepare, allocate, realize or defer" begin
        check_abundant_equivalence()
        check_frozen_abundant_reference()
        check_deferred_sample_once()
        check_independent_funding()
        check_callback_failures()
        check_nonorgan_events_and_ownership()
    end
end

end # module NativeGrowthAllocationChecks
