module CoffeeCarbonTests

using Test
using AMAPSim: event_table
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

end # module
