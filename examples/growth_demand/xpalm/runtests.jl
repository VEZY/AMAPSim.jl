module ThermalGrowthChecks

using Test
using AMAPSim
using PlantSimEngine
include("run.jl")
const E = ThermalGrowthExample
const A = E.Adapter

const result = @testset "XPalm daily clock and independently funded native organ growth" begin
    weather = E.daily_forcing()
    limited = E.run_example(weather)
    initial_reserve_gC = 10.0
    abundant = E.run_example(weather; allocation=A.SequentialGrowthAllocation(; initial_reserve_gC))
    days = limited.days

    @test limited.model isa CompositeModel
    @test getproperty.(days, :degree_days) == [0, 10, 10, 0, 0]
    @test getproperty.(days, :stage) ≈ [0, 0.5, 1, 1, 1]
    @test isempty(days[1].organs)
    @test !isempty(days[2].organs)
    @test all(iszero(o.realized_length) for o in days[3].organs)
    @test days[3].demand_gC > 0
    @test days[3].rng_draws == days[4].rng_draws == days[5].rng_draws

    # Follow the same leaf through partial and complete funding.
    partial = only(filter(o -> 0 < o.realized_length < o.potential_length, days[4].organs))
    closing = only(filter(o -> o.id == partial.id, days[5].organs))
    @test partial.role == :Leaf
    @test closing.realized_length ≈ partial.potential_length
    @test closing.mass_gDM > partial.mass_gDM
    @test (partial.realized_length / partial.potential_length)^2 ≈ partial.mass_gDM / closing.mass_gDM
    @test days[5].demand_gC ≈ days[4].demand_gC - days[4].spent_gC
    @test all(o -> o.realized_length ≈ o.potential_length, days[5].organs)
    @test days[5].spent_gC ≈ days[3].demand_gC

    # Recompute the final mass from dimensions read directly from the native plant in cm.
    final_plant = A.native_state(limited.model, :merisier).native.plant
    @test Set(o.role for o in days[5].organs) == Set((:Leaf, :Internode))
    for organ in days[5].organs
        native = final_plant.organs[organ.id]
        L, base, tip = Float64.((native.length, native.diameter_bottom, native.diameter_top))
        target_gDM = if organ.role == :Leaf
            0.005 * L * (0.378184 * base) / 2
        else
            0.5 * (pi / 12) * L * (base^2 + base * tip + tip^2)
        end
        @test organ.mass_gDM ≈ target_gDM
    end
    @test days[5].spent_gC ≈ 0.5 * sum(o.mass_gDM for o in days[5].organs)

    stem_control = E.run_example(weather[1:2];
        allocation=A.SequentialGrowthAllocation(; initial_reserve_gC=0.02))
    partial_stem = only(filter(o -> 0 < o.realized_length < o.potential_length,
        last(stem_control.days).organs))
    full_stem = only(filter(o -> o.id == partial_stem.id, abundant.days[2].organs))
    @test partial_stem.role == :Internode
    @test (partial_stem.realized_length / partial_stem.potential_length)^3 ≈
        partial_stem.mass_gDM / full_stem.mass_gDM

    potential(day) = [(o.id, o.potential_length) for o in day.organs]
    for (a, b, env) in zip(days, abundant.days, weather)
        @test potential(a) == potential(b)
        @test a.rng_draws == b.rng_draws
        @test a.spent_gC + a.reserve_gC ≈ env.cumulative_carbon_supply_gC
        @test b.spent_gC + b.reserve_gC ≈ initial_reserve_gC + env.cumulative_carbon_supply_gC
    end
    @test abundant.days[3].spent_gC > days[3].spent_gC
    left = A.native_state(limited.model, :merisier).native.plant
    right = A.native_state(abundant.model, :merisier).native.plant
    input = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
    reference = E.NativeAMAP.NativeModel(input; seed=1)
    E.NativeAMAP.advance_to!(reference, last(days).stage)
    topology(plant) = [(o.axis, o.site, o.rank) for o in plant.organs]
    @test topology(left) == topology(right) == topology(reference.plant)
    for name in fieldnames(typeof(left.rng))
        @test getfield(left.rng, name) == getfield(right.rng, name) == getfield(reference.plant.rng, name)
    end
    @test all(o -> o.potential_length == reference.plant.organs[o.id].length,
        last(days).organs)

    @test_throws ArgumentError A.ThermalTimeDevelopment(; degree_days_per_stage=0.0)
    @test_throws ArgumentError E.scenario([(duration_seconds=3600.0,)];
        degree_days_per_stage=20.0)
    invalid = Status((thermal_time_increment=-1.0, development_rate=0.0))
    @test_throws ArgumentError run!(A.ThermalTimeDevelopment(; degree_days_per_stage=20.0),
        invalid, (duration_seconds=86400.0,), nothing, nothing)
end

end
