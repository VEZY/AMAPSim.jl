if !isdefined(@__MODULE__, :AMAPSimRuntimeParameters)
    include("runtime_parameters.jl")
end

module AMAPSimRuntimeParameterTests

using AMAPSim, Test
const RP = getfield(parentmodule(@__MODULE__), :AMAPSimRuntimeParameters)

struct UnsupportedCurve <: AMAPSim.AbstractParameterCurve{Float64} end

# Called only for deliberately nonfinite evaluation coordinates. A missing
# method/binding or any other setup failure must stop the run immediately.
function argument_error(f)
    try
        f()
    catch exception
        exception isa ArgumentError || rethrow()
        return (typeof(exception), sprint(showerror, exception))
    end
    error("expected an ArgumentError for a nonfinite coordinate")
end

function preflight()
    for name in (:ParameterCurve, :ParameterSurface, :ScalarParameter,
        :ParameterProvenance, :PreviousStep, :LinearInterpolation, :valueat,
        :parameter_value, :parameter_by_legacy_index)
        isdefined(AMAPSim, name) || error("AMAPSim.$name is required by this test")
    end
    provenance = AMAPSim.ParameterProvenance()
    curve = AMAPSim.ParameterCurve{Float32,Nothing}([0.0], Float32[1.5],
        AMAPSim.PreviousStep, nothing, [0.0], [1.5], provenance)
    reference = RP.RuntimeCurveRef(curve)
    AMAPSim.valueat(curve, 0) === 1.5f0 || error("raw Float32 curve sanity check failed")
    AMAPSim.valueat(reference, 0) === 1.5f0 || error("runtime Float32 curve sanity check failed")
    AMAPSim.parameter_value(reference, 0) === 1.5f0 || error("runtime curve API sanity check failed")
    surface = AMAPSim.ParameterSurface([0.0], [curve])
    AMAPSim.valueat(RP.RuntimeSurfaceRef(surface), 0, 0) === 1.5f0 ||
        error("runtime surface API sanity check failed")
    scalar = AMAPSim.ScalarParameter{Float32}(1.5f0, 1.5, provenance)
    AMAPSim.parameter_value(RP.RuntimeScalarRef(scalar)) === 1.5f0 ||
        error("runtime scalar API sanity check failed")
    return nothing
end

function check_parameter(source, reference)
    @test RP.source_parameter(reference) === source
    @test propertynames(reference) == propertynames(source)
    for property in propertynames(source)
        @test getproperty(reference, property) === getproperty(source, property)
    end
    if source isa AMAPSim.ParameterCurve
        positions = (-1.0, 0.0, 0.25, 1.0, 2.0, last(source.positions) + 1.0)
        for position in positions
            expected = AMAPSim.valueat(source, position)
            actual = AMAPSim.valueat(reference, position)
            @test isequal(actual, expected)
            @test typeof(actual) === typeof(expected)
            @test isequal(reference(position), expected)
            @test isequal(AMAPSim.parameter_value(reference, position), expected)
        end
        for position in (-Inf, Inf, NaN)
            @test argument_error(() -> AMAPSim.valueat(reference, position)) ==
                  argument_error(() -> AMAPSim.valueat(source, position))
        end
    elseif source isa AMAPSim.ParameterSurface
        for age in (-1.0, 0.0, 0.5, 1.0, last(source.physiological_ages) + 1.0), position in (-1.0, 0.0, 0.25, 1.0, 2.0)
            expected = AMAPSim.valueat(source, age, position)
            actual = AMAPSim.valueat(reference, age, position)
            @test isequal(actual, expected)
            @test typeof(actual) === typeof(expected)
            @test isequal(reference(age, position), expected)
            @test isequal(AMAPSim.parameter_value(reference, age, position), expected)
            @test AMAPSim._next_surface_control_position(reference, age, position) ==
                  AMAPSim._next_surface_control_position(source, age, position)
        end
        for coordinate in (-Inf, Inf, NaN)
            @test argument_error(() -> AMAPSim.valueat(reference, coordinate, 0.0)) ==
                  argument_error(() -> AMAPSim.valueat(source, coordinate, 0.0))
            @test argument_error(() -> AMAPSim.valueat(reference, 0.0, coordinate)) ==
                  argument_error(() -> AMAPSim.valueat(source, 0.0, coordinate))
        end
        @test AMAPSim._fpa_maximum_absolute_parameter_value(reference) ==
              AMAPSim._fpa_maximum_absolute_parameter_value(source)
    elseif source isa AMAPSim.ScalarParameter
        @test isequal(AMAPSim.parameter_value(reference), AMAPSim.parameter_value(source))
        @test typeof(AMAPSim.parameter_value(reference)) === typeof(AMAPSim.parameter_value(source))
    end
end

function check_group(source, prepared)
    @test keys(source) == keys(prepared)
    for name in keys(source)
        check_parameter(getproperty(source, name), getproperty(prepared, name))
    end
end

function run_tests()
    preflight()
    return @testset "Runtime parameter references preserve the parsed model" begin
        for relative_path in (
            "test/fixtures/rauh_stage2_extended_profile_replay/rauh_stage2/input.fpa",
            "test/fixtures/categorical_profile_replay/merisier_stage2/input.fpa",
        )
            parsed = AMAPSim.read_parameters(joinpath(pkgdir(AMAPSim), relative_path))
            prepared = RP.prepare_runtime_parameters(parsed)
            @test prepared isa AMAPSim.AMAPSimParameters
            @test prepared.source === parsed.source
            @test prepared.initialization === parsed.initialization
            @test prepared.legacy === parsed.legacy
            @test length(prepared.lateral_productions) == length(parsed.lateral_productions)
            @test sizeof(prepared.axis) < sizeof(parsed.axis)
            for field in fieldnames(typeof(parsed.axis))
                check_group(getfield(parsed.axis, field), getfield(prepared.axis, field))
            end
            for (source, runtime) in zip(parsed.lateral_productions, prepared.lateral_productions)
                @test runtime.name == source.name
                @test runtime.branching_models == source.branching_models
                @test runtime.organ_symbol === source.organ_symbol
                check_group(source.global_parameters, runtime.global_parameters)
                @test length(source.zones) == length(runtime.zones)
                for (zone, runtime_zone) in zip(source.zones, runtime.zones)
                    @test zone.index === runtime_zone.index
                    check_group(zone.branching, runtime_zone.branching)
                end
            end
            # Export and legacy lookup use the untouched original records.
            before = IOBuffer();after = IOBuffer()
            AMAPSim._write_legacy_parameters(before, parsed)
            AMAPSim._write_legacy_parameters(after, prepared)
            @test take!(before) == take!(after)
            for key in keys(parsed.legacy)
                @test AMAPSim.parameter_by_legacy_index(prepared, key) === AMAPSim.parameter_by_legacy_index(parsed, key)
            end
            second = RP.prepare_runtime_parameters(parsed)
            @test prepared.axis.topology.maximum_axis_physiological_age !==
                  second.axis.topology.maximum_axis_physiological_age
            @test RP.source_parameter(prepared.axis.topology.maximum_axis_physiological_age) ===
                  RP.source_parameter(second.axis.topology.maximum_axis_physiological_age)
            @test_throws ArgumentError RP.prepare_runtime_parameters(prepared)

            invalid_group = AMAPSim.ParameterGroup((unsupported=UnsupportedCurve(),))
            invalid_axis = AMAPSim.AxisParameters(invalid_group, parsed.axis.differentiation,
                parsed.axis.growth, parsed.axis.geometry)
            unsupported = AMAPSim.AMAPSimParameters(parsed.source, parsed.initialization,
                invalid_axis, parsed.lateral_productions, parsed.legacy)
            @test_throws ArgumentError RP.prepare_runtime_parameters(unsupported)
        end

        @testset "Generic numerical payload and shallow aliases" begin
            provenance = AMAPSim.ParameterProvenance()
            curve = AMAPSim.ParameterCurve{Float32,Nothing}([0.0], Float32[1.5],
                AMAPSim.PreviousStep, nothing, [0.0], [1.5], provenance)
            reference = RP.RuntimeCurveRef(curve)
            check_parameter(curve, reference)
            @test AMAPSim.valueat(curve, 0) === 1.5f0
            @test AMAPSim.valueat(reference, 0) === 1.5f0
            linear = AMAPSim.ParameterCurve([0.0, 2.0], [1.0, 5.0];
                interpolation=AMAPSim.LinearInterpolation)
            @test AMAPSim.valueat(linear, 0.5) === 2.0
            @test AMAPSim.valueat(RP.RuntimeCurveRef(linear), 0.5) === 2.0
            @test reference.values === curve.values
            curve.values[1] = 2.5f0
            @test AMAPSim.valueat(reference, 0) === 2.5f0
            scalar = AMAPSim.ScalarParameter{BigFloat}(BigFloat("1.25"), 1.25, provenance)
            check_parameter(scalar, RP.RuntimeScalarRef(scalar))
        end
    end
end

end # module AMAPSimRuntimeParameterTests
