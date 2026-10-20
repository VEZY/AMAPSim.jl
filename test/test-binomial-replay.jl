@testmodule BinomialReplayFixtures begin
    using AMAPSim
    using PlantSimEngine
    using SHA

    include(joinpath(pkgdir(AMAPSim), "dev", "binomial_replay.jl"))
    const Replay = AMAPSimBinomialReplay
    digest(path) = bytes2hex(open(SHA.sha256, path))
    plant_status(result) = only(PlantSimEngine.model_objects(result.model; scale=:Plant)).status

    function caught(f)
        try
            f()
            return nothing
        catch error
            return error
        end
    end
end

@testitem "Positive binomial replay consumes each declared legacy Bernoulli trial" setup=[BinomialReplayFixtures] begin
    using AMAPSim
    using Distributions
    using Random
    using .BinomialReplayFixtures: Replay

    # Fixed analytic trials, not expectations computed with another sampler.
    for (tape, results, total) in (
        ([0.75, 0.75], [false, false], 0),
        ([0.25, 0.75], [true, false], 1),
        ([0.75, 0.25], [false, true], 1),
        ([0.25, 0.25], [true, true], 2),
    )
        rng = Replay.BinomialTapeRNG(tape)
        @test rand(rng, Binomial(2, 0.5)) == total
        @test rng.cursor == 3
        @test length(rng.draws) == 2
        @test getproperty.(rng.draws, :index) == [1, 2]
        @test getproperty.(rng.draws, :probability) == [0.5, 0.5]
        @test getproperty.(rng.draws, :uniform) == tape
        @test getproperty.(rng.draws, :result) == results
        aggregate = only(rng.binomial_draws)
        @test aggregate.trials == 2
        @test aggregate.probability == 0.5
        @test aggregate.result == total
        @test aggregate.first_index == 1
        @test aggregate.last_index == 2
        @test Replay.assert_consumed(rng) === rng
    end

    # The historical comparison first rounds BOTH operands to C++ float.
    # prevfloat(.5) is below .5 in Float64 but becomes exactly .5 in Float32.
    boundary = Replay.BinomialTapeRNG([prevfloat(0.5), 0.5])
    @test rand(boundary, Binomial(2, 0.5)) == 0
    @test getproperty.(boundary.draws, :result) == [false, false]
    @test Replay.assert_consumed(boundary) === boundary

    # Exercise the actual AMAPSim binodec adapter: half-up trial rounding and
    # the configured shift surround the declared binomial draw.
    shifted = Replay.BinomialTapeRNG([0.25, 0.75])
    @test AMAPSim.sample_shifted_count(shifted, 1.5, 0.5, 3.0) == 4
    @test only(shifted.binomial_draws).trials == 2
    @test only(shifted.binomial_draws).result == 1
    @test Replay.assert_consumed(shifted) === shifted
end

@testitem "Binomial replay rejects unexpected laws incomplete tapes and hidden draws" setup=[BinomialReplayFixtures] begin
    using AMAPSim
    using Distributions
    using Random
    using .BinomialReplayFixtures: Replay

    untouched = Replay.BinomialTapeRNG([0.25, 0.75])
    for request in (
        () -> rand(untouched),
        () -> rand(untouched, Float64),
        () -> rand(untouched, UInt64),
        () -> rand(untouched, Binomial(1, 0.5)),
        () -> rand(untouched, Binomial(3, 0.5)),
        () -> rand(untouched, Binomial(2, 0.25)),
        () -> rand(untouched, Bernoulli(0.5)),
        () -> rand(untouched, NegativeBinomial(2, 0.5)),
        () -> rand(untouched, Categorical([0.5, 0.5])),
        () -> rand(untouched, Geometric(0.5)),
    )
        @test_throws ArgumentError request()
        @test untouched.cursor == 1
        @test isempty(untouched.draws)
        @test isempty(untouched.binomial_draws)
    end
    @test_throws ArgumentError Replay.assert_consumed(untouched)
    for tape in (Float64[], [0.25])
        short = Replay.BinomialTapeRNG(tape)
        @test_throws ArgumentError rand(short, Binomial(2, 0.5))
        @test short.cursor == 1
        @test isempty(short.draws)
        @test isempty(short.binomial_draws)
    end
    surplus = Replay.BinomialTapeRNG([0.25, 0.75, 0.25])
    @test rand(surplus, Binomial(2, 0.5)) == 1
    @test_throws ArgumentError Replay.assert_consumed(surplus)

    # Degenerate AMAPSim laws bypass the validation RNG, as in the source.
    empty_rng = Replay.BinomialTapeRNG(Float64[])
    @test AMAPSim.sample_binomial(empty_rng, 0, 0.5) == 0
    @test AMAPSim.sample_binomial(empty_rng, 2, 0.0) == 0
    @test AMAPSim.sample_binomial(empty_rng, 2, 1.0) == 2
    @test isempty(empty_rng.draws)
    @test isempty(empty_rng.binomial_draws)
    @test Replay.assert_consumed(empty_rng) === empty_rng

    for invalid in ([NaN], [Inf], [-0.25], [1.0], [true], [false], [1//3])
        @test_throws ArgumentError Replay.BinomialTapeRNG(invalid)
    end
    for invalid in (0, -1, 2.0, true)
        @test_throws ArgumentError Replay.BinomialTapeRNG([0.25, 0.75]; trials=invalid)
    end
    for invalid in (0.0, 1.0, NaN, Inf, true, 1.0e-50, prevfloat(1.0))
        @test_throws ArgumentError Replay.BinomialTapeRNG([0.25, 0.75]; probability=invalid)
    end
end

@testitem "Binomial replay copies isolate tape cursor trial and aggregate logs" setup=[BinomialReplayFixtures] begin
    using Distributions
    using Random
    using .BinomialReplayFixtures: Replay

    input = [0.25, 0.75, 0.25, 0.25]
    original = Replay.BinomialTapeRNG(input)
    input[1] = 0.75
    @test original.values == [0.25, 0.75, 0.25, 0.25]
    @test rand(original, Binomial(2, 0.5)) == 1
    @test original.cursor == 3
    for duplicate in (copy(original), deepcopy(original))
        @test duplicate !== original
        @test duplicate.values !== original.values
        @test duplicate.draws !== original.draws
        @test duplicate.binomial_draws !== original.binomial_draws
        @test duplicate.draws == original.draws
        @test duplicate.binomial_draws == original.binomial_draws
        @test rand(duplicate, Binomial(2, 0.5)) == 2
        @test duplicate.cursor == 5
        @test last(duplicate.binomial_draws).first_index == 3
        @test Replay.assert_consumed(duplicate) === duplicate
        @test original.cursor == 3
        @test length(original.draws) == 2
        @test length(original.binomial_draws) == 1
    end
end

@testitem "Shared binomial tapes reproduce independent C++ preformation branches and their bearers" setup=[BinomialReplayFixtures] begin
    using AMAPSim
    using MultiScaleTreeGraph
    using TOML
    using .BinomialReplayFixtures: Replay, digest, plant_status

    fixture_root = joinpath(pkgdir(AMAPSim), "test", "fixtures", "binomial_replay")
    index_path = joinpath(fixture_root, "index.toml")
    @test !islink(index_path)
    @test digest(index_path) == "bfad1d1345a0329fccf104a9bf0b97f242fddd67cf5bf18f1307a8484be1d7a6"
    index = TOML.parsefile(index_path)
    @test index["schema_version"] === 1
    @test index["kind"] == "binomial_replay_reference"
    @test index["expected_data_origin"] == "native_cpp_binomial_replay_source"
    @test index["observation_contract"] == "post_growth_before_pruning_overload"
    @test index["geometry"] === false
    @test index["case_count"] == length(index["cases"]) == 3
    @test Set(row["id"] for row in index["cases"]) == Set(("success0", "success1", "success2"))

    function artifact(root, record)
        Set(keys(record)) == Set(("path", "sha256")) || throw(ArgumentError("unexpected binomial artifact fields"))
        relative = record["path"]
        relative isa String && !isabspath(relative) && !occursin('\\', relative) ||
            throw(ArgumentError("binomial artifact path must be relative"))
        parts = split(relative, '/')
        all(part -> !(part in ("", ".", "..")), parts) ||
            throw(ArgumentError("binomial artifact path must be normalized"))
        occursin(r"^[0-9a-f]{64}$", record["sha256"]) || throw(ArgumentError("missing binomial artifact pin"))
        path = realpath(root)
        for part in parts
            path = joinpath(path, part)
            islink(path) && throw(ArgumentError("symlinked binomial artifact"))
        end
        isfile(path) || throw(ArgumentError("missing binomial artifact"))
        @test digest(path) == record["sha256"]
        return path
    end

    input = artifact(fixture_root, index["input"])
    authored_input = joinpath(pkgdir(AMAPSim), "reference", "legacy", "cases", "replay_microplant_branching.fpa")
    input_sha = "5b8bb5104428cf9cd49cd0115961283d11c1c3432abfc318ecb7f20d93435120"
    @test index["input"]["sha256"] == input_sha
    @test digest(authored_input) == input_sha
    @test read(input) == read(authored_input)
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
            @test expected["stage"] == scenario["stage"] == 1
            @test expected["seed"] == scenario["seed"] == 1
            origin = expected["provenance"]
            @test origin["expected_data_origin"] == index["expected_data_origin"]
            @test origin["observation_contract"] == index["observation_contract"]
            @test origin["input_sha256"] == index["input"]["sha256"]
            @test origin["raw_sha256"] == scenario["raw"]["sha256"]
            @test origin["capture_manifest_sha256"] == scenario["capture_manifest"]["sha256"]
            @test origin["uniform_tape_sha256"] == scenario["tape"]["sha256"]

            # The exact files consumed by C++ are the Julia input; neither
            # seed-generated uniforms nor expected successes construct the tape.
            tape = parse.(Float64, split(read(paths["tape"], String)))
            run = Replay.replay_branching_microplant(input, tape; stage=scenario["stage"], seed=scenario["seed"])
            @test run.rng === plant_status(run.result).rng
            @test length(tape) == expected["uniform"]["provided"] == 2
            @test run.rng.cursor - 1 == expected["uniform"]["consumed"] == 2
            @test length(run.rng.draws) == expected["uniform"]["trial_count"] == length(expected["trials"])
            @test length(run.rng.binomial_draws) == expected["uniform"]["binomial_count"] == 1
            aggregate = only(run.rng.binomial_draws)
            cpp_binomial = expected["binomial"]
            @test aggregate.trials == cpp_binomial["rounded_n"] == cpp_binomial["n"] == 2
            @test aggregate.probability == cpp_binomial["p"] == 0.5
            @test cpp_binomial["d"] == 0
            @test aggregate.result == cpp_binomial["result"] == cpp_binomial["success_count"]
            @test aggregate.first_index == 1
            @test aggregate.last_index == 2
            for (draw, cpp_trial) in zip(run.rng.draws, expected["trials"])
                @test draw.index == cpp_trial["trial_index"]
                @test draw.uniform == cpp_trial["value"]
                @test Float32(draw.uniform) == cpp_trial["uniform_float"]
                @test draw.probability == cpp_trial["p"]
                @test Int(draw.result) == cpp_trial["result"]
            end

            @test length(run.events) == expected["event_count"] == length(expected["events"])
            for (event, cpp_event) in zip(run.events, expected["events"])
                @test event.event_index == cpp_event["event_index"]
                @test event.time == cpp_event["time"]
                @test event.realized === cpp_event["realized"]
                @test event.survived === cpp_event["survived"]
                @test event.bud_died === cpp_event["bud_died"]
                @test event.growth_unit_index == cpp_event["growth_unit_index_zero_based"] + 1
                @test event.cycle_index == cpp_event["cycle_index_zero_based"] + 1
                # Main-site rank precedes the mortality tail; post-tail index
                # and the number of tests are separate source observations.
                @test event.growth_unit_test_index == cpp_event["main_growth_unit_test_index_zero_based"] + 1
                @test event.completed_growth_unit_test_count == cpp_event["completed_growth_unit_test_count"]
                @test event.axis_test_count == cpp_event["axis_test_count"]
                @test event.cycle_ended === (cpp_event["intrinsic_cycle_ended"] == 1)
            end

            by_id = Dict(node_id(node) => node for node in traverse(run.result.topology.scene, identity))
            created_axes = Int[]
            bud_by_axis = Dict{Int,UInt64}()
            event_by_axis = Dict{Int,Any}()
            for event in run.events
                for (axis_id, bud_id) in zip(event.immediate_branch_axis_ids, event.immediate_branch_bud_ids)
                    push!(created_axes, axis_id)
                    bud_by_axis[axis_id] = UInt64(bud_id)
                    event_by_axis[axis_id] = event
                end
            end
            @test length(created_axes) == expected["branch_count"] == length(expected["branches"])
            @test length(created_axes) == aggregate.result
            for (rank, (axis_id, cpp_branch)) in enumerate(zip(created_axes, expected["branches"]))
                child = by_id[axis_id]
                bearer = parent(child)
                @test symbol(child) == :Axis
                @test symbol(bearer) == :Phytomer
                @test cpp_branch["axis_id"] == rank + 1
                @test cpp_branch["parent_axis_id"] == 1
                @test child[:BranchingType] == "immediate"
                @test child[:Nature] == cpp_branch["nature"]
                @test child[:InitialPhysiologicalAge] == cpp_branch["physiological_age_initial"]
                @test child[:BirthTime] == cpp_branch["birth_time"]
                @test event_by_axis[axis_id].time == cpp_branch["time"]
                @test child[:LateralProductionIndex] == cpp_branch["lateral_production_index_zero_based"] + 1
                @test child[:WhorlSlot] == cpp_branch["whorl_slot_one_based"]
                @test child[:WhorlSize] == cpp_branch["whorl_size"]
                @test child[:BearerAxisID] == node_id(run.result.topology.axis)
                @test child[:BearerPhytomerID] == node_id(bearer)
                @test bearer[:LegacyAxisTestIndex] == cpp_branch["bearer_axis_test_index_zero_based"] + 1
                @test child[:BearerAxisInternodeIndex] == cpp_branch["bearer_axis_test_index_zero_based"] + 1
                @test event_by_axis[axis_id].axis_test_count == cpp_branch["bearer_axis_test_count"]
                ancestor = parent(bearer)
                while ancestor !== nothing && symbol(ancestor) != :Axis
                    ancestor = parent(ancestor)
                end
                @test ancestor === run.result.topology.axis
                scheduled = only(event for event in values(plant_status(run.result).event_queue.events)
                                 if event.bud_id == bud_by_axis[axis_id])
                @test scheduled.time == cpp_branch["next_event_time"]
            end
            summary = only(AMAPSim.summary_table(run.result))
            final = expected["final"]
            @test summary.axis_count == final["axis_count"]
            @test summary.developed_internode_count == final["realized_count"]
            @test summary.developed_growth_unit_count == final["growth_unit_count"]
            @test last(run.events).axis_test_count == final["test_count"]
            @test plant_status(run.result).processed_events == expected["event_count"]
            @test Replay.assert_consumed(run.rng) === run.rng
        end
    end
    @test digest(authored_input) == input_sha
end

@testitem "Actual preformation microplant rejects missing and surplus binomial tape entries" setup=[BinomialReplayFixtures] begin
    using AMAPSim
    using .BinomialReplayFixtures: Replay, caught

    input = joinpath(pkgdir(AMAPSim), "test", "fixtures", "binomial_replay", "input.fpa")
    for tape in (Float64[], [0.25])
        error = caught(() -> Replay.replay_branching_microplant(input, tape))
        @test error !== nothing
        @test error !== nothing && occursin("uniform tape exhausted", sprint(showerror, error))
    end
    @test_throws ArgumentError Replay.replay_branching_microplant(input, [0.25, 0.75, 0.25])
    @test_throws ArgumentError Replay.replay_branching_microplant(input, [0.25, 0.75]; stage=0)
end
