using AMAPSim, Random, Test

@testset "Founder, growth cycles and polycyclism in the botanical workshop" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    path = joinpath(@__DIR__, "..", "fixtures", "native_originals", "merisier.fpa")
    start = ext.AxisDraft(read(path), basename(path))
    d = ext._axis_set_label(start, 3, "Bourgeon terminal")
    founder = ext._growth_set_founder(d, 3, 32, 2.5, 0.35)
    @test founder.parameters.initialization.initial_physiological_age == 3
    @test founder.parameters.initialization.initial_insertion_angle ≈ 32 * d.parameters.legacy[6].provenance.conversion
    @test founder.parameters.initialization.initial_truncated_internode_length == 2.5
    @test founder.parameters.initialization.initial_truncated_internode_diameter == 0.35
    @test founder.parameters.legacy[115].source_values == d.parameters.legacy[115].source_values
    @test founder.parameters.legacy[116].source_values == d.parameters.legacy[116].source_values
    @test 2 in founder.parameters.legacy[117].positions
    @test ext._growth_value(founder, 117, 3) ≈ 32
    age_only = ext._growth_set_founder(founder, 2, 32, 2.5, 0.35)
    @test ext._growth_value(age_only, 117, 2) ≈ 32
    independent = ext._axis_set_point(age_only, 117, 2, 41)
    dimensions_only = ext._growth_set_founder(independent, 2, 32, 2.9, 0.35)
    @test ext._growth_value(dimensions_only, 117, 2) ≈ 41
    @test founder.labels == d.labels
    @test ext._axis_read_project(ext._axis_project(founder)).bytes == founder.bytes
    @test ext._growth_set_founder(founder, 3, 32.0, 2.5, .35) === founder
    @test_throws ArgumentError ext._growth_set_founder(founder, 1.5, 0, 1, 1)
    @test_throws ArgumentError ext._growth_set_founder(founder, 0, 0, 1, 1)
    @test_throws ArgumentError ext._growth_set_founder(founder, 1, Inf, 1, 1)
    @test_throws ArgumentError ext._growth_set_founder(founder, 1, 0, 1, -1)
    @test read(path) == start.bytes

    ext._growth_check_cycle_distribution(d.parameters)
    poly = ext._axis_set_point(d, 37, 1, 0.0)
    for (n, probs) in ((2, (1,0,0)), (3, (0,1,0)), (4, (0,0,1)), (5, (0,0,0)))
        poly = ext._growth_set_cycle_distribution(poly, 1, probs)
        fresh = ext.AxisDraft(poly.bytes, "reopened.fpa")
        @test AMAPSim.sample_polycyclism(MersenneTwister(1), fresh.parameters, 0).cycle_count == n
    end
    mono = ext._axis_set_point(poly, 37, 1, 1.0)
    @test AMAPSim.sample_polycyclism(MersenneTwister(1), mono.parameters, 0).cycle_count == 1
    appended = ext._growth_set_cycle_distribution(poly, 8, (0.25, 0.5, 0.125))
    @test all(i -> 7 in appended.parameters.legacy[i].positions, 40:42)
    @test [ext._growth_value(appended, i, 8) for i in 40:42] == [0.25, 0.5, 0.125]
    @test ext._growth_set_cycle_distribution(appended, 8, (0.25, 0.5, 0.125)) === appended
    @test_throws ArgumentError ext._growth_set_cycle_distribution(appended, 8, (0.5, 0.5, 0.1))
    @test_throws ArgumentError ext._growth_set_cycle_distribution(appended, 8, (-0.1, 0.5, 0.1))
    @test_throws ArgumentError ext._axis_set_point(appended, 40, 8, .8)
    # Both knots satisfy the total. Immediately before the second knot, a
    # previous-step p2 can overlap an increasing linear p3.
    switch = ext._axis_set_interpolation(ext._axis_set_interpolation(poly, 41, 0), 40, 0)
    switch = ext._growth_set_cycle_distribution(switch, 1, (1,0,0))
    switch = ext._growth_set_cycle_distribution(switch, 2, (0,1,0))
    @test_throws ArgumentError ext._axis_set_interpolation(switch, 41, 1)

    for (cycle, (base, shift)) in pairs(ext._GROWTH_CYCLES)
        # Single-zone cycles with count three and successful elongation give
        # precisely three internodes under each family's actual runtime law.
        changed = d
        for (index, value) in ((base+1, 0), (base+2, 3), (base+3, 1), (shift, 0))
            changed = ext._axis_set_point(changed, index, 1, value)
        end
        sampled = AMAPSim.initialize_cycle(MersenneTwister(1), changed.parameters, 0, cycle, 30)
        @test !sampled.has_neoformed_zone
        @test sampled.preformed_internode_count == 3
        @test all(j -> haskey(ext._GROWTH_RULE_NAMES, j), base:base+9)
        @test all(j -> haskey(ext._GROWTH_RULE_NAMES, j), (shift, shift+1))
    end
end
