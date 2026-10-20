@testmodule DeterministicReplayFixtures begin
    using AMAPSim
    using PlantSimEngine
    using SHA

    include(joinpath(pkgdir(AMAPSim), "dev", "deterministic_replay.jl"))
    const Replay = AMAPSimDeterministicReplay
    const MICROPLANT = joinpath(pkgdir(AMAPSim), "reference", "legacy", "cases",
                               "replay_microplant_survival.fpa")
    const MICROPLANT_SHA256 = "96148b3dce45bda31c44f0ab842b6c77f9f1e428866855e8e455a2f7c97e8118"

    digest(path) = bytes2hex(open(SHA.sha256, path))
    plant_status(result) = only(PlantSimEngine.model_objects(result.model; scale=:Plant)).status

    # Variants exist only in memory. The captured FPA and all older fixtures
    # remain unchanged; parameter provenance supplies the physical source line.
    function variant_parameters(overrides)
        parameters = AMAPSim.read_parameters(MICROPLANT)
        lines = split(read(MICROPLANT, String), '\n'; keepempty=true)
        for (parameter, value) in overrides(parameters)
            line = parameter.provenance.line
            lines[line] = parameter isa AMAPSim.ParameterSurface ?
                          "0 1 1 0 0 1 1 $value" : "0 1 1 $value"
        end
        return AMAPSim.read_parameters(IOBuffer(join(lines, "\n")); source="<replay-test-variant>")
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

@testitem "Uniform replay accepts only its declared law and consumes no hidden random source" setup=[DeterministicReplayFixtures] begin
    using AMAPSim
    using Distributions
    using Random
    using .DeterministicReplayFixtures: Replay

    rng = Replay.UniformTapeRNG([0.25, 0.75])
    @test rand(rng, Bernoulli(0.5)) == 1
    @test rand(rng, Bernoulli(0.5)) == 0
    @test rng.cursor == 3
    @test rng.draws == [
        (index=1, probability=0.5, uniform=0.25, result=true),
        (index=2, probability=0.5, uniform=0.75, result=false),
    ]
    @test Replay.assert_consumed(rng) === rng
    @test_throws ArgumentError rand(rng, Bernoulli(0.5))
    @test rng.cursor == 3
    @test length(rng.draws) == 2

    untouched = Replay.UniformTapeRNG([0.25])
    for request in (
        () -> rand(untouched),
        () -> rand(untouched, Float64),
        () -> rand(untouched, UInt64),
        () -> rand(untouched, Bernoulli(0.25)),
        () -> rand(untouched, Binomial(1, 0.5)),
        () -> rand(untouched, NegativeBinomial(1, 0.5)),
        () -> rand(untouched, Categorical([0.5, 0.5])),
        () -> rand(untouched, Geometric(0.5)),
    )
        @test_throws ArgumentError request()
        @test untouched.cursor == 1
        @test isempty(untouched.draws)
    end
    @test_throws ArgumentError Replay.assert_consumed(untouched)
    @test Replay.assert_consumed(Replay.UniformTapeRNG(Float64[])).cursor == 1

    # These are AMAPSim's actual degenerate-law shortcuts, not special cases
    # taught to the replay RNG: neither shortcut may reach rand(rng, law).
    empty_rng = Replay.UniformTapeRNG(Float64[])
    @test AMAPSim.sample_bernoulli(empty_rng, 0.0) === false
    @test AMAPSim.sample_bernoulli(empty_rng, 1.0) === true
    @test empty_rng.cursor == 1
    @test isempty(empty_rng.draws)
    @test Replay.assert_consumed(empty_rng) === empty_rng

    for invalid in ([NaN], [Inf], [-0.25], [1.0], [true], [false], [1//3])
        @test_throws ArgumentError Replay.UniformTapeRNG(invalid)
    end
    for invalid in (0.0, 1.0, NaN, Inf, true)
        @test_throws ArgumentError Replay.UniformTapeRNG([0.25]; probability=invalid)
    end
end

@testitem "Replay RNG copies isolate transactional cursors logs and tape storage" setup=[DeterministicReplayFixtures] begin
    using Distributions
    using Random
    using .DeterministicReplayFixtures: Replay

    input = [0.25, 0.75]
    original = Replay.UniformTapeRNG(input)
    input[1] = 0.75
    @test original.values == [0.25, 0.75]
    for duplicate in (copy(original), deepcopy(original))
        @test duplicate !== original
        @test duplicate.values !== original.values
        @test duplicate.draws !== original.draws
        @test rand(duplicate, Bernoulli(0.5)) == 1
        @test duplicate.cursor == 2
        @test original.cursor == 1
        @test isempty(original.draws)
        @test rand(duplicate, Bernoulli(0.5)) == 0
        @test Replay.assert_consumed(duplicate) === duplicate
    end
    @test rand(original, Bernoulli(0.5)) == 1
    committed = copy(original)
    @test committed.cursor == 2
    @test committed.draws == original.draws
    @test rand(committed, Bernoulli(0.5)) == 0
    @test length(original.draws) == 1
    @test original.cursor == 2
end

@testitem "Bernoulli tapes drive the actual one-dispatch survival microplant" setup=[DeterministicReplayFixtures] begin
    using AMAPSim
    using MultiScaleTreeGraph
    using .DeterministicReplayFixtures: Replay, MICROPLANT, MICROPLANT_SHA256, digest, plant_status

    @test digest(MICROPLANT) == MICROPLANT_SHA256
    for (uniform, survives) in ((0.25, true), (0.75, false))
        run = Replay.replay_microplant(MICROPLANT, [uniform])
        @test run.rng === plant_status(run.result).rng
        @test run.rng.cursor == 2
        @test run.rng.draws == [(index=1, probability=0.5, uniform, result=survives)]
        @test Replay.assert_consumed(run.rng) === run.rng
        @test run.result.requested_stage == 1
        @test plant_status(run.result).processed_events == 1
        event = only(run.events)
        @test event.time == 1.0
        @test event.realized === true
        @test event.survived === survives
        @test event.bud_died === !survives
        # Growth precedes testBudDeath: death cannot erase this realized organ.
        summary = only(AMAPSim.summary_table(run.result))
        @test summary.developed_internode_count == 1
        @test summary.developed_growth_unit_count == 1
        @test run.result.topology.bud[:State] == (survives ? "active" : "dead")
    end
    @test digest(MICROPLANT) == MICROPLANT_SHA256
end

@testitem "Actual microplant replay rejects short and surplus tapes and preserves deterministic endpoints" setup=[DeterministicReplayFixtures] begin
    using AMAPSim
    using .DeterministicReplayFixtures: Replay, MICROPLANT, MICROPLANT_SHA256, digest, variant_parameters, plant_status, caught

    short_error = caught(() -> Replay.replay_microplant(MICROPLANT, Float64[]))
    @test short_error !== nothing
    @test short_error !== nothing && occursin("uniform tape exhausted", sprint(showerror, short_error))
    @test_throws ArgumentError Replay.replay_microplant(MICROPLANT, [0.25, 0.75])
    @test_throws ArgumentError Replay.replay_microplant(MICROPLANT, [0.25]; stage=0)

    for probability in (0.0, 1.0)
        parameters = variant_parameters(p -> (p.axis.topology.survival_probability => probability,))
        run = Replay.replay_microplant(parameters, Float64[])
        @test isempty(run.rng.draws)
        @test run.rng.cursor == 1
        @test only(run.events).survived === (probability == 1.0)
        @test only(run.events).bud_died === (probability == 0.0)
        @test only(AMAPSim.summary_table(run.result)).developed_internode_count == 1
        @test plant_status(run.result).processed_events == 1
    end
    @test digest(MICROPLANT) == MICROPLANT_SHA256
end

@testitem "RNG factory is called before initialization and receives normalized per-plant seeds" setup=[DeterministicReplayFixtures] begin
    using AMAPSim
    using PlantSimEngine
    using Random
    using .DeterministicReplayFixtures: Replay, MICROPLANT, variant_parameters, plant_status, caught

    calls = UInt64[]
    result = AMAPSim.generate_plant(MICROPLANT; stage=0, seed=17,
        rng_factory=seed -> (push!(calls, seed); Replay.UniformTapeRNG(Float64[])))
    @test calls == UInt64[17]
    @test plant_status(result).rng isa Replay.UniformTapeRNG
    @test plant_status(result).rng.cursor == 1
    @test plant_status(result).processed_events == 0
    @test isempty(AMAPSim.event_table(result))

    # An unsupported stochastic residence law is requested by bud construction,
    # before advance_to!: installing the factory only after init cannot pass.
    initialization_parameters = variant_parameters(p -> (
        p.axis.differentiation.nondifferentiation_trial_count => 1.0,
        p.axis.differentiation.nondifferentiation_probability => 0.5,
        p.axis.differentiation.nondifferentiation_shift => 1.0,
    ))
    initialization_calls = UInt64[]
    initialization_error = caught(() -> AMAPSim.build_model(
        AMAPSim.build_initial_topology(initialization_parameters);
        parameters=initialization_parameters, development_increment=0.0, seed=19,
        rng_factory=seed -> (push!(initialization_calls, seed); Replay.UniformTapeRNG([0.25])),
    ))
    @test initialization_calls == UInt64[19]
    @test initialization_error !== nothing
    @test initialization_error !== nothing && occursin("unexpected distribution", sprint(showerror, initialization_error))

    @test_throws ArgumentError AMAPSim.generate_plant(MICROPLANT; stage=0, rng_factory=_ -> nothing)

    parameters = AMAPSim.read_parameters(MICROPLANT)
    first = AMAPSim.build_initial_topology(parameters; plant_index=1)
    second = AMAPSim.add_initial_plant!(first.scene, parameters; plant_index=2)
    plant_calls = UInt64[]
    model = AMAPSim.build_model([first, second]; parameters, development_increment=0.0, seed=23,
        rng_factory=seed -> (push!(plant_calls, seed); Xoshiro(seed)))
    @test sort(plant_calls) == UInt64[23, 24]
    plants = collect(PlantSimEngine.model_objects(model; scale=:Plant))
    @test length(plants) == 2
    @test plants[1].status.rng !== plants[2].status.rng
end

@testitem "Omitted RNG factory preserves ordinary generation events structure and random state" setup=[DeterministicReplayFixtures] begin
    using AMAPSim
    using Random
    using .DeterministicReplayFixtures: MICROPLANT, MICROPLANT_SHA256, digest, plant_status

    for seed in (1, 2)
        ordinary = AMAPSim.generate_plant(MICROPLANT; stage=1, seed)
        explicit_default = AMAPSim.generate_plant(MICROPLANT; stage=1, seed, rng_factory=Xoshiro)
        @test isequal(AMAPSim.topology_signature(ordinary), AMAPSim.topology_signature(explicit_default))
        @test isequal(AMAPSim.event_table(ordinary), AMAPSim.event_table(explicit_default))
        @test isequal(AMAPSim.summary_table(ordinary), AMAPSim.summary_table(explicit_default))
        @test plant_status(ordinary).processed_events == plant_status(explicit_default).processed_events
        @test rand(copy(plant_status(ordinary).rng)) == rand(copy(plant_status(explicit_default).rng))
    end
    @test digest(MICROPLANT) == MICROPLANT_SHA256
end

@testitem "The same retained uniform tapes reproduce independent C++ microplant observations" setup=[DeterministicReplayFixtures] begin
    using AMAPSim
    using TOML
    using .DeterministicReplayFixtures: Replay, MICROPLANT, MICROPLANT_SHA256, digest, plant_status

    fixture_root = joinpath(pkgdir(AMAPSim), "test", "fixtures", "deterministic_replay")
    index_path = joinpath(fixture_root, "index.toml")
    @test !islink(index_path)
    @test digest(index_path) == "0c5be17529ae7082ff24b858b283845da5f87612a69f29256773043788267954"
    index = TOML.parsefile(index_path)
    @test index["schema_version"] === 1
    @test index["kind"] == "deterministic_replay_reference"
    @test index["expected_data_origin"] == "native_cpp_uniform_replay_source"
    @test index["observation_contract"] == "post_growth_before_pruning_overload"
    @test index["geometry"] === false
    @test index["case_count"] == 2
    @test Set(row["id"] for row in index["cases"]) == Set(("u025", "u075"))
    @test length(index["cases"]) == 2

    # Only retained, hash-pinned files owned by the fixture or package are
    # opened. External capture paths are opaque provenance, never commands.
    function artifact(root, record)
        Set(keys(record)) == Set(("path", "sha256")) || throw(ArgumentError("unexpected replay artifact fields"))
        relative = record["path"]
        relative isa String && !isabspath(relative) && !occursin('\\', relative) ||
            throw(ArgumentError("replay artifact path must be relative"))
        parts = split(relative, '/')
        all(part -> !(part in ("", ".", "..")), parts) ||
            throw(ArgumentError("replay artifact path must be normalized"))
        occursin(r"^[0-9a-f]{64}$", record["sha256"]) || throw(ArgumentError("missing replay artifact pin"))
        path = realpath(root)
        for part in parts
            path = joinpath(path, part)
            islink(path) && throw(ArgumentError("symlinked replay artifact"))
        end
        isfile(path) || throw(ArgumentError("missing replay artifact"))
        @test digest(path) == record["sha256"]
        return path
    end

    input = artifact(fixture_root, index["input"])
    @test index["input"]["sha256"] == MICROPLANT_SHA256
    @test read(input) == read(MICROPLANT)
    provenance = index["provenance"]
    @test provenance["source_tree_sha256"] == "30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273"
    @test provenance["image_sha256"] == "sha256:7fdd5dc27e319623cb87a34be40eb4a6775933076fd1ae04e83966ddf02e7cf8"
    for key in ("source_tree_sha256", "instrumented_source_tree_sha256", "build_manifest_sha256", "binary_sha256")
        @test occursin(r"^[0-9a-f]{64}$", provenance[key])
    end
    for role in ("producer", "replay_header", "historical_producer", "historical_header")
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

            # Read the exact file consumed by C++; do not regenerate uniforms
            # from the seed or construct a tape from the expected outcomes.
            tape = parse.(Float64, split(read(paths["tape"], String)))
            uniform = expected["uniform"]
            @test length(tape) == uniform["provided"] == 1
            @test uniform["consumed"] == uniform["bernoulli_count"] == 1
            @test uniform["p"] == 0.5
            @test only(tape) == uniform["value"] == uniform["uniform_float"]
            run = Replay.replay_microplant(input, tape; stage=scenario["stage"], seed=scenario["seed"])
            @test run.rng === plant_status(run.result).rng
            @test run.rng.cursor - 1 == uniform["consumed"]
            @test length(run.rng.draws) == uniform["bernoulli_count"]
            draw = only(run.rng.draws)
            @test draw.index == 1
            @test draw.probability == uniform["p"]
            @test draw.uniform == uniform["value"]
            @test Int(draw.result) == uniform["result"]

            cpp_event = expected["event"]
            event = only(run.events)
            @test event.event_index == cpp_event["event_index"]
            @test event.time == cpp_event["time"]
            @test event.realized === cpp_event["realized"]
            @test event.survived === cpp_event["survived"]
            @test event.bud_died === cpp_event["bud_died"]
            # This is the documented post-growth observation point, before
            # pruning overloads the C++ field; no global DEATH enum is inferred.
            @test cpp_event["bud_died"] === (cpp_event["death_after_growth"] == 1)
            @test cpp_event["survived"] === (cpp_event["death_after_growth"] == 0)
            @test cpp_event["realized"] === (cpp_event["realized_after"] > cpp_event["realized_before"])
            summary = only(AMAPSim.summary_table(run.result))
            final = expected["final"]
            @test summary.axis_count == final["axis_count"]
            @test summary.developed_internode_count == final["realized_count"]
            @test summary.developed_growth_unit_count == final["growth_unit_count"]
            @test event.axis_test_count == final["test_count"]
            @test plant_status(run.result).processed_events == 1
            @test Replay.assert_consumed(run.rng) === run.rng
        end
    end
    @test digest(MICROPLANT) == MICROPLANT_SHA256
end
