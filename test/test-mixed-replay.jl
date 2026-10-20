@testmodule MixedReplayFixtures begin
    using AMAPSim
    using PlantSimEngine
    using SHA

    include(joinpath(pkgdir(AMAPSim), "dev", "mixed_replay.jl"))
    const Replay = AMAPSimMixedReplay
    digest(path) = bytes2hex(open(SHA.sha256, path))
    plant_status(result) = only(PlantSimEngine.model_objects(result.model; scale=:Plant)).status
    context(; event_index=1, axis_id=1, time=0.5, gu_index_zero_based=0,
            cycle_index_zero_based=0, test_cursor_zero_based=-1, role_code=1) =
        (; event_index, axis_id, time, gu_index_zero_based,
           cycle_index_zero_based, test_cursor_zero_based, role_code)
    tape_row(ctx; law_code=1, n=2, p=0.5, d=0, trial_index=1, value=0.25) =
        merge(ctx, (; law_code, n, p, d, trial_index, value))

    function unit_tape()
        contexts = [
            context(),
            context(role_code=2, test_cursor_zero_based=0),
            context(event_index=2, axis_id=2, time=0.75, role_code=2, test_cursor_zero_based=0),
            context(event_index=3, axis_id=2, time=1.0, role_code=2, test_cursor_zero_based=1),
            context(event_index=4, time=1.0, role_code=2, test_cursor_zero_based=1),
        ]
        rows = [tape_row(contexts[1]), tape_row(contexts[1]; trial_index=2)]
        for (index, ctx) in enumerate(contexts[2:end])
            push!(rows, tape_row(ctx; law_code=2, n=1, value=index == 4 ? 0.75 : 0.25))
        end
        return (; contexts, rows)
    end

    function caught(f)
        try
            f()
            return nothing
        catch error
            return error
        end
    end
end

@testitem "Mixed replay observes call context and preserves the declared law order" setup=[MixedReplayFixtures] begin
    using Distributions
    using Random
    using .MixedReplayFixtures: Replay, unit_tape, context, tape_row

    tape = unit_tape()
    observed = Ref(tape.contexts[1])
    provider_calls = Any[]
    rng = Replay.MixedTapeRNG(tape.rows; context_provider=rng -> (push!(provider_calls, rng); observed[]))
    @test rand(rng, Binomial(2, 0.5)) == 2
    @test rng.cursor == 3
    aggregate = only(rng.binomial_draws)
    @test (aggregate.first_index, aggregate.last_index, aggregate.n, aggregate.p, aggregate.d, aggregate.result) ==
          (1, 2, 2, 0.5, 0, 2)
    for (ctx, result) in zip(tape.contexts[2:end], (1, 1, 1, 0))
        observed[] = ctx
        @test rand(rng, Bernoulli(0.5)) == result
    end
    @test rng.cursor == 7
    @test length(rng.draws) == 6
    @test length(rng.binomial_draws) == 1
    @test getproperty.(rng.draws, :result) == [true, true, true, true, true, false]
    for (draw, row) in zip(rng.draws, tape.rows), key in Replay.TAPE_FIELDS
        @test getproperty(draw, key) == getproperty(row, key)
    end
    @test length(provider_calls) == 5
    @test all(provider -> provider === rng, provider_calls)
    @test Replay.assert_consumed(rng) === rng
    @test_throws ArgumentError rand(rng, Bernoulli(0.5))

    # The role is independently supplied to the RNG even for a tail test.
    tail_context = context(role_code=3, test_cursor_zero_based=1)
    tail = Replay.MixedTapeRNG([tape_row(tail_context; law_code=2, n=1)]; context_provider=_ -> tail_context)
    @test rand(tail, Bernoulli(0.5)) == 1
    @test only(tail.draws).role_code == 3
    @test Replay.assert_consumed(tail) === tail

    # Exact historical float comparison: equality, including a Float64 value
    # rounded up to the threshold in Float32, is a failure.
    boundary_rows = [tape_row(context(); value=prevfloat(0.5)),
                     tape_row(context(); trial_index=2, value=0.5)]
    boundary = Replay.MixedTapeRNG(boundary_rows; context_provider=_ -> context())
    @test rand(boundary, Binomial(2, 0.5)) == 0
    @test getproperty.(boundary.draws, :result) == [false, false]
end

@testitem "Mixed replay rejects context drift wrong laws and incomplete consumption" setup=[MixedReplayFixtures] begin
    using Distributions
    using Random
    using .MixedReplayFixtures: Replay, unit_tape, context, tape_row

    tape = unit_tape()
    for change in ((; event_index=2), (; axis_id=2), (; time=1.0),
                   (; gu_index_zero_based=1), (; cycle_index_zero_based=1),
                   (; test_cursor_zero_based=0), (; role_code=2))
        actual = merge(tape.contexts[1], change)
        rng = Replay.MixedTapeRNG(tape.rows; context_provider=_ -> actual)
        @test_throws ArgumentError rand(rng, Binomial(2, 0.5))
        @test rng.cursor == 1
        @test isempty(rng.draws)
        @test isempty(rng.binomial_draws)
    end
    for request in (
        rng -> rand(rng),
        rng -> rand(rng, Float64),
        rng -> rand(rng, UInt64),
        rng -> rand(rng, Bernoulli(0.5)),
        rng -> rand(rng, Binomial(1, 0.5)),
        rng -> rand(rng, Binomial(2, 0.25)),
        rng -> rand(rng, NegativeBinomial(2, 0.5)),
        rng -> rand(rng, Categorical([0.5, 0.5])),
        rng -> rand(rng, Geometric(0.5)),
    )
        rng = Replay.MixedTapeRNG(tape.rows; context_provider=_ -> tape.contexts[1])
        @test_throws ArgumentError request(rng)
        @test rng.cursor == 1
        @test isempty(rng.draws)
        @test isempty(rng.binomial_draws)
    end
    no_context = Replay.MixedTapeRNG(tape.rows; context_provider=_ -> nothing)
    @test_throws ArgumentError rand(no_context, Binomial(2, 0.5))

    # A bad second trial must not partially commit the first one.
    repeated_index = copy(tape.rows)
    repeated_index[2] = merge(repeated_index[2], (; trial_index=1))
    rng = Replay.MixedTapeRNG(repeated_index; context_provider=_ -> tape.contexts[1])
    @test_throws ArgumentError rand(rng, Binomial(2, 0.5))
    @test rng.cursor == 1
    @test isempty(rng.draws)
    @test isempty(rng.binomial_draws)
    for rows in (NamedTuple[], tape.rows[1:1])
        short = Replay.MixedTapeRNG(rows; context_provider=_ -> tape.contexts[1])
        @test_throws ArgumentError rand(short, Binomial(2, 0.5))
        @test short.cursor == 1
        @test isempty(short.draws)
    end
    surplus = Replay.MixedTapeRNG(tape.rows; context_provider=_ -> tape.contexts[1])
    @test rand(surplus, Binomial(2, 0.5)) == 2
    @test_throws ArgumentError Replay.assert_consumed(surplus)

    for change in ((; event_index=0), (; axis_id=0), (; role_code=4),
                   (; law_code=3), (; n=true), (; p=0.25), (; d=1),
                   (; trial_index=0), (; time=NaN), (; time=0.0), (; value=1.0), (; value=false))
        @test_throws ArgumentError Replay.MixedTapeRNG([merge(first(tape.rows), change)]; context_provider=_ -> tape.contexts[1])
    end
end

@testitem "Mixed replay copies use the candidate RNG and isolate context checked logs" setup=[MixedReplayFixtures] begin
    using Distributions
    using Random
    using .MixedReplayFixtures: Replay, unit_tape

    tape = unit_tape()
    observed = Ref(tape.contexts[1])
    provider_calls = Any[]
    original = Replay.MixedTapeRNG(tape.rows; context_provider=rng -> (push!(provider_calls, rng); observed[]))
    @test rand(original, Binomial(2, 0.5)) == 2
    candidate = copy(original)
    @test candidate !== original
    @test candidate.rows !== original.rows
    @test candidate.draws !== original.draws
    @test candidate.binomial_draws !== original.binomial_draws
    @test candidate.context_provider === original.context_provider
    @test candidate.cursor == original.cursor == 3
    observed[] = tape.contexts[2]
    @test rand(candidate, Bernoulli(0.5)) == 1
    @test last(provider_calls) === candidate
    @test candidate.cursor == 4
    @test original.cursor == 3
    @test length(candidate.draws) == 3
    @test length(original.draws) == 2
    @test length(original.binomial_draws) == 1
    @test original.live_state === nothing
end

@testitem "Mixed replay reads the thirteen exact numeric tape columns" setup=[MixedReplayFixtures] begin
    using .MixedReplayFixtures: Replay, unit_tape

    rows = unit_tape().rows
    mktempdir() do directory
        path = joinpath(directory, "tape.txt")
        write(path, "# Thirteen numeric fields per actual draw.\n\n" *
                    join((join(string.(Tuple(row)), " ") for row in rows), "\n") * "\n")
        @test Replay.read_tape(path) == rows
        for invalid in ("", "1 2 3\n", "1 1 .5 0 0 -1 1 1 2 .5 0 1\n",
                        "1 1 .5 0 0 -1 1 1 2 .5 0 1 NaN\n")
            write(path, invalid)
            @test_throws ArgumentError Replay.read_tape(path)
        end
    end
end

@testitem "Mixed tapes reproduce C++ draws events and two active child dispatches" setup=[MixedReplayFixtures] begin
    using AMAPSim
    using MultiScaleTreeGraph
    using TOML
    using .MixedReplayFixtures: Replay, digest, plant_status

    fixture_root = joinpath(pkgdir(AMAPSim), "test", "fixtures", "mixed_replay")
    index_path = joinpath(fixture_root, "index.toml")
    @test !islink(index_path)
    @test digest(index_path) == "1775f949acd8b10e3d88b5bdc07602b1b855308e928dc064c7ed862f5415d9d0"
    index = TOML.parsefile(index_path)
    @test index["schema_version"] === 1
    @test index["kind"] == "mixed_replay_reference"
    @test index["expected_data_origin"] == "native_cpp_mixed_replay_source"
    @test index["observation_contract"] == "post_growth_before_pruning_overload"
    @test index["geometry"] === false
    @test index["case_count"] == length(index["cases"]) == 3
    @test Set(row["id"] for row in index["cases"]) ==
          Set(("all_survive", "parent_child_die", "cycle_tail_child_dies"))

    function artifact(root, record)
        Set(keys(record)) == Set(("path", "sha256")) || throw(ArgumentError("unexpected mixed artifact fields"))
        relative = record["path"]
        relative isa String && !isabspath(relative) && !occursin('\\', relative) ||
            throw(ArgumentError("mixed artifact path must be relative"))
        parts = split(relative, '/')
        all(part -> !(part in ("", ".", "..")), parts) ||
            throw(ArgumentError("mixed artifact path must be normalized"))
        occursin(r"^[0-9a-f]{64}$", record["sha256"]) || throw(ArgumentError("missing mixed artifact pin"))
        path = realpath(root)
        for part in parts
            path = joinpath(path, part)
            islink(path) && throw(ArgumentError("symlinked mixed artifact"))
        end
        isfile(path) || throw(ArgumentError("missing mixed artifact"))
        @test digest(path) == record["sha256"]
        return path
    end

    input = artifact(fixture_root, index["input"])
    authored = joinpath(pkgdir(AMAPSim), "reference", "legacy", "cases", "replay_microplant_mixed.fpa")
    input_sha = "0af17ad82170c148371f1343c7c5a218ad757de0de04ba7cf04ea98ad9f7244b"
    @test index["input"]["sha256"] == input_sha
    @test digest(authored) == input_sha
    @test read(input) == read(authored)
    provenance = index["provenance"]
    @test provenance["source_tree_sha256"] == "30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273"
    @test provenance["image_sha256"] == "sha256:7fdd5dc27e319623cb87a34be40eb4a6775933076fd1ae04e83966ddf02e7cf8"
    for key in ("source_tree_sha256", "instrumented_source_tree_sha256", "build_manifest_sha256", "binary_sha256")
        @test occursin(r"^[0-9a-f]{64}$", provenance[key])
    end
    for role in ("producer", "replay_header", "helper_producer", "historical_producer", "historical_header")
        artifact(pkgdir(AMAPSim), provenance[role])
    end

    for scenario in index["cases"]
        @testset "$(scenario["id"])" begin
            paths = Dict(name => artifact(fixture_root, scenario[name])
                         for name in ("tape", "raw", "capture_manifest", "expected"))
            expected = TOML.parsefile(paths["expected"])
            @test expected["schema_version"] === 1
            @test expected["stage"] == scenario["stage"] == 2
            @test expected["seed"] == scenario["seed"] == 1
            origin = expected["provenance"]
            @test origin["expected_data_origin"] == index["expected_data_origin"]
            @test origin["observation_contract"] == index["observation_contract"]
            @test origin["input_sha256"] == index["input"]["sha256"]
            @test origin["raw_sha256"] == scenario["raw"]["sha256"]
            @test origin["capture_manifest_sha256"] == scenario["capture_manifest"]["sha256"]
            @test origin["uniform_tape_sha256"] == scenario["tape"]["sha256"]

            # Exact common input, with contexts observed independently by the
            # live Julia queue/candidate-state wrappers at every random call.
            rows = Replay.read_tape(paths["tape"])
            run = Replay.replay_mixed_microplant(input, paths["tape"]; stage=scenario["stage"], seed=scenario["seed"])
            @test run.rng === plant_status(run.result).rng
            @test length(rows) == expected["uniform"]["provided"] == 6
            @test run.rng.cursor - 1 == expected["uniform"]["consumed"] == 6
            @test length(run.rng.draws) == length(expected["draws"]) == 6
            @test length(run.rng.binomial_draws) == expected["uniform"]["binomial_count"] == length(expected["binomials"]) == 1
            @test count(draw -> draw.law_code == 2, run.rng.draws) == expected["uniform"]["bernoulli_count"] == 4
            for (draw, cpp_draw) in zip(run.rng.draws, expected["draws"])
                for key in Replay.TAPE_FIELDS
                    @test getproperty(draw, key) == cpp_draw[string(key)]
                end
                @test Float32(draw.value) == cpp_draw["uniform_float"]
                @test Int(draw.result) == cpp_draw["result"]
            end
            aggregate = only(run.rng.binomial_draws)
            cpp_binomial = only(expected["binomials"])
            @test aggregate.first_index == 1
            @test aggregate.last_index == cpp_binomial["trial_count"] == 2
            @test aggregate.n == cpp_binomial["n"] == cpp_binomial["rounded_n"]
            @test aggregate.p == cpp_binomial["p"]
            @test aggregate.d == cpp_binomial["d"]
            @test aggregate.result == cpp_binomial["result"] == cpp_binomial["success_count"]

            nodes = collect(traverse(run.result.topology.scene, identity))
            by_id = Dict(node_id(node) => node for node in nodes)
            axes = sort(filter(node -> symbol(node) == :Axis, nodes); by=node_id)
            axis_ordinal = Dict(node_id(axis) => rank for (rank, axis) in enumerate(axes))
            @test length(axes) == length(expected["axes"]) == 2
            @test length(run.events) == expected["event_count"] == length(expected["events"])
            julia_actors = Int[]
            for (event, cpp_event) in zip(run.events, expected["events"])
                actor = Replay.ancestor_axis(by_id[Int(event.bud_id)])
                actor_ordinal = axis_ordinal[node_id(actor)]
                push!(julia_actors, actor_ordinal)
                @test actor_ordinal == cpp_event["axis_id"]
                @test event.event_index == cpp_event["event_index"]
                @test event.time == cpp_event["time"]
                @test event.realized === cpp_event["realized"]
                @test event.survived === cpp_event["survived"]
                @test event.bud_died === cpp_event["bud_died"]
                @test event.growth_unit_index == cpp_event["growth_unit_index_zero_based"] + 1
                @test event.cycle_index == cpp_event["cycle_index_zero_based"] + 1
                @test event.growth_unit_test_index == cpp_event["main_growth_unit_test_index_zero_based"] + 1
                @test event.completed_growth_unit_test_count == cpp_event["completed_growth_unit_test_count"]
                @test event.axis_test_count == cpp_event["axis_test_count"]
                @test event.cycle_ended === (cpp_event["intrinsic_cycle_ended"] == 1)
            end
            child_events = run.events[findall(==(2), julia_actors)]
            cpp_child_events = filter(event -> event["axis_id"] == 2, expected["events"])
            @test length(child_events) == length(cpp_child_events) == 2
            @test getproperty.(child_events, :time) == getindex.(cpp_child_events, "time") == [0.75, 1.0]
            @test all(event -> event.realized === true, child_events)
            @test first(child_events).survived === true

            @test expected["branch_count"] == length(expected["branches"]) == 1
            cpp_branch = only(expected["branches"])
            child = axes[2]
            bearer = parent(child)
            @test symbol(bearer) == :Phytomer
            @test cpp_branch["axis_id"] == 2 && cpp_branch["parent_axis_id"] == 1
            @test child[:BearerAxisID] == node_id(axes[1])
            @test child[:BearerPhytomerID] == node_id(bearer)
            @test Replay.ancestor_axis(bearer) === axes[1]
            @test bearer[:LegacyAxisTestIndex] == cpp_branch["bearer_axis_test_index_zero_based"] + 1
            @test child[:BearerAxisInternodeIndex] == cpp_branch["bearer_axis_test_index_zero_based"] + 1
            @test child[:InitialPhysiologicalAge] == cpp_branch["physiological_age_initial"]
            @test child[:Nature] == cpp_branch["nature"]
            @test child[:BirthTime] == cpp_branch["birth_time"]
            @test child[:WhorlSlot] == cpp_branch["whorl_slot_one_based"]
            @test child[:WhorlSize] == cpp_branch["whorl_size"]
            @test child[:LateralProductionIndex] == cpp_branch["lateral_production_index_zero_based"] + 1
            @test first(child_events).time == cpp_branch["next_event_time"]
            for cpp_axis in expected["axes"]
                axis = axes[cpp_axis["axis_id"]]
                @test axis[:InitialPhysiologicalAge] == cpp_axis["physiological_age_initial"]
                @test axis[:Nature] == cpp_axis["nature"]
                if cpp_axis["axis_id"] == 1
                    # The initial Julia axis has no observed birth timestamp;
                    # do not silently replace an unavailable field with zero.
                    @test axis[:BirthTime] === nothing
                    @test cpp_axis["birth_time"] == 0
                else
                    @test axis[:BirthTime] == cpp_axis["birth_time"]
                end
                @test axis[:DevelopmentSiteCount] == cpp_axis["test_count"]
                @test axis[:PhytomerCount] == cpp_axis["realized_count"]
                gu_count = count(nodes) do node
                    symbol(node) == :GrowthUnit &&
                        get(MultiScaleTreeGraph.node_attributes(node), :PhysiologicalAge, nothing) !== nothing &&
                        Replay.ancestor_axis(node) === axis
                end
                @test gu_count == cpp_axis["growth_unit_count"]
            end
            summary = only(AMAPSim.summary_table(run.result))
            @test summary.axis_count == expected["final"]["axis_count"]
            @test summary.developed_internode_count == expected["final"]["realized_count"]
            @test summary.developed_growth_unit_count == expected["final"]["growth_unit_count"]
            @test sum(axis[:DevelopmentSiteCount] for axis in axes) == expected["final"]["test_count"]
            @test plant_status(run.result).processed_events == expected["event_count"]
            @test Replay.assert_consumed(run.rng) === run.rng

            if scenario["id"] == "cycle_tail_child_dies"
                # The C++ branch remains on the realized bearer after the
                # theoretical tail. Neither the tail nor its counts disappear.
                event = first(run.events)
                @test event.branch_position == cpp_branch["bearer_axis_test_index_zero_based"] == 0
                @test event.axis_test_count == cpp_branch["bearer_axis_test_count"] == 2
                @test event.cycle_tail_test_count == 1
                @test event.cycle_tail_survival_test_count == 1
                @test child[:BearerAxisInternodeIndex] == 1
                @test count(draw -> draw.role_code == 3, run.rng.draws) == 1
            end
        end
    end
    @test digest(authored) == input_sha
end

@testitem "Actual mixed replay cannot obtain its context from the expected tape" setup=[MixedReplayFixtures] begin
    using AMAPSim
    using .MixedReplayFixtures: Replay, caught

    root = joinpath(pkgdir(AMAPSim), "test", "fixtures", "mixed_replay")
    input = joinpath(root, "input.fpa")
    rows = Replay.read_tape(joinpath(root, "all_survive", "uniforms.txt"))
    for (change, field) in (((; axis_id=2), "axis_id"), ((; time=0.75), "time"))
        altered = copy(rows)
        altered[1] = merge(altered[1], change)
        error = caught(() -> Replay.replay_mixed_microplant(input, altered))
        @test error !== nothing
        @test error !== nothing && occursin("mixed replay divergence", sprint(showerror, error))
        @test error !== nothing && occursin(field, sprint(showerror, error))
    end
    short_error = caught(() -> Replay.replay_mixed_microplant(input, rows[1:end-1]))
    @test short_error !== nothing
    @test short_error !== nothing && occursin("mixed uniform tape exhausted", sprint(showerror, short_error))
    @test_throws ArgumentError Replay.replay_mixed_microplant(input, vcat(rows, [rows[end]]))
end
