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

    function gated(file, production; bare=false)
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
        return read_profile(IOBuffer(sprint(io -> TOML.print(io, doc))); source=file)
    end
    axes_for(x, i) = filter(M.traverse(x.result.topology.plant, identity)) do n
        M.symbol(n) === :Axis && get(M.node_attributes(n), :LateralProductionIndex, 0) == i
    end
    function secondary_sites(x)
        primaries = Dict(M.node_id(n) => n for n in axes_for(x, 1))
        return map(axes_for(x, 2)) do n
            a = primaries[n[:BearerAxisID]]
            (; rank=a[:BearerAxisInternodeIndex], age=n[:BirthTime] - a[:BirthTime])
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
    @test AMAPSim.BearerBranching(; (Symbol(k)=>v for (k,v) in saved)...)(0.5,10) == 1
    @test_throws ArgumentError with_parameter(neutral, prefix * "bearer_rank_factors", [0.0, 1.0])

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
        @test sort(secondary_sites(direct); by=s -> (s.rank, s.age)) ==
              sort(expected; by=s -> (s.rank, s.age))
        split_run = generate_plant(basal; seed=4)
        advance_to!(split_run, 1.8)
        advance_to!(split_run, 3.0)
        @test isequal(event_table(split_run), event_table(direct))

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
end
