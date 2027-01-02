@testitem "A shared selection wave preserves the slot marginal independently of release" begin
    options = (; branch_production=2, bearer_age_knots=[0.], bearer_age_factors=[1.],
               bearer_rank_knots=[0], bearer_rank_factors=[1.])
    rule(; kwargs...) = AMAPSim.BearerBranching(; options..., kwargs...)
    for bad in (-0.1, 1., Inf, NaN, true, "unknown")
        @test_throws ArgumentError rule(; selection_wave_share=bad)
    end
    @test_throws ArgumentError rule(; plant_vigor_share=0.25, axis_vigor_share=0.125,
        whorl_vigor_share=0.125, selection_wave_share=0.5)
    stable = rule(; plant_vigor_share=0.25)
    both = rule(; plant_vigor_share=0.25, selection_wave_share=0.5,
                bud_break_probabilities=[0.6, 1.], bud_break_share=0.8)
    factor = AMAPSim._vigor_factor
    # The persistent growth signal and scans outside a closing wave are unchanged.
    @test factor(stable, 1., 4, 3, 1, 2) == factor(both, 1., 4, 3, 1, 2)
    @test factor(both, 1., 4, 3, 1, 2, 1.).residual_sd ≈ 0.5
    wave = rule(; selection_wave_share=0.5)
    @test factor(wave, 1., 4, 3, 1, 2, 1.) == factor(wave, 1., 4, 7, 5, 6, 1.)
    @test factor(wave, 1., 4, 3, 1, 2, 1.) != factor(wave, 1., 4, 3, 1, 2, 2.)
    # At p = share = 1/2 the conditional probability is uniform. Check
    # simultaneous selection, successive closures and a separate release shock.
    n = 8192
    prob(s,t) = AMAPSim._slot_probability(0.625, factor(wave, 0.8, s, 3, 1, 2, t))
    q = [prob(s, 1.) for s in 1:n]
    @test sum(q) / n ≈ 0.5 atol=0.015
    @test sum(abs2, q) / n ≈ 1/3 atol=0.015
    @test sum(q[s] * prob(s, 2.) for s in 1:n) / n ≈ 0.25 atol=0.015
    @test sum(q[s] * AMAPSim._release_probability(0.5, 0.5, s, 2, 1.) for s in 1:n) / n ≈ 0.25 atol=0.015
end

@testitem "Delayed selection waves on paired coffee bearers replay across visits" begin
    using TOML
    import MultiScaleTreeGraph as M
    version = "AMAPSim.BearerBranching@7"
    @test version in available_models(:Axis)
    path = "organs.Axis.branching.selection_wave_share"
    function profile(file, model; production=2, probability=0.5, kwargs...)
        doc = TOML.parsefile(file)
        only(doc["templates"])["organs"]["Axis"]["branching"] = Dict{String,Any}(
            "model" => model, "branch_production" => production,
            "bearer_age_knots" => [0.], "bearer_age_factors" => [1.],
            "bearer_rank_knots" => [0], "bearer_rank_factors" => [1.],
            "branch_site_knots" => [1], "branch_site_factors" => [probability],
            (String(k) => v for (k,v) in kwargs)...)
        read_profile(IOBuffer(sprint(io -> TOML.print(io, doc))); source=file)
    end
    seed = 4
    plant(p) = generate_plant(p; stage=3, seed)
    manifest(p) = only(run_manifest(p.result)["plants"])["bearer_branching"]
    function waves(p)
        times = Dict{Float64,Vector{Int}}()
        for a in M.traverse(p.result.topology.plant, identity)
            M.symbol(a) === :Axis && a[:LateralProductionIndex] == 2 || continue
            push!(get!(times, a[:BirthTime], Int[]), a[:BearerAxisID])
        end
        times
    end
    mktempdir() do dir
        profiles = joinpath(pkgdir(AMAPSim), "examples", "profiles")
        lines = readlines(joinpath(profiles, "coffee.fpa"))
        @test lines[116] == "Primary branch pairs"
        @test lines[238] == "Secondary proleptic branches"
        lines[119] = "0 4 1 1 2 0 3 0 4 0"
        lines[121] = "0 4 1 8 2 0 3 0 4 0"
        lines[241] = "0 4 1 0 2 1 3 0 4 0"
        write(joinpath(dir, "coffee.fpa"), join(lines, '\n') * "\n")
        file = joinpath(dir, "coffee.toml")
        cp(joinpath(profiles, "coffee.toml"), file)
        @test_throws ArgumentError profile(file, version)
        law = (; bud_break_probabilities=[0.5, 1.], bud_break_share=0.75)
        old = plant(profile(file, "AMAPSim.BearerBranching@6"; law...))
        neutral = profile(file, version; law..., selection_wave_share=0.)
        @test isequal(event_table(plant(neutral)), event_table(old))
        @test !haskey(manifest(old), "selection_wave_share")
        @test_throws DomainError with_parameter(neutral, path, 1.)
        trial = with_parameter(neutral, path, 0.5)
        restored = read_profile(seekstart(write_profile(IOBuffer(), trial)); source=file)
        @test inspect_profile(restored) == inspect_profile(trial)
        direct = plant(trial)
        staged = generate_plant(restored; seed)
        for t in (1.5, 1.8, 2.25, 3.)
            advance_to!(staged, t)
        end
        @test isequal(event_table(direct), event_table(staged))
        saved = manifest(direct)
        @test saved["selection_wave_share"] == 0.5
        @test saved["bud_break_share"] == 0.75
        rule = AMAPSim.BearerBranching(; (Symbol(k) => v for (k,v) in saved)...)
        replay = generate_plant(trial.template.parameters; stage=3, seed, branching=rule)
        @test isequal(event_table(direct), event_table(replay))

        # With no wait, near-perfect selection synchronises opposite bearers.
        # Use certain selection to enumerate every exposed site at each closure.
        share = prevfloat(1.)
        allsites = waves(plant(profile(file, version; probability=1., selection_wave_share=0.)))
        selected = waves(plant(profile(file, version; selection_wave_share=share)))
        @test any(ids -> length(unique(ids)) >= 2, values(allsites))
        @test issubset(keys(selected), keys(allsites))
        gate = AMAPSim.BearerBranching(; branch_production=2, bearer_age_knots=[0.],
            bearer_age_factors=[1.], bearer_rank_knots=[0], bearer_rank_factors=[1.],
            selection_wave_share=share)
        for (t,ids) in allsites
            effect = AMAPSim._vigor_factor(gate, 0.5, seed, first(ids), 0, 0, t)
            q = AMAPSim._slot_probability(1., effect)
            @test q in (0., 1.)
            @test length(get(selected, t, Int[])) == (isone(q) ? length(ids) : 0)
        end
        # Production 1 is immediate, so its slot draws must remain unchanged.
        immediate = profile(file, version; production=1, selection_wave_share=0.)
        @test isequal(event_table(plant(immediate)), event_table(plant(with_parameter(immediate, path, share))))

        # An external signal replaces long-term vigor, keeping the temporary wave.
        bearer = first(a for a in M.traverse(direct.result.topology.plant, identity)
                       if M.symbol(a) === :Axis && a[:InitialPhysiologicalAge] == 2)
        growth = AMAPSim.AxisGrowth(; growth_age=2, growth_unit_knots=[2],
                                    growth_rate_factors=[1.], branch_response=0.25)
        signals = AMAPSim.BearerBranching(; branch_production=2, bearer_age_knots=[0.],
            bearer_age_factors=[1.], bearer_rank_knots=[0], bearer_rank_factors=[1.],
            plant_vigor_share=0.2, selection_wave_share=0.5)
        status = (; bearer_branching=signals, axis_growth=growth, random_seed=seed)
        bearer[:AxisGrowthSignal] = 2.
        effect = AMAPSim._axillary_factor(status, 2, bearer, 3., 1, nothing; at_unit_end=true)
        @test effect.shift ≈ 0.5 + AMAPSim._selection_shift(signals, seed, 3.)
        @test effect.residual_sd ≈ sqrt(0.5)
        @test AMAPSim._axillary_factor(status, 2, bearer, 3., 1, nothing).shift == 0.5
        @test AMAPSim._growth_signal(status, bearer) == 2.
    end
end
