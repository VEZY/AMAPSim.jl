@testitem "Internode lengths share a plant effect across bearing axes" begin
    import MultiScaleTreeGraph as M
    using TOML
    coffee = joinpath(pkgdir(AMAPSim), "examples", "profiles", "coffee.toml")
    version = "AMAPSim.AxisGrowth@3"
    key = "plant_length_log_sd"
    path = "organs.Axis.growth." * key
    @test version in available_models(:Axis)
    function profile(model; extra...)
        doc = TOML.parsefile(coffee)
        only(doc["templates"])["organs"]["Axis"]["growth"] = Dict{String,Any}(
            "model" => model, "growth_age" => 2,
            "growth_unit_knots" => [2], "growth_rate_factors" => [1.],
            "length_unit_knots" => [1, 3], "length_unit_factors" => [1., 0.8],
            "axis_length_log_sd" => [0.2, 0.2],
            (String(k) => v for (k,v) in extra)...,
        )
        read_profile(IOBuffer(sprint(io -> TOML.print(io, doc))); source=coffee)
    end
    old = profile("AMAPSim.AxisGrowth@2")
    @test_throws ArgumentError profile(version)
    sd = [0.3, 0.]
    p = profile(version; plant_length_log_sd=sd)
    q = read_profile(seekstart(write_profile(IOBuffer(), p)); source=coffee)
    @test inspect_profile(p) == inspect_profile(q)
    for bad in ([0.2], [0., -0.1], [NaN, 0.], [0., Inf], [true, false], Float64[])
        @test_throws ArgumentError with_parameter(p, path, bad)
    end
    @test_throws ArgumentError AMAPSim.AxisGrowth(; growth_age=2, growth_unit_knots=[2],
        growth_rate_factors=[1.], plant_length_log_sd=sd)
    function ancestor(n, sym)
        while M.symbol(n) !== sym
            n = M.parent(n)
        end
        n
    end
    internodes(x) = Dict(M.node_id(n) => n for n in M.traverse(x.result.topology.plant, identity)
                          if M.symbol(n) === :Internode)
    lengths(x) = Dict(i => n[:Length] for (i,n) in internodes(x))
    areas(x) = Dict(M.node_id(n) => n[:EstimatedLeafAreaCm2]
                    for n in M.traverse(profile_geometry(x; detailed=false), identity)
                    if M.symbol(n) === :Leaf)
    settings(x) = only(run_manifest(x)["plants"])["axis_growth"]
    seed = 2026
    reference = generate_plant(old; seed, stage=3)
    zero_sd = generate_plant(with_parameter(p, path, [0., 0.]); seed, stage=3)
    @test !haskey(settings(reference), key)
    @test settings(zero_sd)[key] == [0., 0.]
    @test lengths(reference) == lengths(zero_sd)
    @test isequal(event_table(reference), event_table(zero_sd))

    # Divide by a run with the same axis variation to isolate the plant term.
    # Its log SD is halved in unit two and zero from unit three onwards.
    function plant_deviate(control, x)
        base = internodes(control)
        after = internodes(x)
        @test keys(base) == keys(after)
        @test isequal(event_table(control), event_table(x))
        deviations = Float64[]
        axis_factors = Dict{Int,Float64}()
        units = Set{Int}()
        for (i,n) in after
            if n[:PhysiologicalAge] != 2
                @test n[:Length] == base[i][:Length]
                continue
            end
            u = ancestor(n, :GrowthUnit)[:GrowthUnitIndex]
            push!(units, u)
            if u >= 3
                @test n[:Length] == base[i][:Length]
                continue
            end
            if u == 1
                axis_factors[M.node_id(ancestor(n, :Axis))] = base[i][:AxisLengthFactor]
            end
            sigma = u == 1 ? 0.3 : 0.15
            ratio = n[:AxisLengthFactor] / base[i][:AxisLengthFactor]
            @test n[:Length] ≈ base[i][:Length] * ratio
            push!(deviations, (log(ratio) + sigma^2 / 2) / sigma)
        end
        @test issubset(1:3, units)
        @test length(unique(values(axis_factors))) > 1
        @test !isempty(deviations)
        @test all(z -> isapprox(z, first(deviations); atol=1e-12), deviations)
        first(deviations)
    end
    direct = generate_plant(p; seed, stage=3)
    z1 = plant_deviate(reference, direct)
    initial = areas(reference)
    @test !isempty(initial) && sum(values(initial)) > 0
    @test areas(direct) == initial
    other = seed + 1
    z2 = plant_deviate(generate_plant(old; seed=other, stage=3),
                       generate_plant(q; seed=other, stage=3))
    @test z1 != z2
    stepped = generate_plant(q; seed)
    advance_to!(stepped, 1.5)
    advance_to!(stepped, 3.)
    @test lengths(stepped) == lengths(direct)
    saved = settings(direct)
    @test saved[key] == sd
    growth = AMAPSim.AxisGrowth(; (Symbol(k) => v for (k,v) in saved)...)
    replay = generate_plant(p.template.parameters; stage=3, seed, axis_growth=growth)
    @test isequal(event_table(direct), event_table(replay))
end
