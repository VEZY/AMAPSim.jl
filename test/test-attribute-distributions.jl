@testitem "Attribute distributions use independent reproducible AMAPSim streams" begin
    using Random: rand

    rules = [
        AMAPSim.AttributeDistribution(:Present, AMAPSim.Bernoulli(0.7)),
        AMAPSim.AttributeDistribution(
            :Category,
            target -> AMAPSim.Categorical(target[:weights]),
        ),
    ]
    first_targets = [Dict{Symbol,Any}(:weights => [0.2, 0.8]) for _ in 1:8]
    second_targets = deepcopy(first_targets)

    AMAPSim.realize_attributes!(
        first_targets,
        rules;
        seed=2026,
        stream=:leaf_traits,
    )
    AMAPSim.realize_attributes!(
        second_targets,
        rules;
        seed=2026,
        stream=:leaf_traits,
    )

    @test first_targets == second_targets
    @test all(target -> target[:Present] isa Bool, first_targets)
    @test all(target -> target[:Category] in (1, 2), first_targets)

    presence_only = [Dict{Symbol,Any}(:weights => [0.2, 0.8]) for _ in 1:8]
    AMAPSim.realize_attributes!(
        presence_only,
        rules[1:1];
        seed=2026,
        stream=:leaf_traits,
    )
    @test getindex.(presence_only, :Present) == getindex.(first_targets, :Present)

    different_stream = [Dict{Symbol,Any}(:weights => [0.2, 0.8]) for _ in 1:8]
    AMAPSim.realize_attributes!(
        different_stream,
        rules;
        seed=2026,
        stream=:branch_traits,
    )
    @test first_targets != different_stream

    botanical_rng = AMAPSim.stochastic_stream(2026, :botanical_events)
    first_draw = rand(botanical_rng)
    AMAPSim.realize_attributes!(
        [Dict{Symbol,Any}(:weights => [1.0, 0.0])],
        rules;
        seed=2026,
        stream=:unrelated_traits,
    )
    @test rand(AMAPSim.stochastic_stream(2026, :botanical_events)) == first_draw

    @test_throws ArgumentError AMAPSim.realize_attributes!(
        first_targets,
        rules;
        seed=2026,
        stream=:leaf_traits,
    )
    @test_throws DomainError AMAPSim.stochastic_stream(-1, :traits)
    @test_throws ArgumentError AMAPSim.stochastic_stream(1, "")
    @test_throws ArgumentError AMAPSim.realize_attributes!(
        [Dict{Symbol,Any}()],
        [rules[1], rules[1]];
        seed=1,
        stream=:duplicate,
    )
end
