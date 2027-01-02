@testitem "Closing waves share release decisions while preserving conditional hazards" begin
    release = AMAPSim._release_probability
    @test release(0.7, 0., 4, 2, 1.) == 0.7
    for p in (0., 1.)
        @test release(p, 0.8, 4, 2, 1.) == p
    end
    @test release(0.5, 0.5, 4, 2, 1.) != release(0.5, 0.5, 4, 3, 1.)
    # At p = share = 1/2, q = Φ(Z) is uniform. Two exposed slots
    # therefore both open with probability 1/3 in one wave, 1/4 across waves.
    n = 8192
    wave(p, time) = [release(p, 0.5, seed, 2, time) for seed in 1:n]
    q = wave(0.5, 1.)
    @test sum(q) / n ≈ 0.5 atol=0.015
    @test sum(abs2, q) / n ≈ 1/3 atol=0.015
    @test sum(q .* wave(0.5, 2.)) / n ≈ 0.25 atol=0.015
    # The second opportunity applies only to survivors from the first.
    first, second = wave(0.7, 1.), wave(0.6, 2.)
    @test sum(first) / n ≈ 0.70 atol=0.015
    @test sum((1 .- first) .* second) / n ≈ 0.18 atol=0.015
    @test sum((1 .- first) .* (1 .- second)) / n ≈ 0.12 atol=0.015
end

@testitem "Simultaneous coffee bearers share a release wave and replay it" begin
    using TOML
    import MultiScaleTreeGraph as M
    version = "AMAPSim.BearerBranching@6"
    @test version in available_models(:Axis)
    options = (; branch_production=2, bearer_age_knots=[0.], bearer_age_factors=[1.],
               bearer_rank_knots=[0], bearer_rank_factors=[1.])
    @test_throws ArgumentError AMAPSim.BearerBranching(; options..., bud_break_share=0.5)
    law = [0.5, 1.]
    for bad in (-0.1, 1., Inf, NaN, true, "unknown")
        @test_throws ArgumentError AMAPSim.BearerBranching(; options...,
            bud_break_probabilities=law, bud_break_share=bad)
    end
    function profile(file, model; kwargs...)
        doc = TOML.parsefile(file)
        only(doc["templates"])["organs"]["Axis"]["branching"] = Dict{String,Any}(
            "model" => model, "bud_break_probabilities" => law,
            (String(k) => v for (k,v) in pairs(options))...,
            (String(k) => v for (k,v) in kwargs)...)
        read_profile(IOBuffer(sprint(io -> TOML.print(io, doc))); source=file)
    end
    manifest(p) = only(run_manifest(p.result)["plants"])["bearer_branching"]
    seed = 4
    plant(p) = generate_plant(p; stage=3, seed)
    mktempdir() do dir
        # Two opposite pairs, with certain axillary selection at eligible sites.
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
        old = plant(profile(file, "AMAPSim.BearerBranching@4"))
        neutral = profile(file, version; bud_break_share=0.)
        @test isequal(event_table(plant(neutral)), event_table(old))
        @test !haskey(manifest(old), "bud_break_share")
        path = "organs.Axis.branching.bud_break_share"
        @test_throws DomainError with_parameter(neutral, path, 1.)
        trial = with_parameter(neutral, path, 0.75)
        restored = read_profile(seekstart(write_profile(IOBuffer(), trial)); source=file)
        @test inspect_profile(restored) == inspect_profile(trial)
        direct = plant(trial)
        staged = generate_plant(restored; seed)
        for t in (1.5, 1.8, 2.25, 3.)
            advance_to!(staged, t)
        end
        @test isequal(event_table(direct), event_table(staged))
        saved = manifest(direct)
        @test saved["bud_break_share"] == 0.75
        @test saved["bud_break_probabilities"] == law
        rule = AMAPSim.BearerBranching(; (Symbol(k) => v for (k,v) in saved)...)
        replay = generate_plant(trial.template.parameters; stage=3, seed, branching=rule)
        @test isequal(event_table(direct), event_table(replay))

        # Near-perfect sharing makes each first offer effectively deterministic.
        # Check the decision on the MTG against the original closure, even
        # for a branch released at a later closure.
        share = prevfloat(1.)
        synced = plant(with_parameter(neutral, path, share))
        groups = Dict{Float64,Set{Int}}()
        for a in M.traverse(synced.result.topology.plant, identity)
            M.symbol(a) === :Axis && a[:LateralProductionIndex] == 2 || continue
            t = a[:BudSetTime]
            q = AMAPSim._release_probability(0.5, share, seed, 2, t)
            @test q in (0., 1.)
            @test a[:BudBreakDelay] == (isone(q) ? 0 : 1)
            push!(get!(groups, t, Set{Int}()), a[:BearerAxisID])
        end
        @test any(ids -> length(ids) >= 2, values(groups))
    end
end
