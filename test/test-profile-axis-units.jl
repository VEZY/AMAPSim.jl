@testitem "Emitted internode dimensions follow the local growth unit" begin
    import MultiScaleTreeGraph as M
    using TOML
    coffee = joinpath(pkgdir(AMAPSim), "examples", "profiles", "coffee.toml")
    prefix = "organs.Axis.growth."
    model = "AMAPSim.AxisGrowth@2"
    @test model in available_models(:Axis)
    doc = TOML.parsefile(coffee)
    block = Dict{String,Any}(
        "model" => model, "growth_age" => 2,
        "growth_unit_knots" => [2], "growth_rate_factors" => [1.],
        "length_unit_knots" => [1, 3], "length_unit_factors" => [1., 0.6],
        "axis_length_log_sd" => [0.2, 0.],
    )
    only(doc["templates"])["organs"]["Axis"]["growth"] = block
    p = read_profile(IOBuffer(sprint(io -> TOML.print(io, doc))); source=coffee)
    q = read_profile(seekstart(write_profile(IOBuffer(), p)); source=coffee)
    @test inspect_profile(p) == inspect_profile(q)
    for (name, value) in (
        ("length_unit_knots", [0, 3]), ("length_unit_knots", [1, 1]),
        ("length_unit_knots", [3, 1]), ("length_unit_knots", [1., 2.5]),
        ("length_unit_knots", [true, false]), ("length_unit_knots", Int[]),
        ("length_unit_factors", [1.]), ("length_unit_factors", [1., 0.]),
        ("length_unit_factors", [-1., 1.]), ("length_unit_factors", [1., Inf]),
        ("axis_length_log_sd", [-0.1, 0.]), ("axis_length_log_sd", [NaN, 0.]),
        ("axis_length_log_sd", [0.]), ("axis_length_log_sd", [false, true]),
    )
        @test_throws ArgumentError with_parameter(p, prefix * name, value)
    end
    @test_throws ArgumentError AMAPSim.AxisGrowth(; growth_age=2, growth_unit_knots=[2],
        growth_rate_factors=[1.], length_unit_knots=[1], length_unit_factors=[1.])

    function ancestor(n, sym)
        while M.symbol(n) !== sym
            n = M.parent(n)
        end
        n
    end
    internodes(x) = Dict(M.node_id(n) => n for n in M.traverse(x.result.topology.plant, identity)
                          if M.symbol(n) === :Internode)
    lengths(x) = Dict(i => n[:Length] for (i,n) in internodes(x))
    seed = 2026
    reference = generate_plant(read_profile(coffee); seed, stage=3)
    direct = generate_plant(p; seed, stage=3)
    stepped = generate_plant(q; seed)
    advance_to!(stepped, 1.5)
    early = Dict(i => n[:AxisLengthFactor] for (i,n) in internodes(stepped)
                 if n[:PhysiologicalAge] == 2)
    @test !isempty(early)
    advance_to!(stepped, 3.)
    @test isequal(event_table(direct), event_table(reference))
    @test isequal(event_table(stepped), event_table(reference))
    @test lengths(stepped) == lengths(direct)
    after = internodes(stepped)
    @test all(i -> after[i][:AxisLengthFactor] == early[i], keys(early))
    manifest = only(run_manifest(direct)["plants"])["axis_growth"]
    for key in ("length_unit_knots", "length_unit_factors", "axis_length_log_sd")
        @test manifest[key] == block[key]
    end

    # Infer the axis deviate from the first unit. The second uses half
    # the deviation, later units only the fixed length factor.
    baseline = lengths(reference)
    units = Set{Int}()
    z = Dict{Int,Float64}()
    for (i, n) in after
        if n[:PhysiologicalAge] != 2
            @test n[:Length] == baseline[i]
            continue
        end
        a = M.node_id(ancestor(n, :Axis))
        u = ancestor(n, :GrowthUnit)[:GrowthUnitIndex]
        push!(units, u)
        factor = n[:AxisLengthFactor]
        @test n[:Length] ≈ baseline[i] * factor
        if u <= 2
            sd, scale = u == 1 ? (0.2, 1.) : (0.1, 0.8)
            deviate = (log(factor / scale) + sd^2 / 2) / sd
            @test get!(z, a, deviate) ≈ deviate
        else
            @test factor == 0.6
        end
    end
    @test issubset(1:4, units)
    @test length(unique(values(z))) > 1

    # The independent site effect composes with the axis multiplier.
    noisy = with_parameter(p, prefix * "length_log_sd", 0.12)
    neutral = with_parameter(noisy, prefix * "length_unit_factors", [1., 1.])
    neutral = with_parameter(neutral, prefix * "axis_length_log_sd", [0., 0.])
    sites = lengths(generate_plant(neutral; seed, stage=3))
    combined = lengths(generate_plant(noisy; seed, stage=3))
    @test any(i -> sites[i] != baseline[i], keys(early))
    @test all(i -> combined[i] ≈ sites[i] * early[i], keys(early))
end
