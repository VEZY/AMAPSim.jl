@testmodule ParameterRecordStorageFixtures begin
    using AMAPSim

    function records()
        provenance = AMAPSim.ParameterProvenance()
        positions = [0.0]
        values = Float32[1.5]
        source_positions = [1.0]
        source_values = [1.5]
        curve = AMAPSim.ParameterCurve{Float32,Nothing}(
            positions, values, AMAPSim.PreviousStep, nothing,
            source_positions, source_values, provenance,
        )
        ages = [0.0]
        curves = AMAPSim.AbstractParameterCurve{Float32}[curve]
        source_ages = [1.0]
        dummy_values = [0.0]
        surface = AMAPSim.ParameterSurface{Float32}(
            ages, curves, AMAPSim.PreviousStep, source_ages, dummy_values, provenance,
        )
        scalar_value = BigFloat("1.25")
        scalar = AMAPSim.ScalarParameter{BigFloat}(scalar_value, 1.25, provenance)
        group_values = (curve=curve, surface=surface, scalar=scalar)
        group = AMAPSim.ParameterGroup(group_values)
        zone = AMAPSim.LateralProductionZone(1, group)
        lateral = AMAPSim.LateralProductionParameters(
            "Reference record", group, ntuple(_ -> AMAPSim.MarkovModel, 4), (zone,),
        )
        return (; curve, surface, scalar, group, lateral, positions, values,
            source_positions, source_values, ages, curves, source_ages, dummy_values,
            scalar_value, group_values, provenance)
    end
end

@testitem "Parameter records retain constant field bindings" setup=[ParameterRecordStorageFixtures] begin
    using .ParameterRecordStorageFixtures: records
    fixture = records()
    for record in (fixture.curve, fixture.surface, fixture.scalar,
        fixture.group, fixture.lateral)
        for name in fieldnames(typeof(record))
            original = getfield(record, name)
            @test_throws ErrorException setfield!(record, name, original)
            @test getfield(record, name) === original
        end
    end
end

@testitem "Parameter records preserve numeric types and shallow array aliases" setup=[ParameterRecordStorageFixtures] begin
    using .ParameterRecordStorageFixtures: records
    fixture = records()
    curve, surface = fixture.curve, fixture.surface
    @test curve.values === fixture.values
    @test curve.positions === fixture.positions
    @test curve.source_positions === fixture.source_positions
    @test curve.source_values === fixture.source_values
    @test surface.curves === fixture.curves
    @test surface.physiological_ages === fixture.ages
    @test surface.source_physiological_ages === fixture.source_ages
    @test surface.source_dummy_values === fixture.dummy_values
    @test curve.provenance === fixture.provenance
    @test surface.provenance === fixture.provenance
    @test getfield(fixture.group, :values) === fixture.group_values
    @test fixture.group.curve === curve
    @test fixture.lateral.global_parameters === fixture.group
    @test only(fixture.lateral.zones).branching === fixture.group
    @test AMAPSim.valueat(curve, 0) === 1.5f0
    @test AMAPSim.valueat(surface, 0, 0) === 1.5f0
    @test AMAPSim.parameter_value(fixture.scalar) === fixture.scalar_value
    @test AMAPSim.parameter_value(fixture.scalar) isa BigFloat

    fixture.values[1] = 2.5f0
    @test AMAPSim.valueat(fixture.group.curve, 0) === 2.5f0
    @test AMAPSim.valueat(fixture.group.surface, 0, 0) === 2.5f0
end

@testitem "Parsed reference records retain legacy identity and canonical FPA serialization" setup=[ParameterFixtures] begin
    for path in (
        ("rauh_stage2_extended_profile_replay", "rauh_stage2", "input.fpa"),
        ("categorical_profile_replay", "merisier_stage2", "input.fpa"),
    )
        parameters = AMAPSim.read_parameters(joinpath(pkgdir(AMAPSim), "test", "fixtures", path...))
        groups = Any[getfield(parameters.axis, name) for name in fieldnames(typeof(parameters.axis))]
        for lateral in parameters.lateral_productions
            push!(groups, lateral.global_parameters)
            append!(groups, (zone.branching for zone in lateral.zones))
        end
        for group in groups, name in propertynames(group)
            record = getproperty(group, name)
            @test AMAPSim.parameter_by_legacy_index(parameters, record.provenance.legacy_index) === record
        end
    end

    expected = ParameterFixtures.synthetic_fpa()
    parameters = AMAPSim.read_parameters(IOBuffer(expected); source="reference-records.fpa")
    output = IOBuffer()
    AMAPSim._write_legacy_parameters(output, parameters)
    serialized = String(take!(output))
    @test serialized == expected
    reparsed = AMAPSim.read_parameters(IOBuffer(serialized); source="reference-records-roundtrip.fpa")
    @test AMAPSim.valueat(reparsed.axis.growth.local_growth_rhythm, 0) === 0.5
    @test AMAPSim.valueat(reparsed.axis.topology.survival_probability, 0, 0) === 0.5
    @test reparsed.axis.growth.local_growth_rhythm !== parameters.axis.growth.local_growth_rhythm
    AMAPSim._write_legacy_parameters(output, reparsed)
    @test String(take!(output)) == expected
end
