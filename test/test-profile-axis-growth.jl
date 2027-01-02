@testitem "Growth-unit rhythm and prospective axis signals on a public coffee profile" begin
    using TOML
    import MultiScaleTreeGraph as M
    coffee = joinpath(pkgdir(AMAPSim), "examples", "profiles", "coffee.toml")
    model = "AMAPSim.AxisGrowth@1"
    prefix = "organs.Axis.growth."
    @test model in available_models(:Axis)

    function profile(; bare=false, branching=false, factors=[1., 1.], slopes...)
        doc = TOML.parsefile(coffee)
        t = only(doc["templates"])
        if bare
            delete!(t, "provenance")
            t["organs"] = Dict("Axis" => Dict{String,Any}())
        end
        t["organs"]["Axis"]["growth"] = Dict{String,Any}(
            "model" => model, "growth_age" => 2,
            "growth_unit_knots" => [2, 5], "growth_rate_factors" => factors,
            (String(k) => v for (k,v) in slopes)...,
        )
        if branching
            t["organs"]["Axis"]["branching"] = Dict{String,Any}(
                "model" => "AMAPSim.BearerBranching@3", "branch_production" => 2,
                "bearer_age_knots" => [0.], "bearer_age_factors" => [1.],
                "bearer_rank_knots" => [0], "bearer_rank_factors" => [1.],
                "branch_site_knots" => [1], "branch_site_factors" => [1.],
                "plant_vigor_share" => 0.1, "axis_vigor_share" => 0.3,
            )
        end
        return read_profile(IOBuffer(sprint(io -> TOML.print(io, doc))); source=coffee)
    end
    axes_of(x, age) = filter(M.traverse(x.result.topology.plant, identity)) do a
        M.symbol(a) === :Axis && a[:InitialPhysiologicalAge] == age
    end
    function internodes(x, id)
        a = only(filter(a -> M.node_id(a) == id, axes_of(x, 2)))
        # Descendants include secondaries. Restrict the comparison to this primary.
        return filter(M.traverse(a, identity)) do n
            M.symbol(n) === :Internode && n[:PhysiologicalAge] == 2
        end
    end
    times(x, id) = [n[:EmissionTime] for n in internodes(x, id)]

    p = profile(; factors=[1., 0.6])
    q = read_profile(seekstart(write_profile(IOBuffer(), p)); source=coffee)
    @test inspect_profile(p) == inspect_profile(q)
    @test_throws DomainError with_parameter(p, prefix * "growth_age", 0)
    @test_throws ArgumentError profile(; branch_response=1.)
    @test_throws ArgumentError profile(; bare=true, blade_response=1.)
    for (name, value) in (
        ("growth_unit_knots", [1, 5]), ("growth_unit_knots", [2, 2]),
        ("growth_unit_knots", [5, 2]), ("growth_unit_knots", [2., 3.5]),
        ("growth_rate_factors", [1.]), ("growth_rate_factors", [1., 0.]),
        ("growth_rate_factors", [-1., 1.]), ("growth_rate_factors", [1., Inf]),
    )
        @test_throws ArgumentError with_parameter(p, prefix * name, value)
    end
    for key in ("rate_response", "length_response", "blade_response", "branch_response")
        @test_throws ArgumentError with_parameter(p, prefix * key, false)
        @test_throws ArgumentError with_parameter(p, prefix * key, NaN)
    end

    seed = 2026
    base = generate_plant(read_profile(coffee); seed, stage=3)
    neutral = generate_plant(profile(; bare=true); seed, stage=3)
    @test isequal(event_table(base), event_table(neutral))
    @test_throws ArgumentError with_parameter(neutral, prefix * "length_response", 0.1)
    direct = generate_plant(p; seed, stage=3)
    split = generate_plant(q; seed)
    advance_to!(split, 1.5)
    advance_to!(split, 3.)
    @test isequal(event_table(direct), event_table(split))

    # No branching model or latent signal. Apply a pulse only to one primary.
    response = profile(; length_response=log(1.5), blade_response=log(2.))
    pulse = generate_plant(response; seed)
    advance_to!(pulse, 1.5)
    active = filter(a -> a[:PhytomerCount] > 0, axes_of(pulse, 2))
    id = M.node_id(first(active))
    trunk = M.node_id(only(axes_of(pulse, 1)))
    @test_throws ArgumentError AMAPSim.set_axis_signal!(pulse, trunk, 1.)
    @test_throws ArgumentError AMAPSim.set_axis_signal!(pulse, -1, 1.)
    @test_throws ArgumentError AMAPSim.set_axis_signal!(pulse, id, Inf)
    @test_throws ArgumentError AMAPSim.set_axis_signal!(pulse, id, true)
    @test_throws ArgumentError AMAPSim.set_axis_signal!(base, id, 1.)
    @test isempty(AMAPSim.axis_signal_table(pulse))
    AMAPSim.set_axis_signal!(pulse, id, 1.)
    advance_to!(pulse, 2.)
    AMAPSim.set_axis_signal!(pulse, id, nothing)
    advance_to!(pulse, 3.)
    updates = AMAPSim.axis_signal_table(pulse)
    @test updates == [(time=1.5, axis_id=id, value=1.), (time=2., axis_id=id, value=nothing)]
    empty!(updates)
    @test length(AMAPSim.axis_signal_table(pulse)) == 2
    settings = only(run_manifest(pulse)["plants"])
    @test settings["axis_growth"]["length_response"] == log(1.5)
    @test settings["axis_signal_log"] == [
        Dict("axis_id" => id, "time" => 1.5, "value" => 1.),
        Dict("axis_id" => id, "time" => 2., "value" => "reset"),
    ]
    @test times(pulse, id) == times(base, id)
    changed = Set(M.node_id(n) for n in internodes(base, id) if 1.5 < n[:EmissionTime] <= 2.)
    @test !isempty(changed)
    lengths(x) = Dict(M.node_id(n) => n[:Length] for n in M.traverse(x.result.topology.plant, identity)
                      if M.symbol(n) === :Internode)
    control, treated = lengths(base), lengths(pulse)
    @test keys(control) == keys(treated)
    @test all(i -> treated[i] ≈ control[i] * (i in changed ? 1.5 : 1.), keys(control))
    areas(x) = Dict(M.node_id(n) => n[:EstimatedLeafAreaCm2]
                    for n in M.traverse(profile_geometry(x; detailed=false), identity)
                    if M.symbol(n) === :Leaf && n[:BearerInternodeID] in changed)
    initial, expanded = areas(base), areas(pulse)
    @test !isempty(initial) && sum(values(initial)) > 0
    @test keys(initial) == keys(expanded)
    @test all(i -> expanded[i] ≈ 2 * initial[i], keys(initial))

    # Local allometry uses a separate draw per site, shared by its own leaves.
    @test_throws DomainError profile(; length_log_sd=-0.1)
    @test_throws ArgumentError profile(; blade_elasticity=0.5)
    @test_throws ArgumentError profile(; bare=true, blade_log_sd=0.1)
    local_profile = profile(; length_log_sd=0.2, blade_elasticity=1.)
    local_plant = generate_plant(local_profile; seed, stage=3)
    repeat_plant = generate_plant(local_profile; seed)
    advance_to!(repeat_plant, 1.5)
    advance_to!(repeat_plant, 3.)
    @test isequal(event_table(base), event_table(local_plant))
    @test lengths(local_plant) == lengths(repeat_plant)
    local_lengths = lengths(local_plant)
    factors = Dict(i => local_lengths[i] / control[i] for i in changed)
    @test any(!=(1.), values(factors))
    local_area = areas(local_plant)
    @test keys(local_area) == keys(initial)
    for leaf in M.traverse(local_plant.result.topology.plant, identity)
        i = M.node_id(leaf)
        haskey(initial, i) || continue
        @test local_area[i] ≈ initial[i] * factors[leaf[:BearerInternodeID]]
    end

    # A reduced rhythm must preserve the ongoing unit and delay later ones.
    slow = generate_plant(profile(; rate_response=log(0.25)); seed)
    advance_to!(slow, 1.5)
    before = times(slow, id)
    AMAPSim.set_axis_signal!(slow, id, 1.)
    advance_to!(slow, 3.)
    normal = times(base, id)
    for x in (slow, direct)
        delayed = times(x, id)
        @test first(delayed) == first(normal)
        @test length(delayed) < length(normal)
        @test last(delayed) > normal[length(delayed)]
    end
    @test first(times(slow, id), length(before)) == before
    @test diff(times(slow, id))[end] ≈ 4 * diff(normal)[end]

    # Zero replaces the latent signal. Reset restores the same latent draw.
    coupled = profile(; branching=true, length_response=0.1, branch_response=12.)
    function intervention(value; reset=false)
        x = generate_plant(coupled; seed)
        advance_to!(x, 1.5)
        AMAPSim.set_axis_signal!(x, id, value)
        advance_to!(x, 2.)
        reset && AMAPSim.set_axis_signal!(x, id, nothing)
        advance_to!(x, 3.)
        return x
    end
    restored = intervention(0.; reset=true)
    scales = [n[:Length] / ref[:Length] for (n, ref) in
              zip(internodes(restored, id), internodes(base, id))]
    @test first(scales) != 1
    @test last(scales) ≈ first(scales)
    @test all(i -> scales[i] ≈ 1., findall(t -> 1.5 < t <= 2., normal))
    # Opposite saturating probit shifts change secondary initiation locally.
    secondaries(x) = count(a -> a[:BearerAxisID] == id, axes_of(x, 3))
    @test secondaries(intervention(-1.)) < secondaries(intervention(1.))
end
