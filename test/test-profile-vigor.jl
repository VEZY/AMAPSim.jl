@testitem "Plant and bearer vigor in FPA-backed profiles" begin
    using TOML
    import MultiScaleTreeGraph as M
    profiles = joinpath(pkgdir(AMAPSim), "examples", "profiles")
    coffee = joinpath(profiles, "coffee.toml")
    prefix = "organs.Axis.branching."
    current = "AMAPSim.BearerBranching@3"
    previous = "AMAPSim.BearerBranching@2"
    @test current in available_models(:Axis)

    function profile(file, production, version; shares...)
        doc = TOML.parsefile(file)
        axis = only(doc["templates"])["organs"]["Axis"]
        axis["branching"] = Dict{String,Any}(
            "model" => version,
            "branch_production" => production,
            "bearer_age_knots" => [0.0], "bearer_age_factors" => [1.0],
            "bearer_rank_knots" => [0], "bearer_rank_factors" => [1.0],
            "branch_site_knots" => [1], "branch_site_factors" => [1.0],
            (String(k) => v for (k,v) in shares)...,
        )
        return read_profile(IOBuffer(sprint(io -> TOML.print(io, doc))); source=file)
    end
    manifest(x) = only(run_manifest(x.result)["plants"])["bearer_branching"]
    function count_branches(x, production)
        count(M.traverse(x.result.topology.plant, identity)) do n
            M.symbol(n) === :Axis && get(M.node_attributes(n), :LateralProductionIndex, 0) == production
        end
    end

    shares = (plant_vigor_share=0.25, axis_vigor_share=0.50, whorl_vigor_share=0.125)
    @test_throws ArgumentError profile(coffee, 2, previous; shares...)
    @test_throws ArgumentError profile(coffee, 2, current; plant_vigor_share=0.)
    @test_throws ArgumentError profile(coffee, 2, current; axis_vigor_share=0.)
    p = profile(coffee, 2, current; shares...)
    io = write_profile(IOBuffer(), p)
    q = read_profile(seekstart(io); source=coffee)
    @test inspect_profile(p) == inspect_profile(q)
    for (key, value) in pairs(shares)
        path = prefix * String(key)
        row = only(filter(r -> r.path == path, inspect_profile(q).parameters))
        @test row.model == current && !row.defaulted && row.value == value
        for bad in (-0.01, 1.0, Inf, NaN)
            @test_throws DomainError with_parameter(p, path, bad)
        end
        @test_throws ArgumentError with_parameter(p, path, false)
    end
    @test_throws ArgumentError with_parameter(p, prefix * "axis_vigor_share", 0.75)
    @test_throws ArgumentError with_parameter(p, prefix * "plant_vigor_share", 0.51)
    @test_throws ArgumentError with_parameter(p, prefix * "whorl_vigor_share", 0.25)

    # A disabled rule preserves all FPA events, including the hidden-state decisions.
    seed = 2026
    base = generate_plant(profile(coffee, 2, previous); seed, stage=3)
    zero_shares = profile(coffee, 2, current; plant_vigor_share=0., axis_vigor_share=0.)
    neutral = generate_plant(zero_shares; seed, stage=3)
    @test count_branches(base, 2) > 0
    @test isequal(event_table(base), event_table(neutral))
    @test manifest(neutral) == manifest(base)
    @test !haskey(manifest(base), "plant_vigor_share")
    @test !haskey(manifest(base), "axis_vigor_share")

    direct = generate_plant(p; seed, stage=3)
    settings = manifest(direct)
    @test settings["plant_vigor_share"] == shares.plant_vigor_share
    @test settings["axis_vigor_share"] == shares.axis_vigor_share
    @test settings["whorl_vigor_share"] == shares.whorl_vigor_share
    rule = AMAPSim.BearerBranching(; (Symbol(k) => v for (k,v) in settings)...)
    replay = generate_plant(p.template.parameters; seed, stage=3, branching=rule)
    @test isequal(event_table(direct), event_table(replay))
    @test_throws ArgumentError with_parameter(direct, prefix * "axis_vigor_share", 0.)
    split_run = generate_plant(q; seed)
    advance_to!(split_run, 1.8)
    advance_to!(split_run, 3.0)
    @test isequal(event_table(direct), event_table(split_run))

    # Test each component against real delayed branch initiations. Avoid
    # pinning the counts to a Julia version's particular sequence of draws.
    for key in keys(shares)
        single = with_parameter(zero_shares, prefix * String(key), 0.8)
        @test any(2026:2032) do s
            a = generate_plant(zero_shares; seed=s, stage=3)
            b = generate_plant(single; seed=s, stage=3)
            count_branches(a, 2) != count_branches(b, 2)
        end
    end

    # Terminal relay sites on a sympodium have certain emission. Neither
    # vigor component can overturn a certain or a forbidden outcome.
    tomato = joinpath(profiles, "sympodium", "tomato.toml")
    relay = profile(tomato, 1, current; shares...)
    full = generate_plant(relay; seed, stage=10)
    @test count_branches(full, 1) > 1
    @test isequal(event_table(full), event_table(generate_plant(read_profile(tomato); seed, stage=10)))
    blocked = with_parameter(relay, prefix * "branch_site_factors", [0.])
    @test count_branches(generate_plant(blocked; seed, stage=10), 1) == 0
end

@testitem "Shared probit shifts preserve the slot marginal at fixed exposure" begin
    function rule(a,b,c)
        AMAPSim.BearerBranching(; branch_production=1,
            bearer_age_knots=[0.0], bearer_age_factors=[1.0],
            bearer_rank_knots=[0], bearer_rank_factors=[1.0],
            plant_vigor_share=a, axis_vigor_share=b, whorl_vigor_share=c)
    end
    for bad in (-0.001, Inf, NaN, true, "unknown")
        @test_throws ArgumentError rule(bad,0,0)
        @test_throws ArgumentError rule(0,bad,0)
        @test_throws ArgumentError rule(0,0,bad)
    end
    @test_throws ArgumentError rule(.5,.3,.2)
    factor = AMAPSim._vigor_factor
    slot = AMAPSim._slot_probability
    tree = rule(.2,0,0)
    bearer = rule(0,.2,0)
    whorl = rule(0,0,.2)
    all_levels = rule(.2,.25,.1)
    draw(m, axis, parent, rank) = factor(m, .4, 17, axis, parent, rank).shift
    @test draw(tree,3,2,1) == draw(tree,6,5,4)
    @test draw(bearer,3,2,1) != draw(bearer,4,2,1)
    @test draw(whorl,3,2,1) == draw(whorl,4,2,1)
    @test draw(whorl,3,2,1) != draw(whorl,4,2,2)
    @test draw(whorl,3,2,1) != draw(whorl,4,1,1)
    @test draw(all_levels,3,2,1) == draw(all_levels,3,2,1)
    @test slot(0.,factor(tree,.5,1,1,0,0)) == 0
    @test slot(1.,factor(tree,1.,1,1,0,0)) == 1
    # Scaling the FPA probability must precede applying the shared shift.
    n = 8192
    marginal = sum(slot(.6,factor(all_levels,.4,s,3,2,1)) for s in 1:n) / n
    @test marginal ≈ .24 atol=.015
end
