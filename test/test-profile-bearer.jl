@testitem "Bearer age and insertion rank modulate axillary emission during development" begin
    using TOML
    import MultiScaleTreeGraph as M
    import PlantSimEngine as PSE
    profiles = joinpath(pkgdir(AMAPSim), "examples", "profiles")
    prefix = "organs.Axis.branching."
    @test "AMAPSim.BearerBranching@1" in available_models(:Axis)
    rule = AMAPSim.BearerBranching(; branch_production=2,
        bearer_age_knots=[1.0, 3.0], bearer_age_factors=[0.0, 0.8],
        bearer_rank_knots=[4, 8], bearer_rank_factors=[1.0, 0.2])
    @test rule(2, 6) ≈ 0.4 * 0.6
    @test rule(0, 0) == 0
    @test rule(7, 0) == 0.8
    @test rule(7, 12) ≈ 0.8 * 0.2
    @test_throws ArgumentError rule(-1, 0)
    @test_throws ArgumentError rule(1, -1)

    function gated(file, production; bare=false, local_site=false)
        doc = TOML.parsefile(file)
        t = only(doc["templates"])
        if bare
            delete!(t, "provenance")
            t["organs"] = Dict("Axis" => Dict{String,Any}())
        end
        t["organs"]["Axis"]["branching"] = Dict(
            "model" => "AMAPSim.BearerBranching@1",
            "branch_production" => production,
            "bearer_age_knots" => [0.45, 0.6],
            "bearer_age_factors" => [1.0, 1.0],
            "bearer_rank_knots" => [10, 11],
            "bearer_rank_factors" => [1.0, 1.0],
        )
        if local_site
            merge!(t["organs"]["Axis"]["branching"], Dict(
                "model" => "AMAPSim.BearerBranching@2",
                "branch_site_knots" => [3, 4],
                "branch_site_factors" => [1.0, 1.0],
            ))
        end
        return read_profile(IOBuffer(sprint(io -> TOML.print(io, doc))); source=file)
    end
    axes_for(x, i) = filter(M.traverse(x.result.topology.plant, identity)) do n
        M.symbol(n) === :Axis && get(M.node_attributes(n), :LateralProductionIndex, 0) == i
    end
    function secondary_sites(x)
        primaries = Dict(M.node_id(n) => n for n in axes_for(x, 1))
        return map(axes_for(x, 2)) do n
            a = primaries[n[:BearerAxisID]]
            (; rank=a[:BearerAxisInternodeIndex], age=n[:BirthTime] - a[:BirthTime],
               site=n[:BearerAxisInternodeIndex])
        end
    end

    coffee = joinpath(profiles, "coffee.toml")
    p = gated(coffee, 2)
    for (name, value) in (
        ("branch_production", 3), # leaf product
        ("branch_production", 99),
        ("bearer_age_knots", [0.3, 0.3]),
        ("bearer_age_knots", [-1.0, 0.0]),
        ("bearer_age_knots", [0.0, Inf]),
        ("bearer_age_factors", [0.5]),
        ("bearer_age_factors", [0.0, 1.1]),
        ("bearer_rank_knots", [1, 0]),
        ("bearer_rank_knots", [1, 1]),
        ("bearer_rank_knots", [1.0, 2.5]),
        ("bearer_rank_factors", [0.0, -0.1]),
        ("bearer_rank_factors", [NaN, 1.0]),
    )
        @test_throws ArgumentError with_parameter(p, prefix * name, value)
    end
    io = IOBuffer()
    write_profile(io, p)
    q = read_profile(seekstart(io); source=coffee)
    @test inspect_profile(q) == inspect_profile(p)
    original = generate_plant(read_profile(coffee); stage=3, seed=2026)
    neutral = generate_plant(q; stage=3, seed=2026)
    @test !isempty(secondary_sites(original))
    @test isequal(event_table(neutral), event_table(original))
    @test !haskey(only(run_manifest(original)["plants"]), "bearer_branching")
    saved = only(run_manifest(neutral.result)["plants"])["bearer_branching"]
    @test saved["branch_production"] == 2
    @test saved["bearer_rank_knots"] == [10, 11]
    @test !haskey(saved, "branch_site_knots")
    @test !haskey(saved, "branch_site_factors")
    @test AMAPSim.BearerBranching(; (Symbol(k)=>v for (k,v) in saved)...)(0.5,10) == 1
    @test_throws ArgumentError with_parameter(neutral, prefix * "bearer_rank_factors", [0.0, 1.0])

    @test "AMAPSim.BearerBranching@2" in available_models(:Axis)
    site_profile = gated(coffee, 2; local_site=true)
    site_io = IOBuffer()
    write_profile(site_io, site_profile)
    @test inspect_profile(read_profile(seekstart(site_io); source=coffee)) == inspect_profile(site_profile)
    site_neutral = generate_plant(site_profile; stage=3, seed=2026)
    @test isequal(event_table(site_neutral), event_table(original))
    site_saved = only(run_manifest(site_neutral.result)["plants"])["bearer_branching"]
    @test site_saved["branch_site_knots"] == [3, 4]
    @test site_saved["branch_site_factors"] == [1., 1.]
    @test AMAPSim.BearerBranching(; (Symbol(k)=>v for (k,v) in site_saved)...)(1, 0, 4) == 1
    for (name, value) in (
        ("branch_site_knots", [0, 2]),
        ("branch_site_knots", [3, 3]),
        ("branch_site_knots", [1., 2.5]),
        ("branch_site_factors", [0.7]),
        ("branch_site_factors", [0.0, 1.1]),
    )
        @test_throws ArgumentError with_parameter(site_profile, prefix * name, value)
    end
    site_rule = AMAPSim.BearerBranching(; branch_production=2,
        bearer_age_knots=[1., 3.], bearer_age_factors=[0., 0.8],
        bearer_rank_knots=[4, 8], bearer_rank_factors=[1., 0.2],
        branch_site_knots=[3, 5], branch_site_factors=[0., 1.])
    @test site_rule(2, 6, 4) ≈ 0.4 * 0.6 * 0.5
    @test site_rule(2, 6, 1) == 0
    @test site_rule(2, 6, 9) ≈ 0.4 * 0.6
    @test_throws ArgumentError site_rule(2, 6, 0)
    @test_throws ArgumentError site_rule(2, 6)

    # Make the two woody productions deterministic in a private copy. Branch
    # initiation is checked directly on the MTG, including dormant child axes.
    mktempdir() do dir
        lines = readlines(joinpath(profiles, "coffee.fpa"))
        @test lines[116] == "Primary branch pairs"
        @test lines[238] == "Secondary proleptic branches"
        lines[119] = "0 4 1 1 2 0 3 0 4 0"
        lines[241] = "0 4 1 0 2 1 3 0 4 0"
        write(joinpath(dir, "coffee.fpa"), join(lines, '\n') * "\n")
        f = joinpath(dir, "coffee.toml")
        cp(coffee, f)
        control = gated(f, 2)
        full = generate_plant(control; stage=3, seed=4)
        sites = secondary_sites(full)
        # Delayed scans close about every 0.35 time units on these primaries.
        # The first scan is inhibited regardless of absolute plant time.
        @test any(s -> s.age < 0.45, sites)
        @test any(s -> s.age > 0.6 && s.rank > 10, sites)
        @test all(s -> s.age < 0.45 || s.age > 0.6, sites)
        late = with_parameter(control, prefix * "bearer_age_factors", [0.0, 1.0])
        basal = with_parameter(late, prefix * "bearer_rank_factors", [1.0, 0.0])
        direct = generate_plant(basal; stage=3, seed=4)
        expected = filter(s -> s.rank <= 10 && s.age >= 0.6, sites)
        @test !isempty(expected)
        @test sort(secondary_sites(direct)) == sort(expected)
        split_run = generate_plant(basal; seed=4)
        advance_to!(split_run, 1.8)
        advance_to!(split_run, 3.0)
        @test isequal(event_table(split_run), event_table(direct))

        # A local site can be blocked even when age and bearer insertion
        # pass. The same index must be used on both sides of GU boundaries.
        local_rule = gated(f, 2; local_site=true)
        local_rule = with_parameter(local_rule, prefix * "bearer_age_factors", [0., 1.])
        local_rule = with_parameter(local_rule, prefix * "bearer_rank_factors", [1., 0.])
        first_site = minimum(s.site for s in expected)
        local_rule = with_parameter(local_rule, prefix * "branch_site_knots", [first_site, first_site + 1])
        local_rule = with_parameter(local_rule, prefix * "branch_site_factors", [0., 1.])
        expected_local = filter(s -> s.site > first_site, expected)
        @test !isempty(expected_local)
        @test length(expected_local) < length(expected)
        @test sort(secondary_sites(generate_plant(local_rule; stage=3, seed=4))) == sort(expected_local)

        # Suppressing axillary emissions must leave the FPA's latent state
        # transitions in place, even where no child axis is materialised.
        off = with_parameter(control, prefix * "bearer_age_factors", [0.0, 0.0])
        inhibited = generate_plant(off; stage=3, seed=4)
        @test isempty(axes_for(inhibited, 2))
        @test !isempty(axes_for(inhibited, 1))
        status = PSE.model_status(inhibited.result.model, inhibited.result.topology.plant)
        @test any(s -> s[2] == AMAPSim.BranchingSiteDelayedType1,
                  values(status.branching_site_states))
    end

    # On a different FPA, the trunk is rank zero even though all four
    # immediate branches are inserted at trunk internode 30.
    cacao = gated(joinpath(profiles, "cacao.toml"), 1; bare=true)
    trunk = with_parameter(cacao, prefix * "bearer_rank_knots", [0, 1])
    @test length(axes_for(generate_plant(trunk; stage=7, seed=4), 1)) == 4
    blocked = with_parameter(trunk, prefix * "bearer_rank_factors", [0.0, 1.0])
    @test isempty(axes_for(generate_plant(blocked; stage=7, seed=4), 1))
    cocoa = gated(joinpath(profiles, "cacao.toml"), 1; bare=true, local_site=true)
    cocoa = with_parameter(cocoa, prefix * "branch_site_knots", [29, 30])
    cocoa = with_parameter(cocoa, prefix * "branch_site_factors", [0., 1.])
    @test length(axes_for(generate_plant(cocoa; stage=7, seed=4), 1)) == 4
    cocoa = with_parameter(cocoa, prefix * "branch_site_knots", [30, 31])
    @test isempty(axes_for(generate_plant(cocoa; stage=7, seed=4), 1))
end

@testitem "Cycle-delayed and traumatic branches use local internode rank" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    scenarios = (
        ("cycle_delayed", 89, (;
            initial_polycyclism_probability=0., maximum_test_count=4.,
            second_cycle_preformed_count=2., branching_direction=1.,
            cycle_delayed_initial_probability=1., cycle_delayed_branched_state_probability=0.,
            cycle_delayed_minimum_jump=-4., cycle_delayed_initial_rhythm=0.5,
        )),
        ("traumatic", 109, (;
            survival_probability=0., bearing_axis_death_influence=1.,
            traumatic_initial_probability=1., traumatic_minimum_jump=-4.,
            traumatic_initial_rhythm=0.5,
        )),
    )
    for (kind, seed, options) in scenarios
        parameters = BotanicalArchitectureFixtures.parameters(;
            lateral_nature=0., axillary_probability=1., maximum_branching_order=1.,
            immediate_initial_probability=0., options...,
        )
        function sites(factors; unit_factors=[1., 1.])
            topology = build_initial_topology(parameters)
            branching = AMAPSim.BearerBranching(; branch_production=1,
                bearer_age_knots=[0.], bearer_age_factors=[1.],
                bearer_rank_knots=[0], bearer_rank_factors=[1.],
                branch_site_knots=[1, 2], branch_site_factors=factors,
                unit_site_knots=[1, 2], unit_site_factors=unit_factors)
            model = build_model(topology; development_increment=0.5, parameters, seed, branching)
            run!(model; outputs=:none)
            return [n[:BearerAxisInternodeIndex] for n in traverse(topology.scene, identity)
                if symbol(n) == :Axis && get(node_attributes(n), :BranchingType, nothing) == kind]
        end
        all_sites = sites([1., 1.])
        @test !isempty(all_sites)
        @test sites([0., 0.]) == []
        @test sites([1., 0.]) == filter(==(1), all_sites)
        @test isempty(sites([1., 1.]; unit_factors=[0., 0.]))
    end
end
