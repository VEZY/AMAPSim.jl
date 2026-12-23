module CoffeeCarbonTests

using Test
using AMAPSim: event_table, growth_unit_timing
import PlantSimEngine as PSE
using Dates: Hour
using LinearAlgebra: norm
include(joinpath(@__DIR__, "..", "coffee_carbon.jl"))
const M = CoffeeCarbon

key(row) = (row.plant, row.organ_id)
bud(row) = (row.plant, row.bud_id)

function check_balances(run, reserves)
    for frame in run.frames
        @test allunique(key.(frame.leaves))
        @test allunique(bud.(frame.measurements))
        @test allunique(bud.(frame.growth))
        probes = Set(bud.(frame.measurements))
        @test all(g -> bud(g) in probes, frame.growth)
        @test all(frame.leaves) do leaf
            leaf.d > 0 && leaf.area_m2 > 0 && isfinite(leaf.Tₗ) && leaf.aPPFD >= 0 &&
                0 <= leaf.iterations < M.MAX_ITERATIONS &&
                isapprox(leaf.Rn, leaf.H + leaf.λE; atol=1e-6, rtol=1e-7) &&
                isapprox(leaf.carbon_step_gC, leaf.A * leaf.area_m2 * 3600 * 12e-6)
        end
        for b in frame.budgets
            i = b.plant
            expected = frame.step == 1 ? reserves[i] : run.frames[frame.step-1].budgets[i].reserve_gC
            @test b.opening_gC ≈ expected
            @test b.net_gC ≈ sum(r.carbon_step_gC for r in frame.leaves if r.plant == i)
            @test b.net_gC ≈ b.gain_gC - b.loss_gC
            @test b.reserve_gC >= 0
            @test b.opening_gC + b.gain_gC ≈ b.reserve_gC + b.construction_gC + b.loss_gC
            @test b.construction_gC ≈ 0.010 * b.new_internodes + 0.005 * b.new_leaves
        end
    end
    for (i, tree) in enumerate(run.plants)
        payments = M.account(tree).allocation_history
        @test allunique(r.intent_key for r in payments)
        events = event_table(tree)
        for symbol in (:Leaf, :Internode)
            @test count(row -> row.organ_symbol === symbol, events) ==
                count(row -> row.organ_symbol === symbol, payments)
        end
        @test sum(r.allocated_gC for r in payments) ≈
            sum(f.budgets[i].construction_gC for f in run.frames)
    end
end

@testset "Rubi carbon feedback in a common sky" begin
    @test_throws ArgumentError M.run_example(par=())
    @test_throws ArgumentError M.run_example(par=400.)
    @test_throws ArgumentError M.run_example(par=(NaN,))
    @test_throws ArgumentError M.run_example(reserves_gC=(-1., 0.))
    @test_throws ArgumentError M.run_example(reserves_gC=(0.,))
    @test_throws ErrorException M.exchange((iter=M.MAX_ITERATIONS,))
    @test_throws "negative net leaf exchange exhausts" M.run_example(
        par=(0.,), reserves_gC=(0.,), neighbour_x_m=nothing)

    reserves = (0.50, 0.50)
    control = M.run_example(par=(400., 400., 400., 0., 0., 400.), reserves_gC=reserves)
    check_balances(control, reserves)
    a, b, c, dark, _, lastframe = control.frames
    @test a.sampled_at == (1., 2.)
    @test lastframe.ages == (1.375, 2.375)
    @test all(x -> x.net_gC > 0, a.budgets)
    @test all(x -> x.net_gC < 0, dark.budgets)
    @test all(x -> iszero(x.aPPFD) && x.A < 0, dark.leaves)
    @test any(x -> x.sky_fraction > 0, dark.leaves)
    @test all(x -> iszero(x.par_total) && iszero(x.light_vector), dark.measurements)
    @test all(g -> g.angle == 0, dark.growth)
    @test any(g -> g.angle > 0 && g.factor < 1, b.growth)
    @test all(g -> norm(g.heading) ≈ 1, b.growth)
    @test length(Set(x.organ_id for x in a.leaves)) < length(a.leaves)
    # End-of-interval leaves are absent from this interval's carbon credit.
    @test length(setdiff(key.(b.leaves), key.(a.leaves))) == sum(x.new_leaves for x in a.budgets)
    @test length(b.leaves) > length(a.leaves)
    @test all(x -> x.new_leaves + x.new_internodes > 0, b.budgets)
    @test a.budgets[2].construction_gC ≈ 0.095

    # Same sky, different reserve on the young plant. Its neighbour cannot
    # pay for it. A later interval can fund a previously deferred organ.
    limited = M.run_example(par=(400., 400., 400.), reserves_gC=(0., 0.50))
    check_balances(limited, (0., 0.50))
    @test first(limited.frames).leaves == a.leaves
    @test limited.frames[2].budgets[2] == b.budgets[2]
    @test limited.frames[2].budgets[1].pending > 0
    @test limited.frames[2].budgets[1].construction_gC < b.budgets[1].construction_gC
    @test last(limited.frames).budgets[1].pending == 0
    @test last(limited.frames).budgets[1].construction_gC > 0
    # The same neighbour gets different light only after the young tree's
    # canopy diverges. Compare the same physical leaves in both simulations.
    neighbour(frame) = Dict(x.organ_id => x.aPPFD for x in frame.leaves if x.plant == 2)
    baseline, shaded = neighbour(c), neighbour(last(limited.frames))
    @test keys(baseline) == keys(shaded)
    @test any(id -> abs(baseline[id] - shaded[id]) > 1, keys(baseline))

    recovery = M.run_example(par=(15., 15., 400., 400.), reserves_gC=(0.01, 0.03))
    check_balances(recovery, (0.01, 0.03))
    @test any(f -> any(g -> g.birth <= f.sampled_at[g.plant], f.growth), recovery.frames)

    isolated = M.run_example(par=(400.,), reserves_gC=(0.50,), neighbour_x_m=nothing)
    @test only(first(isolated.frames).budgets).net_gC > first(a.budgets).net_gC
end

@testset "Thermal development of active Rubi axes" begin
    @test_throws ArgumentError M.thermal_profile(base_temperature_C=NaN)
    @test_throws ArgumentError M.thermal_profile(trunk=0.)
    @test_throws ArgumentError M.thermal_profile(primary=-1.)
    @test_throws ArgumentError M.thermal_profile(secondary=Inf)
    @test_throws ArgumentError M.run_example(temperature_C=[24.])
    profile = M.thermal_profile()
    @test_throws ArgumentError M.run_days([]; profile...)
    @test_throws ArgumentError M.run_days([20., NaN]; profile...)
    @test profile.clock.degree_days_per_stage == 2400.
    @test PSE.Authoring.validate_model(profile.clock; strict=true).valid
    @test PSE.process(profile.clock) == PSE.process(M.ACCELERATED_CLOCK)
    small = M.ThermalDevelopment(base_temperature_C=Float16(10), degree_days_per_stage=Float16(2400))
    @test small.degree_days_per_stage isa Float32
    @test_throws ArgumentError M.ThermalDevelopment(base_temperature_C=10., degree_days_per_stage=0.)

    # One daily forcing vs 24 hourly intervals at the same temperature.
    hourly = [(T=25., duration=Hour(1), duration_seconds=3600.) for _ in 1:24]
    timer = PSE.CompositeModel(profile.clock; environment=hourly)
    PSE.run!(timer; steps=24, outputs=:none)
    s = only(PSE.model_objects(timer)).status
    @test s.thermal_time_increment == 0.625
    @test M.timing(s).thermal_time == 15.
    cold = M.run_days([5., 10., 25.]; profile...)
    @test getproperty.(cold.days, :thermal_time) == [0., 0., M.timing(s).thermal_time]
    @test last(cold.days).stage == 15 / 2400
    @test isempty(event_table(cold.model))

    # 10/24 degree-days per hour is inexact in binary. The first trunk
    # emission must fall on hour 720, as it does on day 30.
    rows = fill((T=20., duration=Hour(1), duration_seconds=3600.), 720)
    timer = PSE.CompositeModel(profile.clock; environment=rows)
    sim = PSE.run!(timer; steps=0, outputs=:none)
    status = only(PSE.model_objects(timer)).status
    stage = 0.0
    for row in rows
        PSE.step!(sim)
        stage += status.development_increment
    end
    @test M.timing(status).thermal_time == 300.
    @test stage == 0.125

    warm = M.run_days(fill(25., 365); profile...)
    cool = M.run_days(fill(20., 365); profile...)
    @test warm.days[159].trunk == 7
    @test warm.days[160].trunk == 8
    @test warm.days[160].stage == 1.
    @test first(d.day for d in warm.days if d.trunk > 0) == 20
    @test first(d.day for d in cool.days if d.trunk > 0) == 30
    @test last(warm.days).trunk == 18
    @test last(cool.days).trunk == 12
    @test last(warm.days).thermal_time == 5475.
    @test last(warm.days).stage == 5475 / 2400
    @test (last(warm.days).primary, last(warm.days).secondary) == (110, 8)
    @test (last(cool.days).primary, last(cool.days).secondary) == (25, 0)

    # A clock is interchangeable without changing the botanical program.
    fixed = M.FixedDevelopmentRate(rate_per_second=15 / (2400 * 86400))
    control = M.run_days(fill(10., 365); clock=fixed, parameters=profile.parameters)
    @test isnothing(last(control.days).thermal_time)
    @test isequal(event_table(control.model), event_table(warm.model))

    interval(p, age) = p.clock.degree_days_per_stage *
        growth_unit_timing(p.parameters, age - 1).time_per_test
    primary = M.thermal_profile(primary=450.)
    secondary = M.thermal_profile(secondary=600.)
    for age in 1:4
        @test interval(primary, age) ≈ (age == 2 ? 450. : interval(profile, age))
        @test interval(secondary, age) ≈ (age == 3 ? 600. : interval(profile, age))
    end
    @test interval(profile, 1) == 300.
    slower = M.run_days(fill(25., 365); primary...)
    @test last(slower.days).trunk == last(warm.days).trunk
    @test 0 < last(slower.days).primary < last(warm.days).primary
    both = M.run_days(fill(25., 365); M.thermal_profile(primary=450., secondary=600.)...)
    @test (last(both.days).trunk, last(both.days).primary, last(both.days).secondary) == (18, 56, 0)
end

@testset "Carbon exchange continues when development stops" begin
    reserves = (0.50, 0.50)
    run = M.run_example(; M.thermal_profile()..., temperature_C=(9., 25., 25., 10.),
        reserves_gC=reserves)
    check_balances(run, reserves)
    a, b, c, d = run.frames
    @test a.ages == a.sampled_at == (1., 2.)
    @test all(x -> !iszero(x.net_gC), a.budgets)
    @test all(x -> iszero(x.construction_gC), a.budgets)
    @test b.forcing.T == 25.
    @test b.thermal_time_increment == 0.625
    @test c.thermal_time == 1.25
    @test c.ages == (1., 2.) .+ 1.25 / 2400
    @test d.sampled_at == d.ages == c.ages
    @test d.thermal_time == c.thermal_time

    # Accelerate the clock only for this payment test. Two warm hours reach
    # the same backlog as the limited control. A cold hour can still pay it.
    clock = M.ThermalDevelopment(base_temperature_C=10., degree_days_per_stage=10.)
    limited = M.run_example(; clock, par=(400., 400., 400.), temperature_C=(25., 25., 10.),
        reserves_gC=(0., 0.50))
    check_balances(limited, (0., 0.50))
    _, due, frozen = limited.frames
    @test due.budgets[1].pending > 0
    @test frozen.ages == due.ages
    @test frozen.budgets[1].construction_gC > 0
    @test frozen.budgets[1].pending == 0
end

end # module
