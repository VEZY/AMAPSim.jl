@testitem "Grouped attribute distributions share one draw and persist derived values" begin
    using Distributions: Uniform

    targets() = [
        Dict{Symbol,Any}(:pair => 1, :slot => 1, :centre => 0.2),
        Dict{Symbol,Any}(:pair => 1, :slot => 2, :centre => 0.2),
        Dict{Symbol,Any}(:pair => 2, :slot => 1, :centre => 1.1),
        Dict{Symbol,Any}(:pair => 2, :slot => 2, :centre => 1.1),
    ]

    pair_rule = AMAPSim.GroupedAttributeDistribution(
        (:PairResidual, :Azimuth),
        Uniform(-0.1, 0.1),
        target -> target[:pair];
        transform=(residual, target, _members) -> begin
            direction = target[:slot] == 1 ? -1.0 : 1.0
            return (
                PairResidual=residual,
                Azimuth=target[:centre] + direction * (pi / 2 + residual / 2),
            )
        end,
    )

    first = targets()
    AMAPSim.realize_grouped_attributes!(
        first,
        [pair_rule];
        seed=2026,
        stream=:pairs,
    )
    replay = targets()
    AMAPSim.realize_grouped_attributes!(
        replay,
        [pair_rule];
        seed=2026,
        stream=:pairs,
    )
    @test first == replay

    for pair in 1:2
        members = filter(target -> target[:pair] == pair, first)
        @test members[1][:PairResidual] == members[2][:PairResidual]
        @test members[2][:Azimuth] - members[1][:Azimuth] ≈
              pi + members[1][:PairResidual]
        @test (members[1][:Azimuth] + members[2][:Azimuth]) / 2 ≈
              members[1][:centre]
    end
    @test first[1][:PairResidual] != first[3][:PairResidual]
end

@testitem "Grouped attribute substreams and validation are stable" begin
    using Distributions: Uniform

    targets() = [
        Dict{Symbol,Any}(:group => 1),
        Dict{Symbol,Any}(:group => 1),
        Dict{Symbol,Any}(:group => 2),
    ]
    first_rule = AMAPSim.GroupedAttributeDistribution(
        :First,
        Uniform(0.0, 1.0),
        target -> target[:group],
    )
    second_rule = AMAPSim.GroupedAttributeDistribution(
        :Second,
        Uniform(0.0, 1.0),
        target -> target[:group],
    )

    baseline = targets()
    AMAPSim.realize_grouped_attributes!(
        baseline,
        [first_rule];
        seed=9,
        stream=:stable,
    )
    extended = targets()
    AMAPSim.realize_grouped_attributes!(
        extended,
        [first_rule, second_rule];
        seed=9,
        stream=:stable,
    )
    @test getindex.(baseline, :First) == getindex.(extended, :First)

    contextual = targets()
    contextual_rule = AMAPSim.GroupedAttributeDistribution(
        :GroupValue,
        (group, _members) -> group:group,
        target -> target[:group],
    )
    AMAPSim.realize_grouped_attributes!(
        contextual,
        [contextual_rule];
        seed=1,
        stream=:contextual,
    )
    @test getindex.(contextual, :GroupValue) == [1, 1, 2]

    @test_throws ArgumentError AMAPSim.GroupedAttributeDistribution(
        (:A, :B),
        Uniform(0.0, 1.0),
        _ -> 1,
    )
    @test_throws ArgumentError AMAPSim.GroupedAttributeDistribution(
        (:A, :A),
        Uniform(0.0, 1.0),
        _ -> 1;
        transform=(_value, _target, _members) -> (A=1,),
    )

    existing = [Dict{Symbol,Any}(:group => 1, :First => 3.0)]
    @test_throws ArgumentError AMAPSim.realize_grouped_attributes!(
        existing,
        [first_rule];
        seed=9,
        stream=:stable,
    )
    @test existing[1][:First] == 3.0

    incomplete_rule = AMAPSim.GroupedAttributeDistribution(
        (:A, :B),
        Uniform(0.0, 1.0),
        _ -> 1;
        transform=(_value, _target, _members) -> (A=1,),
    )
    incomplete = [Dict{Symbol,Any}(:group => 1)]
    @test_throws ArgumentError AMAPSim.realize_grouped_attributes!(
        incomplete,
        [incomplete_rule];
        seed=2,
        stream=:incomplete,
    )
    @test !haskey(incomplete[1], :A)
    @test !haskey(incomplete[1], :B)
end
