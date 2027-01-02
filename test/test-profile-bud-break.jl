@testitem "Axillary bud break follows successive growth units of the original bearer" begin
    using TOML
    import MultiScaleTreeGraph as M
    import PlantSimEngine as PSE

    version = "AMAPSim.BearerBranching@4"
    path = "organs.Axis.branching.bud_break_probabilities"
    @test version in available_models(:Axis)
    options = (; branch_production=2, bearer_age_knots=[0.], bearer_age_factors=[1.],
               bearer_rank_knots=[0], bearer_rank_factors=[1.])
    for bad in (Float64[], [NaN], [Inf], [-0.1], [0., 1.01], [false], 0.5)
        @test_throws ArgumentError AMAPSim.BearerBranching(; options..., bud_break_probabilities=bad)
    end
    function profile(file, model; kwargs...)
        doc = TOML.parsefile(file)
        only(doc["templates"])["organs"]["Axis"]["branching"] = Dict{String,Any}(
            "model" => model, (String(k) => v for (k,v) in pairs(options))...,
            (String(k) => v for (k,v) in kwargs)...,
        )
        return read_profile(IOBuffer(sprint(io -> TOML.print(io, doc))); source=file)
    end
    function axes_for(plant, production)
        filter(M.traverse(plant.result.topology.plant, identity)) do n
            M.symbol(n) === :Axis && n[:LateralProductionIndex] == production
        end
    end
    status(p) = PSE.model_status(p.result.model, p.result.topology.plant)
    manifest(p) = only(run_manifest(p.result)["plants"])["bearer_branching"]
    function origin(axis)
        n = parent(axis)
        while M.symbol(n) !== :GrowthUnit
            n = parent(n)
        end
        n[:GrowthUnitIndex]
    end

    mktempdir() do dir
        # Two pairs of immediate primaries. Their delayed productions have
        # two certain slots so a wait cannot be implemented per phytomer.
        profiles = joinpath(pkgdir(AMAPSim), "examples", "profiles")
        lines = readlines(joinpath(profiles, "coffee.fpa"))
        @test lines[116] == "Primary branch pairs"
        @test lines[238] == "Secondary proleptic branches"
        lines[119] = "0 4 1 1 2 0 3 0 4 0"
        lines[121] = "0 4 1 8 2 0 3 0 4 0"
        lines[240] = "0 4 1 0 2 2 3 0 4 0"
        lines[241] = "0 4 1 0 2 1 3 0 4 0"
        write(joinpath(dir, "coffee.fpa"), join(lines, '\n') * "\n")
        file = joinpath(dir, "coffee.toml")
        cp(joinpath(profiles, "coffee.toml"), file)
        old = profile(file, "AMAPSim.BearerBranching@1")
        p = profile(file, version; bud_break_probabilities=[1.])
        @test_throws ArgumentError with_parameter(p, path, [0., -0.5])
        seed = 4
        control = generate_plant(old; stage=3, seed)
        neutral = generate_plant(p; stage=3, seed)
        @test !isempty(axes_for(control, 2))
        @test !haskey(manifest(control), "bud_break_probabilities")
        @test isequal(event_table(control), event_table(neutral))

        # An exhausted bud cannot re-enter the pool at a later closure.
        off = generate_plant(with_parameter(p, path, [0.]); stage=3, seed)
        @test isempty(axes_for(off, 2))
        @test length(axes_for(off, 1)) == length(axes_for(control, 1)) > 0
        @test any(s -> s[2] == AMAPSim.BranchingSiteDelayedType1,
                  values(status(off).branching_site_states))

        for delay in (1, 2)
            # A second certain opportunity would expose duplicate emissions.
            law = [zeros(delay); 1.; 1.]
            delayed = generate_plant(with_parameter(p, path, law); stage=3, seed)
            branches = axes_for(delayed, 2)
            @test !isempty(branches)
            @test length(branches) < length(axes_for(control, 2))
            @test allunique((a[:BearerInternodeID], a[:WhorlSlot]) for a in branches)
            @test Set(a[:WhorlSlot] for a in branches) == Set([1, 2])
            # Compare the real insertion on the MTG with the dispatch that
            # actually emitted the child, independent of the reported delay.
            releases = Dict(id => e for e in status(delayed).event_trace
                            for id in get(e, :delayed_branch_axis_ids, ()))
            for a in branches
                event = releases[M.node_id(a)]
                @test event.growth_unit_ended
                @test event.growth_unit_index - origin(a) == delay == a[:BudBreakDelay]
                @test a[:BudSetTime] < a[:BirthTime]
                @test a[:BearerPhytomerID] == M.node_id(parent(a))
            end
        end

        # Pending slots must survive both an observation and a split run.
        probs = [0., 0.5, 1.]
        trial = with_parameter(p, path, probs)
        io = write_profile(IOBuffer(), trial)
        restored = read_profile(seekstart(io); source=file)
        @test inspect_profile(restored) == inspect_profile(trial)
        direct = generate_plant(trial; stage=3, seed)
        staged = generate_plant(restored; seed)
        for t in (1.5, 1.8, 2.25, 3.)
            advance_to!(staged, t)
        end
        @test isequal(event_table(direct), event_table(staged))
        @test allunique((a[:BearerInternodeID], a[:WhorlSlot]) for a in axes_for(direct, 2))
        saved = manifest(direct)
        @test saved["bud_break_probabilities"] == probs
        rule = AMAPSim.BearerBranching(; (Symbol(k) => v for (k,v) in saved)...)
        replay = generate_plant(trial.template.parameters; stage=3, seed, branching=rule)
        @test isequal(event_table(direct), event_table(replay))
    end
end
