module AMAPSim

using Interpolations: Constant, Flat, Gridded, Linear, Previous, extrapolate, interpolate
using SHA

include("parameters/types.jl")
include("parameters/interpolation.jl")
include("parameters/legacy_schema.jl")
include("parameters/legacy_fpa.jl")

export AMAPSimParameters,
    AxisParameters,
    BranchingModelKind,
    InterpolationMode,
    LegacyParameterError,
    LegacyParameterIndex,
    LinearInterpolation,
    LateralProductionParameters,
    LateralProductionZone,
    MarkovModel,
    ParameterCurve,
    ParameterGroup,
    ParameterProvenance,
    ParameterSource,
    ParameterSurface,
    PlantInitialization,
    PreviousStep,
    SemiMarkovModel,
    interpolation_mode,
    legacy_parameter_schema,
    parameter_by_legacy_index,
    parameter_value,
    read_parameters,
    valueat,
    write_parameters

end
