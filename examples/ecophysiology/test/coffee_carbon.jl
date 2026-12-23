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

function check_balances(run, reserves; construction=nothing, wood=nothing)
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
            @test b.construction_gC ≈ b.birth_gC + b.expansion_gC
            @test b.expansion_gC ≈ b.leaf_expansion_gC + b.wood_expansion_gC atol=1e-12
            @test b.expansion_gC <= b.expansion_demand_gC + 1e-12
            wood_birth = isnothing(wood) ? 0.010 : M.wood_cost_gC(wood, M.EMERGENCE_CM3)
            if isnothing(wood)
                @test iszero(b.wood_expansion_gC) && isempty(frame.wood_growth)
            end
            if isnothing(construction)
                @test b.birth_gC ≈ wood_birth * b.new_internodes + 0.005 * b.new_leaves atol=1e-12
                @test iszero(b.leaf_expansion_gC) && isempty(frame.leaf_growth)
            else
                rows = filter(r -> r.plant == i, frame.leaf_growth)
                @test allunique(key.(rows))
                @test count(r -> r.opening_cm2 == 0, rows) == b.new_leaves
                @test wood_birth * b.new_internodes + sum(r -> r.emergence_gC, rows; init=0.) ≈ b.birth_gC atol=1e-12
                @test sum(r -> r.expansion_gC, rows; init=0.) ≈ b.leaf_expansion_gC atol=1e-12
                @test all(rows) do r
                    mass = (r.area_cm2 - r.opening_cm2) / 10_000 * 1000 / construction.sla_m2_kg
                    0 <= r.opening_cm2 <= r.area_cm2 <= r.potential_cm2 &&
                        r.dry_mass_increment_g ≈ mass &&
                        isapprox(r.emergence_gC + r.expansion_gC, mass * construction.cost_gC_gDM; atol=1e-12)
                end
            end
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
            sum(f.budgets[i].birth_gC for f in run.frames)
        @test M.account(tree).spent_expansion_gC ≈ sum(f.budgets[i].expansion_gC for f in run.frames)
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

@testset "Construction per square centimetre of Rubi blade" begin
    @test_throws ArgumentError M.LeafConstruction(sla_m2_kg=0.)
    @test_throws ArgumentError M.LeafConstruction(cost_gC_gDM=Inf)
    @test_throws ArgumentError M.LeafConstruction(sla_m2_kg=true)
    price = M.LeafConstruction()
    @test iszero(M.leaf_cost_gC(price, 0.))
    @test_throws DomainError M.leaf_cost_gC(price, -1.)
    @test_throws ArgumentError M.leaf_cost_gC(price, NaN)
    @test_throws ArgumentError M.leaf_cost_gC(price, Inf)
    @test M.dry_mass_g(price, 10_000.) ≈ 1000 / 10.9
    @test M.leaf_cost_gC(price, 109.) ≈ 0.536
    rubi = M.LeafConstruction(sla_m2_kg=9.6)
    @test M.leaf_cost_gC(rubi, 96.) ≈ 0.536
    @test M.leaf_cost_gC(price, M.Rubi.rubi_leaf_area_cm2(10.)) ≈ 35.286 * 0.1 / 10.9 * 0.536

    funded = M.run_example(; leaf_construction=price, reserves_gC=(10., 10.))
    control = M.run_example(; reserves_gC=(10., 10.))
    limited = M.run_example(; leaf_construction=price)
    check_balances(funded, (10., 10.); construction=price)
    check_balances(limited, (0.04, 0.04); construction=price)
    @test all(f.leaves == c.leaves for (f,c) in zip(funded.frames, control.frames))
    @test all(r.area_cm2 == r.potential_cm2 for f in funded.frames for r in f.leaf_growth)
    @test any(b.pending > 0 for f in limited.frames for b in f.budgets)
    @test first(limited.frames).leaves == first(funded.frames).leaves
    @test limited.frames[2].leaves != funded.frames[2].leaves
    first_budget = first(limited.frames).budgets[1]
    @test 0 < first_budget.expansion_gC < first_budget.expansion_demand_gC
    @test iszero(first_budget.reserve_gC)
    @test all(first(limited.frames).leaf_growth) do r
        b = first(limited.frames).budgets[r.plant]
        isapprox(r.expansion_gC, r.demand_gC * b.expansion_gC / b.expansion_demand_gC; atol=1e-12)
    end

    for run in (limited, funded)
        areas = Dict{Tuple{Int,Int},Float64}()
        opening = empty(areas)
        for frame in run.frames, r in frame.leaf_growth
            id = key(r)
            get!(opening, id, r.opening_cm2)
            @test get(areas, id, r.opening_cm2) == r.opening_cm2
            areas[id] = r.area_cm2
        end
        for (i, tree) in enumerate(run.plants)
            # End-to-end check from the MTG, including pre-existing leaves
            # and leaves whose botanical birth predates their payment.
            area_added = 0.
            for leaf in M.Rubi._coffee_leaves(tree)
                id = (i, M.MTG.node_id(leaf))
                area = leaf[:EstimatedLeafAreaCm2]
                area_added += area - get(opening, id, area)
                @test area ≈ M.Rubi.rubi_leaf_area_cm2(leaf[:LeafBladeLength])
                @test area == get(areas, id, area)
                @test leaf[:Length] ≈ leaf[:PetioleLength] + leaf[:LeafBladeLength]
                status = PSE.model_status(tree.model, leaf)
                @test status.Length == leaf[:Length] && status.Width == leaf[:Width]
            end
            births = sum(r.allocated_gC for r in M.account(tree).allocation_history if r.organ_symbol == :Leaf)
            @test M.account(tree).spent_expansion_gC + births ≈ M.leaf_cost_gC(price, area_added)
        end
    end
end

@testset "Thermal development, repeated settlement and leaf fall" begin
    price = M.LeafConstruction(sla_m2_kg=9.6)
    run = M.run_example(; M.thermal_profile()..., leaf_construction=price,
        neighbour_x_m=nothing, reserves_gC=(1.,), par=(400., 400.), temperature_C=(9., 25.))
    check_balances(run, (1.,); construction=price)
    cold, warm = run.frames
    @test isempty(cold.leaf_growth)
    @test iszero(only(cold.budgets).construction_gC)
    @test only(warm.budgets).expansion_gC > 0
    @test iszero(only(warm.budgets).birth_gC)
    tree = only(run.plants)
    allocator = M.PhotosyntheticReserveAllocation(initial_reserve_gC=1.)
    before = M.account(tree).remaining_carbon_gC
    rows = NamedTuple[]
    M.expand_leaves!(rows, tree, 1, only(warm.ages), price, allocator)
    @test isempty(rows)
    @test M.account(tree).remaining_carbon_gC == before
    # Advance only the leaf lifecycle until all original leaves have fallen.
    leaves = M.Rubi._coffee_leaves(tree)
    opening = [leaf[:EstimatedLeafAreaCm2] for leaf in leaves]
    M.expand_leaves!(rows, tree, 1, 7., price, allocator)
    @test isempty(rows)
    @test all(leaf[:OrganState] === :abscised for leaf in leaves)
    M.C.place!(tree)
    @test all(leaf -> !M.PG.has_geometry(leaf), leaves)
    @test opening == [leaf[:EstimatedLeafAreaCm2] for leaf in leaves]
    @test M.account(tree).remaining_carbon_gC == before
end

@testset "An unfunded blade can catch up once without another birth" begin
    allocator = M.PhotosyntheticReserveAllocation(initial_reserve_gC=0.)
    price = M.LeafConstruction()
    tree = M.establish(1, 0., allocator, M.Rubi.coffee_parameters(), price)
    target = 1 + M.C.DT
    # This first interval on the young tree has expansion but no organ births.
    # Control supply independently of light and hold developmental time fixed.
    function settle(gain)
        sample = (leaves=[(plant=1, carbon_step_gC=gain)], measurements=NamedTuple[])
        M.grow!(tree, 1, target, sample, 0., false, price, allocator)
    end
    waiting = settle(0.)
    @test waiting.budget.expansion_demand_gC > 0
    @test all(r -> r.opening_cm2 == r.area_cm2, waiting.leaf_growth)
    funded = settle(1.)
    @test funded.budget.expansion_gC ≈ waiting.budget.expansion_demand_gC
    @test all(r -> r.area_cm2 == r.potential_cm2, funded.leaf_growth)
    again = settle(0.)
    @test isempty(again.leaf_growth)
    @test iszero(again.budget.construction_gC)
    @test again.budget.reserve_gC == funded.budget.reserve_gC
    @test M.account(tree).spent_carbon_gC == 0.
    @test M.account(tree).spent_expansion_gC + again.budget.reserve_gC ≈ 1.
end

# Read the geometry returned to the user independently of the cost code.
function placed_wood(tree)
    rows = filter(r -> r.organ_symbol == :Internode, M.AMAPSim.geometry_table(tree))
    return Dict(r.organ_id => r for r in rows)
end
function measured_volume(r)
    a, b = r.base_width / 2, r.top_width / 2
    return π * r.model_length * (a^2 + a*b + b^2) / 3
end

function check_wood(run, initial, wood)
    for (i, tree) in enumerate(run.plants)
        stock = Dict(id => measured_volume(r) for (id, r) in initial[i])
        start = sum(values(stock))
        for frame in run.frames
            rows = filter(r -> r.plant == i, frame.wood_growth)
            b = frame.budgets[i]
            @test allunique(key.(rows))
            @test count(r -> iszero(r.opening_volume_cm3), rows) == b.new_internodes
            @test sum(r -> r.expansion_gC, rows; init=0.) ≈ b.wood_expansion_gC atol=1e-12
            for r in rows
                @test r.opening_volume_cm3 ≈ get(stock, r.organ_id, 0.) atol=1e-12
                @test r.opening_volume_cm3 <= r.volume_cm3 <= r.potential_volume_cm3 + 1e-12
                stock[r.organ_id] = r.volume_cm3
                mass = (r.volume_cm3 - r.opening_volume_cm3) * wood.density_g_cm3
                @test r.dry_mass_increment_g ≈ mass
                @test r.structural_gC ≈ mass * wood.carbon_fraction
                @test r.respiration_gC ≈ r.structural_gC * (wood.growth_multiplier - 1)
                @test r.emergence_gC + r.expansion_gC ≈ r.structural_gC + r.respiration_gC atol=1e-12
            end
        end
        placed = placed_wood(tree)
        @test keys(placed) == keys(stock)
        for (id, r) in placed
            @test stock[id] ≈ measured_volume(r)
            n = M.MTG.get_node(tree.topology.scene, id)
            status = PSE.model_status(tree.model, n)
            @test status.Length == r.model_length
            @test status.Width == status.Thickness == n[:PipeModelDiameter] == r.top_width
            @test n[:PipeModelCrossSectionArea] ≈ π * (r.top_width / 2)^2
            if r.axis_internode_index == 1
                @test r.top_width == r.base_width
            end
        end
        births = sum(r.allocated_gC for r in M.account(tree).allocation_history if r.organ_symbol == :Internode)
        spent = births + sum(f.budgets[i].wood_expansion_gC for f in run.frames)
        added = sum(measured_volume, values(placed)) - start
        @test spent ≈ added * wood.density_g_cm3 * wood.carbon_fraction * wood.growth_multiplier atol=1e-11
        inventory = M.wood_inventory(tree, wood)
        @test inventory.internodes == length(placed)
        @test inventory.volume_cm3 ≈ start + added
        @test inventory.dry_mass_g ≈ (start + added) * wood.density_g_cm3
        @test 0 < inventory.primary_dry_mass_g < inventory.dry_mass_g
        @test inventory.primary_dry_mass_g ≈ inventory.primary_volume_cm3 * wood.density_g_cm3
    end
end

@testset "Carbon per cubic centimetre of Rubi wood" begin
    @test_throws ArgumentError M.WoodConstruction(density_g_cm3=0.)
    @test_throws ArgumentError M.WoodConstruction(density_g_cm3=NaN)
    @test_throws ArgumentError M.WoodConstruction(carbon_fraction=1.1)
    @test_throws ArgumentError M.WoodConstruction(carbon_fraction=true)
    @test_throws ArgumentError M.WoodConstruction(growth_multiplier=0.95)
    @test_throws ArgumentError M.WoodConstruction(growth_multiplier=Inf)
    wood = M.WoodConstruction()
    @test_throws DomainError M.wood_cost_gC(wood, -1.)
    @test_throws ArgumentError M.wood_cost_gC(wood, Inf)
    @test M.volume_cm3(3., 2., 2.) ≈ 3π
    @test M.volume_cm3(3., 4., 2.) ≈ 7π
    @test M.wood_cost_gC(wood, 1.) ≈ 0.608 * 0.4911 * 1.20
    @test M.wood_cost_gC(M.WoodConstruction(growth_multiplier=1.), 1.) ≈ 0.608 * 0.4911

    leaf = M.LeafConstruction()
    initial = ntuple(i -> placed_wood(M.establish(i, (i-1)*0.20,
        M.PhotosyntheticReserveAllocation(initial_reserve_gC=0.0),
        M.Rubi.coffee_parameters(), leaf, wood)), 2)
    full = M.run_example(; leaf_construction=leaf, wood_construction=wood, reserves_gC=(100., 100.))
    fixed = M.run_example(; reserves_gC=(100., 100.))
    limited = M.run_example(; leaf_construction=leaf, wood_construction=wood)
    wood_only = M.run_example(; wood_construction=wood)
    check_balances(full, (100., 100.); construction=leaf, wood)
    check_balances(limited, (0.04, 0.04); construction=leaf, wood)
    check_balances(wood_only, (0.04, 0.04); wood)
    for run in (full, limited, wood_only)
        check_wood(run, initial, wood)
    end
    @test all(f.leaves == c.leaves for (f,c) in zip(full.frames, fixed.frames))
    @test all(placed_wood(a) == placed_wood(b) for (a,b) in zip(full.plants, fixed.plants))
    @test all(r.volume_cm3 == r.potential_volume_cm3 for f in full.frames for r in f.wood_growth)
    @test any(r.base_cm != r.tip_cm for f in full.frames for r in f.wood_growth)
    @test first(limited.frames).leaves == first(full.frames).leaves
    @test limited.frames[2].leaves != full.frames[2].leaves
    b = first(limited.frames).budgets[1]
    @test b.new_internodes == 0
    @test b.leaf_expansion_gC > 0 && b.wood_expansion_gC > 0
    @test b.expansion_gC < b.expansion_demand_gC
    @test any(0 < r.length_cm < r.potential_length_cm for f in limited.frames for r in f.wood_growth)
    @test_throws "negative net leaf exchange exhausts" M.run_example(;
        par=(400., 0.), leaf_construction=leaf, wood_construction=wood)
end

@testset "Rubi wood catches up at fixed age without a second birth" begin
    wood = M.WoodConstruction()
    allocator = M.PhotosyntheticReserveAllocation(initial_reserve_gC=0.)
    tree = M.establish(1, 0., allocator, M.Rubi.coffee_parameters(), nothing, wood)
    start = sum(measured_volume, values(placed_wood(tree)))
    function settle(target, gain)
        sample = (leaves=[(plant=1, carbon_step_gC=gain)], measurements=NamedTuple[])
        M.grow!(tree, 1, target, sample, 0., false, nothing, allocator, wood)
    end
    initial = settle(1., 0.)
    @test isempty(initial.wood_growth) && iszero(initial.budget.construction_gC)
    @test iszero(settle(1. + M.C.DT, 0.).budget.wood_expansion_gC)
    target = 1. + 2 * M.C.DT
    limited = settle(target, 0.1)
    @test limited.budget.new_internodes > 0
    @test limited.budget.pending == 0
    @test any(r -> r.length_cm < r.potential_length_cm, limited.wood_growth)
    @test 0 < limited.budget.wood_expansion_gC < limited.budget.expansion_demand_gC
    @test iszero(limited.budget.reserve_gC)
    waiting = settle(target, 0.)
    @test iszero(waiting.budget.construction_gC)
    @test all(r -> r.opening_volume_cm3 == r.volume_cm3, waiting.wood_growth)
    funded = settle(target, 10.)
    @test iszero(funded.budget.birth_gC)
    @test funded.budget.wood_expansion_gC ≈ waiting.budget.expansion_demand_gC
    @test all(r -> r.length_cm == r.potential_length_cm, funded.wood_growth)
    @test all(r -> r.volume_cm3 == r.potential_volume_cm3, funded.wood_growth)
    again = settle(target, 0.)
    @test isempty(again.wood_growth)
    @test iszero(again.budget.construction_gC)
    added = sum(measured_volume, values(placed_wood(tree))) - start
    paid = M.account(tree).spent_expansion_gC + limited.budget.new_internodes * M.wood_cost_gC(wood, M.EMERGENCE_CM3)
    @test paid ≈ M.wood_cost_gC(wood, added)
end

end # module
