module AMAPSim

import MultiScaleTreeGraph
import PlantGeom
import PlantSimEngine
import Tables
import TOML
import LinearAlgebra

"""
    visualize(plant; kwargs...)

Visualize an AMAPSim topology through PlantGeom. This optional function gains
methods only after Makie or a Makie backend is loaded; Makie is not a core
AMAPSim dependency.
"""
function visualize end

using DataStructures: PriorityQueue
using Distributions: Bernoulli, Binomial, Categorical, Geometric, NegativeBinomial
using Interpolations: Constant, Flat, Gridded, Linear, Previous, extrapolate, interpolate
using MultiScaleTreeGraph: Node,
    NodeMTG,
    index,
    link,
    node_id,
    scale,
    symbol,
    traverse
using PlantGeom: emit_internode!
using Random: AbstractRNG, Xoshiro, rand
using SHA

include("parameters/types.jl")
include("parameters/interpolation.jl")
include("parameters/legacy_schema.jl")
include("parameters/legacy_fpa.jl")
include("stochastic/sampling.jl")
include("development/event_queue.jl")
include("development/kernels.jl")
include("development/branching.jl")
include("development/geometry.jl")
include("topology/schema.jl")
include("models/architecture_development.jl")
include("geometry/reconstruction.jl")
include("outputs/mtg.jl")
include("outputs/tables.jl")
include("outputs/manifest.jl")
include("generation.jl")
include("geometry/secondary_growth.jl")

export AbstractSamplingPolicy,
    AMAPSIM_MTG_SCALES,
    AMAPSIM_MTG_SYMBOLS,
    AMAPSimParameters,
    AMAPSimTopology,
    ApicalBudState,
    ArchitectureCoordinator,
    ArchitectureDevelopment,
    AxisBendingInitialization,
    AxisParameters,
    AxillaryWhorlResult,
    BranchingModelKind,
    BudEvent,
    BudEventQueue,
    CycleInitialization,
    CycleDelayedBranchInitialization,
    CycleDelayedMarkovTransition,
    CycleTailMortalityResult,
    DelayedBranchInitialization,
    DelayedBranchState,
    DelayedMarkovTransition,
    DelayedSemiMarkovState,
    DelayedSemiMarkovTransition,
    DelayedType1,
    DelayedType2,
    DelayedUnbranched,
    EventID,
    GrowthUnitTiming,
    GeneratedPlant,
    InitialDormancy,
    ImmediateBranchInitialization,
    ImmediateMarkovTransition,
    ImmediateSemiMarkovState,
    InternodeDimensions,
    InterpolationMode,
    LegacyLinearInterpolation,
    LegacyParameterError,
    LegacyParameterIndex,
    LinearInterpolation,
    LateralProductionParameters,
    LateralProductionZone,
    MarkovModel,
    NeoformedTestResult,
    ParameterCurve,
    ParameterGroup,
    ParameterProvenance,
    ParameterSource,
    ParameterSurface,
    PlantInitialization,
    PolycyclismResult,
    ProgressivePruningResult,
    PreviousStep,
    PruningAction,
    RemoveTerminalGrowthUnit,
    SemiMarkovModel,
    StandardSampling,
    SympodialTransition,
    TerminalStraighteningState,
    TerminalStraighteningStep,
    TotalAxisPruning,
    TraumaticBranchInitialization,
    TraumaticMarkovTransition,
    TraumaticSemiMarkovState,
    TraumaticSemiMarkovTransition,
    VigorState,
    advance_phyllotaxy,
    advance_by!,
    advance_to!,
    apply_terminal_straightening,
    axis_bending_increment,
    advance_delayed_semimarkov_state,
    advance_vigor,
    advance_immediate_semimarkov_state,
    advance_traumatic_semimarkov_state,
    add_initial_plant!,
    apply_pipe_model!,
    build_model,
    build_initial_topology,
    branch_azimuth,
    branch_insertion_angle,
    build_geometry!,
    cancel_event!,
    event_priority,
    event_table,
    geometry_table,
    generate_plant,
    growth_unit_timing,
    initial_vigor_state,
    initialize_cycle,
    initialize_axis_bending,
    initialize_terminal_straightening,
    interpolation_mode,
    internode_dimensions,
    is_immediate_production_position,
    is_immediate_state_reset_position,
    is_outside_apical_production_window,
    legacy_parameter_schema,
    light_directed_insertion_frame,
    mortality_position,
    normal_axis_insertion_frame,
    parameter_by_legacy_index,
    parameter_value,
    peek_event,
    pop_event!,
    projected_axis_test_count,
    pseudo_plagiotropic_insertion_frame,
    pseudo_plagiotropic_phyllotaxy,
    plagiotropic_insertion_frame,
    plagiotropic_phyllotaxy,
    random_absolute_insertion_angles,
    read_parameters,
    read_plant,
    randomized_insertion_angles,
    reiteration_order,
    secondary_up_insertion_frame,
    run_manifest,
    reschedule_event!,
    sample_bernoulli,
    sample_binomial,
    sample_categorical,
    sample_cycle_delayed_branch_initialization,
    sample_cycle_delayed_markov_state,
    sample_delayed_branch_initialization,
    sample_delayed_markov_state,
    sample_negative_binomial,
    sample_neoformed_test,
    sample_initial_dormancy,
    sample_immediate_branch_initialization,
    sample_immediate_markov_state,
    sample_polycyclism,
    sample_progressive_pruning_step,
    sample_axillary_whorl,
    sample_bud_survival,
    sample_cycle_tail_mortality,
    sample_shifted_count,
    sample_sympodial_direction_sign,
    sample_sympodial_transition,
    sample_traumatic_branch_initialization,
    sample_traumatic_markov_state,
    schedule_event!,
    single_internode_bending_angle,
    snapshot_table,
    summary_table,
    synthesize_projection_metadata!,
    sympodial_angle,
    topology_signature,
    valueat,
    visualize,
    write_plant,
    write_run_manifest,
    write_parameters

end
