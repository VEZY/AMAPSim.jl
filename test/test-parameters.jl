@testmodule ParameterFixtures begin
    using AMAPSim.Modeling
    using AMAPSim

    function parameter_value(spec, overrides)
        return get(overrides, spec.name, 0.5)
    end

    function curve_line(spec, overrides, modes)
        mode = get(modes, spec.name, 0)
        value = parameter_value(spec, overrides)
        return "$mode 1 1 $value"
    end

    function surface_line(spec, overrides, modes)
        outer_mode, inner_mode = get(modes, spec.name, (0, 0))
        value = parameter_value(spec, overrides)
        return "$outer_mode 1 1 0 $inner_mode 1 1 $value"
    end

    parameter_line(spec, overrides, modes) =
        spec.kind == :curve ? curve_line(spec, overrides, modes) :
        surface_line(spec, overrides, modes)

    function synthetic_fpa(;
        lateral_count=1,
        overrides=Dict{Symbol,Float64}(),
        modes=Dict{Symbol,Any}(),
        line_overrides=Dict{Symbol,String}(),
        trailing="",
    )
        lines = String[
            "#AMAPSIM parameter file Version 2",
            "Synthetic parameter set",
            "10",
            "1",
            string(get(overrides, :initial_insertion_angle, 0)),
            "0.25",
            string(lateral_count),
            "0.1",
        ]
        append!(
            lines,
            get(line_overrides, spec.name, parameter_line(spec, overrides, modes)) for
            spec in AMAPSim.LEGACY_AXIS_SPECS
        )
        for lateral in 1:lateral_count
            push!(lines, "Lateral production $lateral")
            append!(
                lines,
                get(line_overrides, spec.name, parameter_line(spec, overrides, modes)) for
                spec in AMAPSim.LEGACY_LATERAL_GLOBAL_SPECS
            )
            push!(lines, "0 1 0 1")
            for _ in 1:AMAPSim.LEGACY_ZONE_COUNT
                append!(
                    lines,
                    get(line_overrides, spec.name, parameter_line(spec, overrides, modes)) for
                    spec in AMAPSim.LEGACY_ZONE_SPECS
                )
            end
        end
        isempty(trailing) || push!(lines, trailing)
        return join(lines, '\n') * '\n'
    end
end

@testitem "Parameter interpolation preserves legacy boundaries" begin
    using AMAPSim.Modeling
    step = ParameterCurve([0, 2, 5], [1, 3, 9]; interpolation=PreviousStep)
    linear = ParameterCurve([0, 2, 5], [1, 3, 9]; interpolation=LinearInterpolation)

    @test valueat(step, -10) == 1
    @test valueat(step, 0) == 1
    @test valueat(step, 2) == 3
    @test valueat(step, 3) == 3
    @test valueat(step, 10) == 9
    @test valueat(linear, 3) == 5
    @test valueat(linear, -1) == 1
    @test valueat(linear, 7) == 9

    curves = AMAPSim.AbstractParameterCurve{Float64}[step, linear]
    surface_step = ParameterSurface([0, 4], curves; interpolation=PreviousStep)
    surface_linear = ParameterSurface([0, 4], curves; interpolation=LinearInterpolation)
    @test valueat(surface_step, 2, 3) == 3
    @test valueat(surface_step, 4, 3) == 5
    @test valueat(surface_linear, 2, 3) == 4
    @test valueat(surface_linear, -1, 3) == 3
    @test valueat(surface_linear, 9, 3) == 5
end

@testitem "Parameter constructors reject invalid grids and modes" begin
    using AMAPSim.Modeling
    @test_throws ArgumentError ParameterCurve(Int[], Float64[])
    @test_throws ArgumentError ParameterCurve([0, 0], [1, 2])
    @test_throws ArgumentError ParameterCurve([0, 1], [1, Inf])
    @test_throws ArgumentError ParameterCurve([0, 1], [1, 2]; interpolation=3)
end

@testitem "Legacy mode 2 preserves its source code and evaluates linearly" begin
    using AMAPSim.Modeling
    curve = ParameterCurve([0, 2], [1, 5]; interpolation=2)
    @test curve.interpolation == LegacyLinearInterpolation
    @test Int(curve.interpolation) == 2
    @test valueat(curve, 1) == 3

    curves = AMAPSim.AbstractParameterCurve{Float64}[
        ParameterCurve([0], [2]),
        ParameterCurve([0], [6]),
    ]
    surface = ParameterSurface([0, 4], curves; interpolation=2)
    @test surface.interpolation == LegacyLinearInterpolation
    @test valueat(surface, 2, 0) == 4
end

@testitem "Version-2 schema covers every lateral-zone offset" begin
    using AMAPSim.Modeling
    schema = legacy_parameter_schema()
    scalar_rows = filter(row -> row.scope == :initialization, schema)
    axis_rows = filter(row -> row.scope == :axis, schema)
    lateral_rows = filter(row -> row.scope == :lateral_global, schema)
    zone_rows = filter(row -> row.scope == :lateral_zone, schema)

    @test length(scalar_rows) == 6
    @test length(axis_rows) == 107
    @test length(unique(row.index for row in axis_rows)) == length(axis_rows)
    @test sort([row.index for row in lateral_rows]) == collect(1:10)
    @test sort([row.index for row in zone_rows]) == collect(1:55)
    @test all(row -> row.unit isa Symbol && row.domain isa Symbol, schema)
end

@testitem "FPA straightening keeps a vertical trunk upright" setup=[ParameterFixtures] begin
    using AMAPSim.Modeling
    text = ParameterFixtures.synthetic_fpa(;
        overrides=Dict(:straightening_angle => 90.0, :initial_organ_insertion_angle => 33.0,
                       :initial_insertion_angle => -1e-12),
    )
    parameters = read_parameters(IOBuffer(text))
    @test parameters.initialization.initial_insertion_angle == deg2rad(-1e-12)
    @test parameters.legacy[6].source_value == -1e-12
    g = parameters.axis.geometry
    target = valueat(g.straightening_angle, 0)
    @test target == π / 2
    @test only(g.straightening_angle.source_values) == 90.0
    @test valueat(g.initial_organ_insertion_angle, 0) ≈ deg2rad(33.0) atol=1e-15 rtol=0
    # In the stage-two Merisier the old conversion introduced a spurious
    # 2.59e-8 rad bend per internode and alternated the azimuth by π.
    state = initialize_terminal_straightening(1.0, 26, target, 26)
    @test state.increment == 0.0
    let frame = [0.0 1.0 0.0; 0.0 0.0 1.0; 1.0 0.0 0.0]
        for _ in 1:26
            frame = AMAPSim._gravity_bending_frame(frame, -state.increment)
            @test frame[:, 1] == [0.0, 0.0, 1.0]
            @test frame[:, 2] == [1.0, 0.0, 0.0]
        end
    end
end

@testitem "Full synthetic version-2 file parses and round-trips" setup=[ParameterFixtures] begin
    using AMAPSim.Modeling
    text = ParameterFixtures.synthetic_fpa()
    parameters = read_parameters(IOBuffer(text); source="synthetic.fpa")

    @test parameters.source.version == 2
    @test parameters.source.plant_name == "Synthetic parameter set"
    @test length(parameters.source.sha256) == 64
    @test parameters.initialization.maximum_age == 10
    @test parameters.initialization.initial_physiological_age == 1
    @test parameters.initialization.initial_insertion_angle == 0.0
    @test parameters.initialization.lateral_production_count == 1
    @test length(parameters.legacy) == 6 + 107 + 120
    @test length(parameters.lateral_productions) == 1
    @test parameters.lateral_productions[1].branching_models == (
        AMAPSim.MarkovModel,
        AMAPSim.SemiMarkovModel,
        AMAPSim.MarkovModel,
        AMAPSim.SemiMarkovModel,
    )
    @test parameters.lateral_productions[1].organ_symbol == :Internode

    source_program = only(parameters.lateral_productions)
    leaf_program = LateralProductionParameters(
        source_program.name,
        source_program.global_parameters,
        source_program.branching_models,
        source_program.zones;
        organ_symbol="Leaf",
    )
    flower_program = LateralProductionParameters(
        source_program.name,
        source_program.global_parameters,
        source_program.branching_models,
        source_program.zones,
        :Flower,
    )
    @test leaf_program.organ_symbol == :Leaf
    @test flower_program.organ_symbol == :Flower
    @test_throws ArgumentError LateralProductionParameters(
        source_program.name,
        source_program.global_parameters,
        source_program.branching_models,
        source_program.zones;
        organ_symbol=" ",
    )
    @test_throws ArgumentError LateralProductionParameters(
        source_program.name,
        source_program.global_parameters,
        source_program.branching_models,
        source_program.zones;
        organ_symbol=1,
    )

    @test valueat(parameters.axis.topology.maximum_branching_order_nature_zero, 20) == 0.5
    @test valueat(parameters.axis.topology.survival_probability, 0, 0) == 0.5
    @test valueat(
        parameters.lateral_productions[1].zones[2].branching.immediate_initial_probability,
        0,
        0,
    ) == 0.5
    @test parameter_by_legacy_index(parameters, 11) ===
          parameters.axis.topology.maximum_branching_order_nature_zero
    @test parameter_by_legacy_index(parameters, 130) ===
          parameters.lateral_productions[1].global_parameters.axillary_probability

    output = IOBuffer()
    AMAPSim._write_legacy_parameters(output, parameters)
    round_tripped = read_parameters(IOBuffer(String(take!(output))); source="roundtrip.fpa")
    @test round_tripped.initialization == parameters.initialization
    @test round_tripped.lateral_productions[1].name ==
          parameters.lateral_productions[1].name
    @test round_tripped.lateral_productions[1].organ_symbol == :Internode
    @test valueat(round_tripped.axis.growth.local_growth_rhythm, 0) ==
          valueat(parameters.axis.growth.local_growth_rhythm, 0)
    @test valueat(
        round_tripped.lateral_productions[1].zones[1].branching.traumatic_initial_probability,
        0,
        0,
    ) == 0.5
end

@testitem "Version-2 curves and surfaces may span physical lines" setup=[ParameterFixtures] begin
    using AMAPSim.Modeling
    text = ParameterFixtures.synthetic_fpa(
        line_overrides=Dict{Symbol,String}(
            :local_growth_rhythm => "0 2 1\n0.25 61 0.5",
            :initial_length_ratio_along_growth_unit =>
                "0 3 1 0 0 1 1 5\n61 0 0 1 1 4\n71 0 0 1 1 3",
        ),
    )
    parameters = read_parameters(IOBuffer(text); source="wrapped-records.fpa")

    @test valueat(parameters.axis.growth.local_growth_rhythm, 0.0) == 0.25
    @test valueat(parameters.axis.growth.local_growth_rhythm, 60.0) == 0.5
    ratio = parameters.axis.geometry.initial_length_ratio_along_growth_unit
    @test valueat(ratio, 0.0, 0.0) == 5.0
    @test valueat(ratio, 60.0, 0.0) == 4.0
    @test valueat(ratio, 70.0, 0.0) == 3.0
    @test ratio.provenance.raw_line ==
          "0 3 1 0 0 1 1 5\n61 0 0 1 1 4\n71 0 0 1 1 3"
end

@testitem "Legacy parser preserves duplicate curve positions" setup=[ParameterFixtures] begin
    using AMAPSim.Modeling
    text = ParameterFixtures.synthetic_fpa(
        line_overrides=Dict{Symbol,String}(
            :axillary_probability => "0 4 1 1 1 0 76 1 78 0",
        ),
    )
    parameters = read_parameters(IOBuffer(text); source="duplicate-position.fpa")
    probability = only(parameters.lateral_productions).global_parameters.axillary_probability

    @test probability.positions == [0.0, 0.0, 75.0, 77.0]
    @test probability.source_positions == [1.0, 1.0, 76.0, 78.0]
    @test valueat(probability, 0) == 1
    @test valueat(probability, 1) == 0
    @test valueat(probability, 75) == 1
    @test valueat(probability, 76) == 1
    @test valueat(probability, 77) == 0
end

@testitem "Version-2 dormancy trials retain their signed law selector" setup=[ParameterFixtures] begin
    using AMAPSim.Modeling
    text = ParameterFixtures.synthetic_fpa(
        overrides=Dict{Symbol,Float64}(:test_dormancy_trial_count => -2.5),
    )
    parameters = read_parameters(IOBuffer(text); source="signed-dormancy.fpa")
    @test valueat(parameters.axis.growth.test_dormancy_trial_count, 0.0) == -2.5
    schema_row = only(
        row for row in legacy_parameter_schema()
        if row.name == :test_dormancy_trial_count
    )
    @test schema_row.domain == :finite
end

@testitem "Version-2 sympody probabilities retain their signed planar mode" setup=[ParameterFixtures] begin
    using AMAPSim.Modeling
    text = ParameterFixtures.synthetic_fpa(
        overrides=Dict{Symbol,Float64}(
            :sympodial_probability_between_growth_units => -0.75,
            :sympodial_probability_between_growth_cycles => -1.0,
        ),
    )
    parameters = read_parameters(IOBuffer(text); source="signed-sympody.fpa")
    topology = parameters.axis.topology
    @test valueat(topology.sympodial_probability_between_growth_units, 0.0) == -0.75
    @test valueat(topology.sympodial_probability_between_growth_cycles, 0.0) == -1.0
    schema_rows = filter(legacy_parameter_schema()) do row
        row.name in (
            :sympodial_probability_between_growth_units,
            :sympodial_probability_between_growth_cycles,
        )
    end
    @test length(schema_rows) == 2
    @test all(row -> row.domain == :signed_probability, schema_rows)

    output = IOBuffer()
    AMAPSim._write_legacy_parameters(output, parameters)
    round_tripped = read_parameters(
        IOBuffer(String(take!(output)));
        source="signed-sympody-roundtrip.fpa",
    )
    @test valueat(
        round_tripped.axis.topology.sympodial_probability_between_growth_units,
        0.0,
    ) == -0.75

    invalid = ParameterFixtures.synthetic_fpa(
        overrides=Dict{Symbol,Float64}(
            :sympodial_probability_between_growth_units => -1.01,
        ),
    )
    @test_throws LegacyParameterError read_parameters(
        IOBuffer(invalid);
        source="invalid-signed-sympody.fpa",
    )
end

@testitem "Version-2 parser reports source-aware validation errors" setup=[ParameterFixtures] begin
    using AMAPSim.Modeling
    future_version = replace(
        ParameterFixtures.synthetic_fpa(),
        "#AMAPSIM parameter file Version 2" => "#AMAPSIM parameter file Version 3";
        count=1,
    )
    future_error = try
        read_parameters(IOBuffer(future_version); source="future-version.fpa")
        nothing
    catch caught
        caught
    end
    @test future_error isa LegacyParameterError
    @test future_error.field == :version
    @test occursin("only version 2 is supported", sprint(showerror, future_error))

    invalid_mode = ParameterFixtures.synthetic_fpa(
        modes=Dict{Symbol,Any}(:maximum_branching_order_nature_zero => 3),
    )
    error = try
        read_parameters(IOBuffer(invalid_mode); source="invalid-mode.fpa")
        nothing
    catch caught
        caught
    end
    @test error isa LegacyParameterError
    @test error.source == "invalid-mode.fpa"
    @test error.field == :maximum_branching_order_nature_zero
    @test occursin("interpolation mode", sprint(showerror, error))

    invalid_probability = ParameterFixtures.synthetic_fpa(
        overrides=Dict(:survival_probability => 1.1),
    )
    @test_throws LegacyParameterError read_parameters(
        IOBuffer(invalid_probability);
        source="invalid-probability.fpa",
    )

    trailing = ParameterFixtures.synthetic_fpa(trailing="unexpected")
    @test_throws LegacyParameterError read_parameters(
        IOBuffer(trailing);
        source="trailing.fpa",
    )
end
