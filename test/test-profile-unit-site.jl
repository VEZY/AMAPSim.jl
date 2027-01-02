@testitem "Axillary selection combines absolute site and basal rank within each growth unit" begin
    using TOML
    import MultiScaleTreeGraph as M
    import PlantSimEngine as PSE
    version = "AMAPSim.BearerBranching@5"
    @test version in available_models(:Axis)
    options = (; branch_production=2, bearer_age_knots=[0.], bearer_age_factors=[1.],
               bearer_rank_knots=[0], bearer_rank_factors=[1.])
    rule = AMAPSim.BearerBranching(; options..., branch_site_knots=[4, 6],
        branch_site_factors=[0.2, 0.8], unit_site_knots=[1, 3], unit_site_factors=[0., 0.8])
    @test rule(1, 0, 5, 2) ≈ 0.5 * 0.4
    @test rule(1, 0, 9, 1) == 0.
    @test rule(1, 0, 9, 7) ≈ 0.8 * 0.8
    @test_throws ArgumentError rule(1, 0, 5)
    @test_throws ArgumentError rule(1, 0, 5, 0)
    @test_throws ArgumentError AMAPSim.BearerBranching(; options..., unit_site_knots=[1])
    @test_throws ArgumentError AMAPSim.BearerBranching(; options..., unit_site_factors=[1.])

    function profile(file, model; kwargs...)
        doc = TOML.parsefile(file)
        params = merge(options, (; kwargs...))
        only(doc["templates"])["organs"]["Axis"]["branching"] = Dict{String,Any}(
            "model" => model, (String(k) => v for (k,v) in pairs(params))...)
        return read_profile(IOBuffer(sprint(io -> TOML.print(io, doc))); source=file)
    end
    function branches(p, production)
        filter(M.traverse(p.result.topology.plant, identity)) do a
            M.symbol(a) === :Axis && a[:LateralProductionIndex] == production
        end
    end
    manifest(p) = only(run_manifest(p.result)["plants"])["bearer_branching"]
    unit_rank(a) = parent(a)[:GrowthUnitInternodeIndex]
    plant(p) = generate_plant(p; stage=3, seed=4)
    profiles = joinpath(pkgdir(AMAPSim), "examples", "profiles")
    mktempdir() do dir
        # Two immediate pairs. Primary growth units have three internodes,
        # with delayed secondary branches at ranks 2 and 3. Scan from the tip.
        lines = readlines(joinpath(profiles, "coffee.fpa"))
        @test lines[116] == "Primary branch pairs"
        @test lines[238] == "Secondary proleptic branches"
        lines[119] = "0 4 1 1 2 0 3 0 4 0"
        lines[121] = "0 4 1 8 2 0 3 0 4 0"
        lines[241] = "0 4 1 0 2 1 3 0 4 0"
        lines[246] = "0 1 1 1"
        write(joinpath(dir, "coffee.fpa"), join(lines, '\n') * "\n")
        file = joinpath(dir, "coffee.toml")
        cp(joinpath(profiles, "coffee.toml"), file)
        old = plant(profile(file, "AMAPSim.BearerBranching@4"; bud_break_probabilities=[1.]))
        neutral = profile(file, version; unit_site_knots=[2, 3], unit_site_factors=[1., 1.])
        @test isequal(event_table(plant(neutral)), event_table(old))
        @test !haskey(manifest(old), "unit_site_knots")
        @test Set(unit_rank.(branches(old, 2))) == Set([2, 3])
        for (name, value) in (
            ("unit_site_knots", [0, 2]), ("unit_site_knots", [2, 2]),
            ("unit_site_knots", [1., 2.5]), ("unit_site_factors", [0.5]),
            ("unit_site_factors", [NaN, 1.]), ("unit_site_factors", [0., 1.1]),
        )
            @test_throws ArgumentError with_parameter(neutral, "organs.Axis.branching." * name, value)
        end

        # The local rank resets at each boundary, the axis rank does not.
        # Releasing one unit later must retain the original insertion.
        trial = profile(file, version; branch_site_knots=[3, 4], branch_site_factors=[0., 1.],
            unit_site_knots=[2, 3], unit_site_factors=[0., 1.], bud_break_probabilities=[0., 1.])
        io = write_profile(IOBuffer(), trial)
        restored = read_profile(seekstart(io); source=file)
        @test inspect_profile(restored) == inspect_profile(trial)
        delayed = plant(restored)
        selected = branches(delayed, 2)
        @test !isempty(selected)
        @test all(a -> unit_rank(a) == 3 && a[:BearerAxisInternodeIndex] > 3, selected)
        @test length(unique(a[:BearerAxisInternodeIndex] for a in selected)) > 1
        @test all(a -> a[:BudBreakDelay] == 1 && a[:BudSetTime] < a[:BirthTime], selected)
        status = PSE.model_status(delayed.result.model, delayed.result.topology.plant)
        @test any(s -> s[2] == AMAPSim.BranchingSiteDelayedType1, values(status.branching_site_states))
        saved = manifest(delayed)
        @test saved["unit_site_knots"] == [2, 3]
        @test saved["unit_site_factors"] == [0., 1.]
        @test saved["bud_break_probabilities"] == [0., 1.]
        replay_rule = AMAPSim.BearerBranching(; (Symbol(k) => v for (k,v) in saved)...)
        replay = generate_plant(trial.template.parameters; stage=3, seed=4, branching=replay_rule)
        @test isequal(event_table(delayed), event_table(replay))

        # The trunk's immediate pairs also respect the basal rank filter.
        immediate = profile(file, version; branch_production=1,
            unit_site_knots=[7, 8], unit_site_factors=[1., 0.])
        primaries = branches(plant(immediate), 1)
        @test length(branches(old, 1)) == 4
        @test length(primaries) == 2
        @test all(a -> unit_rank(a) == 7, primaries)
    end
end
