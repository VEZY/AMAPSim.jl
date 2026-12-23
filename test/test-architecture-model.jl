@testmodule ArchitectureModelFixtures begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom
    using PlantSimEngine

    PlantSimEngine.@process "amapsim_increment_driver" verbose = false

    struct IncrementDriver{T} <: AbstractAmapsim_Increment_DriverModel
        value::T
    end

    PlantSimEngine.inputs_(::IncrementDriver) = NamedTuple()
    PlantSimEngine.outputs_(model::IncrementDriver) = (development_increment=zero(model.value),)

    function PlantSimEngine.run!(
        model::IncrementDriver,
        status,
        environment,
        constants=nothing,
        context=nothing,
    )
        status.development_increment = model.value
        return nothing
    end

    PlantSimEngine.@process "amapsim_lifecycle_probe" verbose = false
    PlantSimEngine.@process "amapsim_lifecycle_observer" verbose = false
    PlantSimEngine.@process "amapsim_after_event_observer" verbose = false

    struct LifecycleProbe <: AbstractAmapsim_Lifecycle_ProbeModel end
    struct LifecycleObserver <: AbstractAmapsim_Lifecycle_ObserverModel end
    struct AfterEventObserver <: AbstractAmapsim_After_Event_ObserverModel end

    PlantSimEngine.inputs_(::LifecycleProbe) = NamedTuple()
    PlantSimEngine.outputs_(::LifecycleProbe) = (lifecycle_epoch=0,)

    function PlantSimEngine.run!(
        ::LifecycleProbe,
        status,
        environment,
        constants=nothing,
        context=nothing,
    )
        status.lifecycle_epoch == 0 || return nothing
        nodes = traverse(source_node(context), identity)
        zone = only(node for node in nodes if symbol(node) == :Zone)
        bud = only(node for node in nodes if symbol(node) == :Bud)

        phytomer_status = PlantSimEngine.add_organ!(
            zone,
            context,
            :/,
            :Phytomer,
            7;
            index=2,
            attributes=(
                AxisPhytomerIndex=2,
                GrowthUnitPhytomerIndex=2,
                CyclePhytomerIndex=2,
                ZonePhytomerIndex=2,
                LegacyAxisTestIndex=2,
                LegacyGrowthUnitTestIndex=2,
                LegacyCycleTestIndex=2,
                LegacyZoneTestIndex=2,
                AxisInternodeIndex=2,
                GrowthUnitInternodeIndex=2,
                CycleInternodeIndex=2,
                BranchingState="undifferentiated",
            ),
        )
        phytomer = source_node(context, phytomer_status)

        emit_internode!(
            phytomer,
            context;
            index=1,
            scale=8,
            link=:/,
            length=0.15,
            width=0.01,
            thickness=0.01,
            initial_status=(OrganIndex=1,),
            bump_scene=false,
        )
        PlantSimEngine.remove_object!(PlantSimEngine.runtime_model(context), node_id(bud))
        delete_node!(bud)
        status.lifecycle_epoch = 1
        return nothing
    end

    PlantSimEngine.inputs_(::LifecycleObserver) = (
        lifecycle_epoch=Required(Int),
    )
    PlantSimEngine.outputs_(::LifecycleObserver) = (observation_count=0,)

    function PlantSimEngine.run!(
        ::LifecycleObserver,
        status,
        environment,
        constants=nothing,
        context=nothing,
    )
        status.observation_count += status.lifecycle_epoch
        return nothing
    end

    PlantSimEngine.inputs_(::AfterEventObserver) = NamedTuple()
    PlantSimEngine.outputs_(::AfterEventObserver) = (after_event_observations=0,)

    function PlantSimEngine.run!(
        ::AfterEventObserver,
        status,
        environment,
        constants=nothing,
        context=nothing,
    )
        status.after_event_observations += 1
        return nothing
    end
end

@testmodule BotanicalArchitectureFixtures begin
    using AMAPSim.Modeling
    using AMAPSim

    parameter_value(spec, overrides) = get(overrides, spec.name, 0.5)

    function parameter_line(spec, overrides)
        value = parameter_value(spec, overrides)
        value isa AbstractString && return value
        return spec.kind == :curve ?
               "0 1 1 $value" :
               "0 1 1 0 0 1 1 $value"
    end

    function parameters(;
        two_zone=0.0,
        second_cycle_two_zone=0.5,
        maximum_test_count=2.0,
        preformed_count=2.0,
        second_cycle_preformed_count=0.5,
        preformed_elongation_probability=1.0,
        second_cycle_preformed_elongation_probability=0.5,
        preformed_shift=0.0,
        initial_polycyclism_probability=1.0,
        neoformed_lag=2.0,
        maximum_growth_units=10.0,
        maximum_reference_age=10.0,
        dormancy_aging_mode=0.0,
        growth_unit_dormancy_probability=0.0,
        growth_unit_dormancy_duration=0.0,
        test_dormancy_trial_count=0.0,
        test_dormancy_probability=0.0,
        test_dormancy_lag=0.0,
        nondifferentiation_trial_count=0.0,
        nondifferentiation_probability=0.5,
        nondifferentiation_shift=3.0,
        differentiation_state_1_physiological_age=0.0,
        pruning_lag_after_axis_end=9999.0,
        pruning_lag_after_axis_death=9999.0,
        progressive_pruning_coefficient=0.0,
        survival_probability=1.0,
        topology_counting_base=0.5,
        topology_counting_unit=0.0,
        lateral_nature=10.0,
        axillary_count=1.0,
        axillary_probability=0.0,
        production_start=1.0,
        production_end=99.0,
        branching_direction=0.0,
        bearing_axis_death_influence=0.0,
        immediate_initial_probability=1.0,
        immediate_unbranched_state_probability=1.0,
        immediate_branched_state_probability=1.0,
        immediate_unbranched_minimum_residence=1.0,
        immediate_branched_minimum_residence=0.0,
        immediate_minimum_jump=-2.0,
        immediate_initial_rhythm=1.0,
        immediate_branching_model=0,
        delayed_branching_model=0,
        cycle_delayed_branching_model=0,
        cycle_delayed_initial_probability=0.5,
        cycle_delayed_unbranched_state_probability=1.0,
        cycle_delayed_branched_state_probability=1.0,
        cycle_delayed_minimum_jump=-3.0,
        cycle_delayed_initial_rhythm=1.0,
        traumatic_initial_probability=0.5,
        traumatic_unbranched_state_probability=1.0,
        traumatic_branched_state_probability=1.0,
        traumatic_minimum_jump=-3.0,
        traumatic_initial_rhythm=1.0,
        traumatic_unbranched_minimum_residence=1.0,
        traumatic_branched_minimum_residence=1.0,
        delayed_initial_state_0_probability=1.0,
        delayed_initial_state_1_probability=0.0,
        delayed_state_0_stay_probability=1.0,
        delayed_state_0_to_1_probability=0.0,
        delayed_state_1_stay_probability=1.0,
        delayed_state_1_to_0_probability=0.0,
        delayed_state_2_stay_probability=1.0,
        delayed_state_2_to_0_probability=0.0,
        delayed_type_1_minimum_jump=-3.0,
        delayed_state_0_minimum_residence=0.0,
        delayed_state_1_minimum_residence=1.0,
        delayed_state_2_minimum_residence=0.0,
        maximum_branching_order=10.0,
        maximum_immediate_branching_order=10.0,
        maximum_reiteration_order=10.0,
        geometry_counting_direction=0.0,
        initial_organ_length=0.1,
        length_variation_ratio=1.0,
        length_variation_zone=1.0,
        length_variation_lag=0.0,
        initial_organ_diameter=0.01,
        diameter_variation_ratio=1.0,
        diameter_variation_zone=1.0,
        diameter_variation_lag=0.0,
        initial_length_ratio=1.0,
        initial_diameter_ratio=1.0,
        axillary_phase_angle=0.0,
        phyllotaxy_angle=0.0,
        insertion_type=1.0,
        initial_organ_insertion_angle=0.0,
        insertion_angle_variation_ratio=1.0,
        insertion_angle_variation_zone=1.0,
        insertion_angle_variation_lag=0.0,
        sympodial_probability_between_growth_units=0.0,
        sympodial_probability_between_growth_cycles=0.0,
        initial_sympodial_angle=0.0,
        final_sympodial_angle=0.0,
        sympodial_angle_variation_zone=0.0,
        young_modulus=1.0e8,
        bending_force_location_ratio=1.0,
        conicity=0.0,
        straightening_angle=0.0,
        straightening_zone=0.0,
        organ_bending_angle=0.0,
        bearing_axis_deviation_angle=0.0,
        geometric_randomness_ratio=0.0,
    )
        overrides = Dict{Symbol,Any}(
            :maximum_test_count => maximum_test_count,
            :maximum_growth_unit_count => maximum_growth_units,
            :maximum_axis_physiological_age => maximum_reference_age,
            :dormancy_aging_mode => dormancy_aging_mode,
            :growth_unit_dormancy_probability =>
                growth_unit_dormancy_probability,
            :growth_unit_dormancy_duration => growth_unit_dormancy_duration,
            :test_dormancy_trial_count => test_dormancy_trial_count,
            :test_dormancy_probability => test_dormancy_probability,
            :test_dormancy_lag => test_dormancy_lag,
            :pruning_lag_after_axis_end => pruning_lag_after_axis_end,
            :pruning_lag_after_axis_death => pruning_lag_after_axis_death,
            :progressive_pruning_coefficient => progressive_pruning_coefficient,
            :maximum_branching_order_nature_zero => maximum_branching_order,
            :maximum_immediate_branching_order =>
                maximum_immediate_branching_order,
            :maximum_reiteration_order => maximum_reiteration_order,
            :survival_probability => survival_probability,
            :topology_counting_base => topology_counting_base,
            :topology_counting_unit => topology_counting_unit,
            :local_growth_rhythm => 1.0,
            :initial_polycyclism_probability => initial_polycyclism_probability,
            :remaining_monocyclic_probability => 1.0,
            :remaining_polycyclic_probability => 1.0,
            :two_cycle_probability => 1.0,
            :three_cycle_probability => 0.0,
            :four_cycle_probability => 0.0,
            :first_cycle_two_zone_probability => two_zone,
            :second_cycle_two_zone_probability => second_cycle_two_zone,
            :first_cycle_preformed_test_count => preformed_count,
            :first_cycle_preformed_elongation_probability =>
                preformed_elongation_probability,
            :first_cycle_preformed_distribution_shift => preformed_shift,
            :first_cycle_secondary_preformed_test_count => 0.0,
            :first_cycle_secondary_preformed_elongation_probability => 1.0,
            :second_cycle_preformed_test_count => second_cycle_preformed_count,
            :second_cycle_preformed_elongation_probability =>
                second_cycle_preformed_elongation_probability,
            :first_cycle_neoformed_distribution_shift => 0.0,
            :first_cycle_neoformed_test_lag => neoformed_lag,
            :first_cycle_neoformed_maximum_test_count => 0.0,
            :first_cycle_neoformed_test_probability => 0.5,
            :first_cycle_neoformed_elongation_probability => 0.5,
            :nondifferentiation_trial_count =>
                nondifferentiation_trial_count,
            :nondifferentiation_probability =>
                nondifferentiation_probability,
            :nondifferentiation_shift => nondifferentiation_shift,
            :differentiation_state_count => 1.0,
            :differentiation_state_1_frequency => 1.0,
            :differentiation_state_1_physiological_age =>
                differentiation_state_1_physiological_age,
            :geometry_counting_direction => geometry_counting_direction,
            :initial_organ_length => initial_organ_length,
            :length_variation_ratio => length_variation_ratio,
            :length_variation_zone => length_variation_zone,
            :length_variation_lag => length_variation_lag,
            :initial_organ_diameter => initial_organ_diameter,
            :diameter_variation_ratio => diameter_variation_ratio,
            :diameter_variation_zone => diameter_variation_zone,
            :diameter_variation_lag => diameter_variation_lag,
            :initial_length_ratio_along_growth_unit => initial_length_ratio,
            :initial_diameter_ratio_along_growth_unit => initial_diameter_ratio,
            :axillary_phase_angle => axillary_phase_angle,
            :phyllotaxy_angle => phyllotaxy_angle,
            :insertion_type => insertion_type,
            :initial_organ_insertion_angle => initial_organ_insertion_angle,
            :insertion_angle_variation_ratio => insertion_angle_variation_ratio,
            :insertion_angle_variation_zone => insertion_angle_variation_zone,
            :insertion_angle_variation_lag => insertion_angle_variation_lag,
            :sympodial_probability_between_growth_units =>
                sympodial_probability_between_growth_units,
            :sympodial_probability_between_growth_cycles =>
                sympodial_probability_between_growth_cycles,
            :initial_sympodial_angle => initial_sympodial_angle,
            :final_sympodial_angle => final_sympodial_angle,
            :sympodial_angle_variation_zone => sympodial_angle_variation_zone,
            :young_modulus => young_modulus,
            :bending_force_location_ratio => bending_force_location_ratio,
            :conicity => conicity,
            :straightening_angle => straightening_angle,
            :straightening_zone => straightening_zone,
            :organ_bending_angle => organ_bending_angle,
            :bearing_axis_deviation_angle => bearing_axis_deviation_angle,
            :geometric_randomness_ratio => geometric_randomness_ratio,
            :nature => lateral_nature,
            :axillary_count => axillary_count,
            :axillary_probability => axillary_probability,
            :production_start => production_start,
            :production_end => production_end,
            :delayed_branch_counting_direction => branching_direction,
            :bearing_axis_death_influence => bearing_axis_death_influence,
            :immediate_initial_probability => immediate_initial_probability,
            :immediate_unbranched_state_probability =>
                immediate_unbranched_state_probability,
            :immediate_branched_state_probability =>
                immediate_branched_state_probability,
            :immediate_unbranched_residence_trial_count => 0.0,
            :immediate_unbranched_minimum_residence =>
                immediate_unbranched_minimum_residence,
            :immediate_branched_residence_trial_count => 0.0,
            :immediate_branched_minimum_residence =>
                immediate_branched_minimum_residence,
            :immediate_minimum_jump => immediate_minimum_jump,
            :immediate_jump_variation_count => 0.0,
            :immediate_jump_variation_probability => 0.0,
            :immediate_initial_rhythm => immediate_initial_rhythm,
            :cycle_delayed_minimum_jump => cycle_delayed_minimum_jump,
            :cycle_delayed_jump_variation_count => 0.0,
            :cycle_delayed_jump_variation_probability => 0.0,
            :cycle_delayed_initial_rhythm => cycle_delayed_initial_rhythm,
            :cycle_delayed_initial_probability =>
                cycle_delayed_initial_probability,
            :cycle_delayed_unbranched_state_probability =>
                cycle_delayed_unbranched_state_probability,
            :cycle_delayed_branched_state_probability =>
                cycle_delayed_branched_state_probability,
            :traumatic_initial_probability => traumatic_initial_probability,
            :traumatic_unbranched_state_probability =>
                traumatic_unbranched_state_probability,
            :traumatic_branched_state_probability =>
                traumatic_branched_state_probability,
            :traumatic_minimum_jump => traumatic_minimum_jump,
            :traumatic_jump_variation_count => 0.0,
            :traumatic_jump_variation_probability => 0.0,
            :traumatic_initial_rhythm => traumatic_initial_rhythm,
            :traumatic_unbranched_residence_trial_count => 0.0,
            :traumatic_unbranched_minimum_residence =>
                traumatic_unbranched_minimum_residence,
            :traumatic_branched_residence_trial_count => 0.0,
            :traumatic_branched_minimum_residence =>
                traumatic_branched_minimum_residence,
            :delayed_type_1_minimum_jump => delayed_type_1_minimum_jump,
            :delayed_type_1_jump_variation_count => 0.0,
            :delayed_type_1_jump_variation_probability => 0.0,
            :delayed_type_1_initial_rhythm => 1.0,
            :delayed_type_2_minimum_jump => -4.0,
            :delayed_type_2_jump_variation_count => 0.0,
            :delayed_type_2_jump_variation_probability => 0.0,
            :delayed_type_2_initial_rhythm => 1.0,
            :delayed_initial_state_0_probability =>
                delayed_initial_state_0_probability,
            :delayed_initial_state_1_probability =>
                delayed_initial_state_1_probability,
            :delayed_state_0_stay_probability =>
                delayed_state_0_stay_probability,
            :delayed_state_0_to_1_probability =>
                delayed_state_0_to_1_probability,
            :delayed_state_1_stay_probability =>
                delayed_state_1_stay_probability,
            :delayed_state_1_to_0_probability =>
                delayed_state_1_to_0_probability,
            :delayed_state_2_stay_probability =>
                delayed_state_2_stay_probability,
            :delayed_state_2_to_0_probability =>
                delayed_state_2_to_0_probability,
            :delayed_state_0_residence_trial_count => 0.0,
            :delayed_state_0_minimum_residence =>
                delayed_state_0_minimum_residence,
            :delayed_state_1_residence_trial_count => 0.0,
            :delayed_state_1_minimum_residence =>
                delayed_state_1_minimum_residence,
            :delayed_state_2_residence_trial_count => 0.0,
            :delayed_state_2_minimum_residence =>
                delayed_state_2_minimum_residence,
        )
        lines = String[
            "#AMAPSIM parameter file Version 2",
            "Deterministic botanical model",
            "10",
            "1",
            "0",
            "0.25",
            "1",
            "0.1",
        ]
        append!(
            lines,
            parameter_line(spec, overrides) for spec in AMAPSim.LEGACY_AXIS_SPECS
        )
        push!(lines, "Synthetic lateral production")
        append!(
            lines,
            parameter_line(spec, overrides) for
            spec in AMAPSim.LEGACY_LATERAL_GLOBAL_SPECS
        )
        push!(
            lines,
            "$delayed_branching_model $immediate_branching_model " *
            "$cycle_delayed_branching_model 0",
        )
        for _ in 1:AMAPSim.LEGACY_ZONE_COUNT
            append!(
                lines,
                parameter_line(spec, overrides) for spec in AMAPSim.LEGACY_ZONE_SPECS
            )
        end
        return read_parameters(
            IOBuffer(join(lines, '\n') * '\n');
            source="botanical-test.fpa",
        )
    end

    function with_organ_symbol(parameters, organ_symbol)
        lateral_productions = [
            LateralProductionParameters(
                lateral.name,
                lateral.global_parameters,
                lateral.branching_models,
                lateral.zones;
                organ_symbol,
            ) for lateral in parameters.lateral_productions
        ]
        return AMAPSimParameters(
            parameters.source,
            parameters.initialization,
            parameters.axis,
            lateral_productions,
            parameters.legacy,
        )
    end
end

@testitem "ArchitectureDevelopment has an explicit direct model contract" begin
    using AMAPSim.Modeling
    using PlantSimEngine

    model = ArchitectureDevelopment{Float32}()
    queue = BudEventQueue{Float32}()
    first_event = schedule_event!(queue, 10, 0.5f0, :noop)
    schedule_event!(queue, 10, 1.0f0, :noop)
    status = Status(
        development_increment=0.75f0,
        event_queue=queue,
        development_time=0.0f0,
        processed_events=0,
        last_event_id=UInt64(0),
    )

    @test PlantSimEngine.inputs_(model).development_increment == Required(Float32)
    @test PlantSimEngine.inputs_(model).event_queue == Required(BudEventQueue{Float32})
    @test PlantSimEngine.outputs_(model).development_time === 0.0f0
    @test PlantSimEngine.process(model) == :architecture_development

    PlantSimEngine.run!(model, status, nothing)
    @test status.development_time === 0.75f0
    @test status.processed_events == 1
    @test status.last_event_id == first_event.value
    @test length(status.event_queue) == 1

    status.development_increment = -1.0f0
    @test_throws DomainError PlantSimEngine.run!(model, status, nothing)
    @test status.development_time === 0.75f0
end

@testitem "Lateral child state preserves the declared organ symbol without changing draws" setup=[
    BotanicalArchitectureFixtures,
] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine
    using Random: Xoshiro, rand

    parameters = BotanicalArchitectureFixtures.parameters()
    initializations = (
        ImmediateBranchInitialization(0.0, 1.0, 1.0, false),
        DelayedBranchInitialization(DelayedType1, 0.0, 1.0, 1.0, false),
        CycleDelayedBranchInitialization(0.0, 1.0, 1.0, false),
        TraumaticBranchInitialization(0.0, 1.0, 1.0, false),
    )
    symbols = (:Internode, :Leaf, :Flower)

    for initialization in initializations
        states = map(symbols) do organ_symbol
            rng = Xoshiro(2026)
            state = AMAPSim._initialize_lateral_bud_state(
                rng,
                parameters,
                Float64,
                initialization,
                organ_symbol,
            )
            return (; state, next_draw=rand(rng))
        end
        @test getfield.(getfield.(states, :state), :organ_symbol) == symbols
        reference = first(states)
        for candidate in Iterators.drop(states, 1)
            @test candidate.next_draw == reference.next_draw
            for field in fieldnames(ApicalBudState{Float64})
                field === :organ_symbol && continue
                @test isequal(
                    getfield(candidate.state, field),
                    getfield(reference.state, field),
                )
            end
        end
    end

    explicit_state = AMAPSim._initialize_lateral_bud_state(
        Xoshiro(17),
        parameters,
        Float64,
        first(initializations),
        :Leaf,
    )
    current_layout_values = ntuple(
        index -> getfield(explicit_state, index),
        fieldcount(ApicalBudState{Float64}) - 1,
    )
    current_default_state = ApicalBudState{Float64}(current_layout_values...)
    @test current_default_state.organ_symbol == :Internode
    inferred_current_state = ApicalBudState(current_layout_values...)
    @test inferred_current_state isa ApicalBudState{Float64}
    @test inferred_current_state.organ_symbol == :Internode
    convertible_values = Base.setindex(
        Base.setindex(
            Base.setindex(current_layout_values, Int(explicit_state.bud_id), 1),
            Float32(explicit_state.rhythm),
            3,
        ),
        Float32(explicit_state.time_per_test),
        17,
    )
    converted_legacy_state = ApicalBudState{Float64}(convertible_values...)
    @test converted_legacy_state.bud_id == explicit_state.bud_id
    @test converted_legacy_state.rhythm == explicit_state.rhythm
    @test converted_legacy_state.time_per_test == explicit_state.time_per_test
    @test converted_legacy_state.organ_symbol == :Internode
    float32_values = Base.setindex(
        current_layout_values,
        Float32(explicit_state.time_per_test),
        17,
    )
    inferred_float32_state = ApicalBudState(float32_values...)
    @test inferred_float32_state isa ApicalBudState{Float32}
    @test inferred_float32_state.organ_symbol == :Internode
    @test ApicalBudState{Float64}(current_layout_values..., :Leaf).organ_symbol == :Leaf
    @test ApicalBudState(current_layout_values..., :Flower).organ_symbol == :Flower
    pre_ledger_layout_values = (
        current_layout_values[1:27]...,
        current_layout_values[29:end]...,
    )
    @test length(pre_ledger_layout_values) == 39
    pre_ledger_states = (
        ApicalBudState{Float64}(pre_ledger_layout_values...),
        ApicalBudState(pre_ledger_layout_values...),
        ApicalBudState{Float64}(pre_ledger_layout_values..., :Leaf),
        ApicalBudState(pre_ledger_layout_values..., :Flower),
    )
    @test getfield.(pre_ledger_states, :organ_symbol) ==
          (:Internode, :Internode, :Leaf, :Flower)
    @test all(pre_ledger_states) do state
        state.legacy_branching_states == explicit_state.legacy_branching_states
    end

    legacy_initial_probabilities = Union{Nothing,Float64}[
        0.75 for _ in parameters.lateral_productions
    ]
    released_layout_values = (
        explicit_state.bud_id,
        explicit_state.vigor,
        explicit_state.rhythm,
        explicit_state.previous_polycyclic,
        explicit_state.growth_unit_index,
        explicit_state.maximum_growth_unit_count,
        explicit_state.maximum_reference_age,
        explicit_state.ended,
        explicit_state.initial_dormancy,
        explicit_state.dormancy_growth_unit_delay_remaining,
        explicit_state.dormancy_test_delay_remaining,
        explicit_state.dormancy_test_index_within_growth_unit,
        explicit_state.dormancy_incremental_test_delay,
        explicit_state.dormancy_complete,
        explicit_state.pruning_reference_age,
        explicit_state.growth_unit_test_count,
        explicit_state.time_per_test,
        explicit_state.planned_cycle_count,
        explicit_state.cycle_index,
        explicit_state.test_index_within_growth_unit,
        explicit_state.test_index_within_cycle,
        explicit_state.test_count_on_axis,
        explicit_state.internode_count_within_growth_unit,
        explicit_state.internode_count_within_cycle,
        explicit_state.internode_count_on_axis,
        explicit_state.phytomer_count_within_zone,
        explicit_state.immediate_markov_states,
        legacy_initial_probabilities,
        explicit_state.immediate_semimarkov_states,
        explicit_state.delayed_markov_states,
        explicit_state.neoformed_zone_started,
        explicit_state.neoformed_test_count,
        explicit_state.growth_unit_node_id,
        explicit_state.cycle_node_id,
        explicit_state.zone_node_id,
        explicit_state.cycle,
    )
    @test length(released_layout_values) == 36
    released_states = (
        ApicalBudState{Float64}(released_layout_values...),
        ApicalBudState(released_layout_values...),
        ApicalBudState{Float64}(released_layout_values..., :Leaf),
        ApicalBudState(released_layout_values..., :Flower),
    )
    @test all(state -> state isa ApicalBudState{Float64}, released_states)
    @test getfield.(released_states, :organ_symbol) ==
          (:Internode, :Internode, :Leaf, :Flower)
    @test all(state -> iszero(state.immediate_branching_order), released_states)
    @test all(released_states) do state
        state.immediate_markov_initial_probabilities ==
        legacy_initial_probabilities
    end
    @test all(released_states) do state
        all(isnothing, state.immediate_markov_previous_positions) &&
            all(isnothing, state.immediate_markov_previous_zone_indices)
    end
    released_observer_states = Base.setindex(
        released_layout_values,
        Union{Nothing,Bool}[false, true],
        27,
    )
    upgraded_observer_state = ApicalBudState(released_observer_states...)
    @test upgraded_observer_state.immediate_markov_states == [false, true]
    @test upgraded_observer_state.legacy_branching_states == [
        AMAPSim.BranchingSiteImmediateUnbranched,
        AMAPSim.BranchingSiteImmediate,
    ]
    mismatched_released_values = Base.setindex(
        released_layout_values,
        Union{Nothing,Float64}[],
        28,
    )
    mismatched_released_state =
        ApicalBudState{Float64}(mismatched_released_values...)
    @test isempty(mismatched_released_state.immediate_markov_initial_probabilities)
    @test length(mismatched_released_state.immediate_markov_previous_positions) ==
          length(explicit_state.immediate_markov_states)
    @test length(mismatched_released_state.immediate_markov_previous_zone_indices) ==
          length(explicit_state.immediate_markov_states)

    scenarios = (
        (
            name=:immediate,
            increment=0.5,
            seed=61,
            overrides=(;
                lateral_nature=0.0,
                axillary_count=1.0,
                axillary_probability=1.0,
                immediate_branched_state_probability=0.0,
                maximum_branching_order=1.0,
            ),
        ),
        (
            name=:delayed,
            increment=1.0,
            seed=79,
            overrides=(;
                preformed_count=2.0,
                maximum_growth_units=1.0,
                topology_counting_unit=0.0,
                lateral_nature=0.0,
                axillary_count=1.0,
                axillary_probability=1.0,
                immediate_initial_probability=0.0,
                delayed_initial_state_0_probability=0.0,
                delayed_initial_state_1_probability=1.0,
                delayed_state_1_stay_probability=1.0,
                delayed_state_1_to_0_probability=0.0,
                maximum_branching_order=1.0,
            ),
        ),
        (
            name=:cycle_delayed,
            increment=0.5,
            seed=89,
            overrides=(;
                initial_polycyclism_probability=0.0,
                maximum_test_count=4.0,
                second_cycle_preformed_count=2.0,
                lateral_nature=0.0,
                axillary_count=1.0,
                axillary_probability=1.0,
                branching_direction=1.0,
                immediate_initial_probability=0.0,
                immediate_unbranched_state_probability=1.0,
                cycle_delayed_initial_probability=1.0,
                cycle_delayed_branched_state_probability=0.0,
                cycle_delayed_minimum_jump=-4.0,
                cycle_delayed_initial_rhythm=0.5,
                maximum_branching_order=1.0,
            ),
        ),
        (
            name=:traumatic,
            increment=0.5,
            seed=109,
            overrides=(;
                survival_probability=0.0,
                lateral_nature=0.0,
                axillary_probability=1.0,
                immediate_initial_probability=0.0,
                bearing_axis_death_influence=1.0,
                traumatic_initial_probability=1.0,
                traumatic_minimum_jump=-4.0,
                traumatic_initial_rhythm=0.5,
                maximum_branching_order=1.0,
            ),
        ),
    )

    for scenario in scenarios
        results = map((:Internode, :Leaf)) do organ_symbol
            parsed = BotanicalArchitectureFixtures.parameters(
                ; scenario.overrides...,
            )
            configured = BotanicalArchitectureFixtures.with_organ_symbol(
                parsed,
                organ_symbol,
            )
            topology = build_initial_topology(configured)
            model = build_model(
                topology;
                development_increment=scenario.increment,
                parameters=configured,
                seed=scenario.seed,
            )
            plant = only(model_objects(model; scale=:Plant))
            parent_bud_id = UInt64(node_id(topology.bud))
            run!(model; outputs=:none)
            all_child_bud_ids = sort!(UInt64[
                child_id for child_id in keys(plant.status.bud_states)
                if child_id != parent_bud_id
            ])
            trace_field = Symbol(scenario.name, :_branch_bud_ids)
            child_bud_ids = sort!(UInt64[
                child_id for trace in plant.status.event_trace
                for child_id in getfield(trace, trace_field)
            ])
            @test !isempty(child_bud_ids)
            @test child_bud_ids == all_child_bud_ids
            @test all(
                child_id -> plant.status.bud_states[child_id].organ_symbol ===
                            organ_symbol,
                child_bud_ids,
            )
            return (;
                child_bud_ids,
                child_states=[plant.status.bud_states[id] for id in child_bud_ids],
                event_trace=deepcopy(plant.status.event_trace),
                queued_events=sort!(
                    collect(values(plant.status.event_queue.events));
                    by=event_priority,
                ),
                next_draw=rand(copy(plant.status.rng)),
            )
        end

        reference, candidate = results
        @test candidate.child_bud_ids == reference.child_bud_ids
        @test isequal(candidate.event_trace, reference.event_trace)
        @test isequal(candidate.queued_events, reference.queued_events)
        @test candidate.next_draw == reference.next_draw
        for (reference_state, candidate_state) in
            zip(reference.child_states, candidate.child_states)
            for field in fieldnames(typeof(reference_state))
                field === :organ_symbol && continue
                @test isequal(
                    getfield(candidate_state, field),
                    getfield(reference_state, field),
                )
            end
        end
    end

    # The declaration must reach the ordinary developmental event itself. The
    # program symbol changes the MTG/PSE identity, while every numerical draw,
    # schedule, identifier and developmental attribute stays invariant.
    realized = map(symbols) do organ_symbol
        parsed = BotanicalArchitectureFixtures.parameters(
            lateral_nature=0.0,
            axillary_count=1.0,
            axillary_probability=1.0,
            immediate_branched_state_probability=0.0,
            maximum_branching_order=1.0,
        )
        configured = BotanicalArchitectureFixtures.with_organ_symbol(
            parsed,
            organ_symbol,
        )
        topology = build_initial_topology(configured)
        model = build_model(
            topology;
            development_increment=0.5,
            parameters=configured,
            seed=61,
        )
        plant = only(model_objects(model; scale=:Plant))
        parent_bud_id = UInt64(node_id(topology.bud))
        run!(model; outputs=:none)
        child_bud_id = only(
            UInt64(child_id) for child_id in keys(plant.status.bud_states)
            if child_id != parent_bud_id
        )
        child_event = only(
            event for event in values(plant.status.event_queue.events)
            if event.bud_id == child_bud_id
        )
        @test child_event.time == 1.0
        @test child_event.process === :initial_dormancy
        @test plant.status.bud_states[child_bud_id].organ_symbol === organ_symbol

        run!(model; outputs=:none)
        product_trace_indices = findall(plant.status.event_trace) do trace
            hasproperty(trace, :organ_id) || return false
            trace.bud_id == child_bud_id || return false
            return trace.organ_id !== nothing
        end
        trace_index = only(product_trace_indices)
        trace = plant.status.event_trace[trace_index]
        nodes = Dict(node_id(node) => node for node in traverse(topology.scene, identity))
        organ = nodes[trace.organ_id]
        phytomer = parent(organ)
        owner_axis = AMAPSim._ancestor_with_symbol(organ, :Axis)
        object = model_object(model, organ)
        record = only(
            candidate for candidate in plant.status.development_sites
            if candidate.trace_index == trace_index &&
               candidate.realized_object_id == UInt64(node_id(organ))
        )

        @test symbol(organ) == organ_symbol
        @test symbol(phytomer) == :Phytomer
        @test link(organ) == :/
        @test scale(organ) == AMAPSim.AMAPSIM_MTG_SCALES.organ
        @test index(organ) == organ[:OrganIndex] == 1
        @test organ[:Length] == 0.1
        @test organ[:Width] == organ[:Thickness] == 0.01
        @test organ[:GeometryPosition] == 0
        @test organ[:IndexFromTheoreticalEnd] == 0
        @test get(node_attributes(organ), :RuntimeScaffold, false) !== true
        @test organ[:BirthTime] == owner_axis[:BirthTime] == 0.5
        @test organ[:EmissionTime] == phytomer[:BirthTime] == 1.0
        @test organ[:YInsertionAngle] == owner_axis[:YInsertionAngle]
        @test organ[:InsertionPositionFromTip] ==
              owner_axis[:InsertionPositionFromTip]
        for name in (
            :BirthTime,
            :EmissionTime,
            :PhysiologicalAge,
            :LateralProductionIndex,
            :WhorlSlot,
            :WhorlSize,
            :BearerPhytomerID,
            :BearerAxisID,
            :BearerAxisPhytomerIndex,
            :BearerAxisInternodeIndex,
            :BearerInternodeID,
        )
            expected = if name === :EmissionTime
                phytomer[:BirthTime]
            elseif name === :PhysiologicalAge
                owner_axis[:InitialPhysiologicalAge]
            else
                owner_axis[name]
            end
            @test isequal(organ[name], expected)
            @test hasproperty(object.status, name)
            @test isequal(getproperty(object.status, name), expected)
        end
        @test get(node_attributes(organ), :PlacementAxisID, nothing) === nothing
        @test get(
            node_attributes(organ),
            :PlacementInternodeID,
            nothing,
        ) === nothing
        @test source_node(model, object) === organ
        @test object.scale === organ_symbol
        @test object.id == object_id(model, organ)
        @test model_status(model, organ) === object.status
        @test !haskey(node_attributes(organ), :plantsimengine_status)
        @test record.realized_object_id == UInt64(node_id(organ))
        @test trace.organ_id == node_id(organ)
        @test trace.organ_symbol == organ_symbol

        return (;
            child_bud_id,
            organ_id=node_id(organ),
            phytomer_id=node_id(phytomer),
            attributes=Dict(
                name => value for (name, value) in pairs(node_attributes(organ))
                if value !== nothing &&
                   !ismissing(value)
            ),
            child_state=deepcopy(plant.status.bud_states[child_bud_id]),
            event_trace=deepcopy(plant.status.event_trace),
            queued_events=sort!(
                collect(values(plant.status.event_queue.events));
                by=event_priority,
            ),
            ledger=deepcopy(plant.status.development_sites),
            next_draw=rand(copy(plant.status.rng)),
        )
    end

    reference = first(realized)
    for candidate in Iterators.drop(realized, 1)
        @test candidate.child_bud_id == reference.child_bud_id
        @test candidate.organ_id == reference.organ_id
        @test candidate.phytomer_id == reference.phytomer_id
        @test candidate.attributes == reference.attributes
        @test candidate.queued_events == reference.queued_events
        @test candidate.ledger == reference.ledger
        @test candidate.next_draw == reference.next_draw
        for field in fieldnames(typeof(reference.child_state))
            field === :organ_symbol && continue
            @test isequal(
                getfield(candidate.child_state, field),
                getfield(reference.child_state, field),
            )
        end
        @test length(candidate.event_trace) == length(reference.event_trace)
        for (reference_trace, candidate_trace) in
            zip(reference.event_trace, candidate.event_trace)
            @test propertynames(candidate_trace) == propertynames(reference_trace)
            for field in propertynames(reference_trace)
                field === :organ_symbol && continue
                @test isequal(
                    getfield(candidate_trace, field),
                    getfield(reference_trace, field),
                )
            end
        end
    end
end

@testitem "Legacy branching states keep mode-specific C++ meanings" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using Random: MersenneTwister, rand

    S = AMAPSim
    states = collect(instances(S.LegacyBranchingSiteState))

    immediate_false = (
        S.BranchingSiteUnbranched,
        S.BranchingSiteImmediateUnbranched,
        S.BranchingSiteCycleDelayedUnbranched,
    )
    immediate_true = (
        S.BranchingSiteImmediate,
        S.BranchingSiteDelayedType1,
    )
    for state in states
        expected = state in immediate_false ? false :
                   state in immediate_true ? true : nothing
        @test S._immediate_state_from_branching_site(state) === expected
    end
    active_residence = S.ImmediateSemiMarkovState(true, 3)
    @test S._immediate_semimarkov_input_state(
        active_residence,
        S.BranchingSiteImmediate,
    ) === active_residence
    @test S._immediate_semimarkov_input_state(
        active_residence,
        S.BranchingSiteUndefined,
    ) == S.ImmediateSemiMarkovState()

    cycle_false = (
        S.BranchingSiteUnbranched,
        S.BranchingSiteImmediateUnbranched,
        S.BranchingSiteCycleDelayedUnbranched,
    )
    cycle_true = (
        S.BranchingSiteImmediate,
        S.BranchingSiteDelayedType1,
        S.BranchingSiteCycleDelayed,
    )
    cycle_reset_false = (
        S.BranchingSiteUnbranched,
        S.BranchingSiteImmediateUnbranched,
        S.BranchingSiteTraumaticUnbranched,
    )
    cycle_reset_true = (
        S.BranchingSiteImmediate,
        S.BranchingSiteTraumatic,
        S.BranchingSiteCycleDelayed,
    )
    for state in states
        expected_effect = state in cycle_false ? false :
                          state in cycle_true ? true : nothing
        expected_reset = state in cycle_reset_false ? false :
                         state in cycle_reset_true ? true : nothing
        @test S._cycle_delayed_state_from_branching_site(state) ===
              expected_effect
        @test S._cycle_delayed_reset_state(state) === expected_reset
    end

    traumatic_false = (
        S.BranchingSiteUnbranched,
        S.BranchingSiteImmediateUnbranched,
        S.BranchingSiteCycleDelayedUnbranched,
        S.BranchingSiteTraumaticUnbranched,
    )
    traumatic_true = (
        S.BranchingSiteImmediate,
        S.BranchingSiteDelayedType1,
        S.BranchingSiteTraumatic,
        S.BranchingSiteCycleDelayed,
    )
    traumatic_reset_true = (
        S.BranchingSiteImmediate,
        S.BranchingSiteTraumatic,
        S.BranchingSiteCycleDelayed,
    )
    for state in states
        expected_effect = state in traumatic_false ? false :
                          state in traumatic_true ? true : nothing
        expected_reset = state in traumatic_false ? false :
                         state in traumatic_reset_true ? true : nothing
        @test S._traumatic_state_from_branching_site(state) === expected_effect
        @test S._traumatic_reset_state(state) === expected_reset
    end

    delayed_groups = (
        (
            (
                S.BranchingSiteUnbranched,
                S.BranchingSiteImmediateUnbranched,
                S.BranchingSiteCycleDelayedUnbranched,
                S.BranchingSiteTraumaticUnbranched,
            ),
            S.DelayedUnbranched,
        ),
        (
            (
                S.BranchingSiteImmediate,
                S.BranchingSiteDelayedType1,
                S.BranchingSiteTraumatic,
                S.BranchingSiteCycleDelayed,
            ),
            S.DelayedType1,
        ),
        ((S.BranchingSiteDelayedType2,), S.DelayedType2),
    )
    for (group, sampled) in delayed_groups, state in group
        @test S._delayed_state_from_branching_site(state) == sampled
        @test S._delayed_markov_result_state(state, sampled) == state
    end
    @test S._delayed_markov_result_state(
        S.BranchingSiteImmediate,
        S.DelayedUnbranched,
    ) == S.BranchingSiteUnbranched
    @test S._delayed_markov_result_state(
        S.BranchingSiteImmediateUnbranched,
        S.DelayedType1,
    ) == S.BranchingSiteDelayedType1

    @test S._delayed_semimarkov_state_from_branching_site(
        S.BranchingSiteUnbranched,
    ) == S.DelayedUnbranched
    @test S._delayed_semimarkov_state_from_branching_site(
        S.BranchingSiteDelayedType1,
    ) == S.DelayedType1
    @test S._delayed_semimarkov_state_from_branching_site(
        S.BranchingSiteDelayedType2,
    ) == S.DelayedType2
    @test all(
        state -> isnothing(
            S._delayed_semimarkov_state_from_branching_site(state),
        ),
        (
            S.BranchingSiteImmediate,
            S.BranchingSiteTraumatic,
            S.BranchingSiteCycleDelayed,
            S.BranchingSiteImmediateUnbranched,
            S.BranchingSiteCycleDelayedUnbranched,
            S.BranchingSiteTraumaticUnbranched,
            S.BranchingSiteUndefined,
        ),
    )
    @test S._traumatic_semimarkov_seed(S.BranchingSiteImmediate)
    @test S._traumatic_semimarkov_seed(S.BranchingSiteTraumatic)
    @test S._traumatic_semimarkov_seed(S.BranchingSiteCycleDelayed)
    @test !S._traumatic_semimarkov_seed(S.BranchingSiteDelayedType1)

    resumed_carrier = S._immediate_semimarkov_input_state(
        S.ImmediateSemiMarkovState(),
        S.BranchingSiteImmediate,
    )
    @test resumed_carrier == S.ImmediateSemiMarkovState(true, 0)
    function resumed_transition(initial_probability)
        resumed_parameters = BotanicalArchitectureFixtures.parameters(
            immediate_initial_probability=initial_probability,
            immediate_branching_model=1,
        )
        zone = only(resumed_parameters.lateral_productions).zones[1]
        rng = MersenneTwister(116)
        next_state = S.advance_immediate_semimarkov_state(
            rng,
            zone,
            0.0,
            0.0,
            resumed_carrier,
        )
        return (; next_state, next_draw=rand(rng, UInt64))
    end
    resumed_from_zero = resumed_transition(0.0)
    resumed_from_one = resumed_transition(1.0)
    @test resumed_from_zero == resumed_from_one
    @test resumed_from_zero.next_state.branched === false

    parameters = BotanicalArchitectureFixtures.parameters(
        delayed_initial_state_0_probability=0.8,
        delayed_initial_state_1_probability=0.7,
    )
    branching = only(parameters.lateral_productions).zones[1].branching
    @test S._delayed_initial_probability(
        branching,
        0.0,
        0.0,
        S.BranchingSiteDelayedType2,
    ) ≈ -0.5
end

@testitem "Architecture whorl sampling interleaves child-state RNG" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using Random: rand
    using StableRNGs: StableRNG

    parameters = BotanicalArchitectureFixtures.parameters(
        lateral_nature=0.0,
        axillary_count=2.0,
        axillary_probability=0.5,
        nondifferentiation_trial_count=1.0,
        nondifferentiation_probability=0.5,
        nondifferentiation_shift=2.0,
    )
    lateral = only(parameters.lateral_productions)
    initialization = AMAPSim.ImmediateBranchInitialization(
        0.0,
        1.0,
        1.0,
        false,
    )

    function initialize_child(rng)
        return AMAPSim._initialize_lateral_bud_state(
            rng,
            parameters,
            Float64,
            initialization,
        )
    end

    actual_rng = StableRNG(5)
    actual_slots = Int[]
    actual_vigors = AMAPSim.VigorState[]
    AMAPSim._foreach_emitted_axillary_slot!(
        actual_rng,
        lateral,
        0.0,
    ) do slot, slot_count
        @test slot_count == 2
        push!(actual_slots, slot)
        push!(actual_vigors, initialize_child(actual_rng).vigor)
    end
    actual_next = rand(actual_rng, UInt64)

    expected_rng = StableRNG(5)
    expected_slots = Int[]
    expected_vigors = AMAPSim.VigorState[]
    for slot in 1:2
        AMAPSim.sample_bernoulli(expected_rng, 0.5) || continue
        push!(expected_slots, slot)
        push!(expected_vigors, initialize_child(expected_rng).vigor)
    end
    expected_next = rand(expected_rng, UInt64)
    @test actual_slots == expected_slots
    @test actual_vigors == expected_vigors
    @test actual_next == expected_next

    batched_rng = StableRNG(5)
    batched_whorl = AMAPSim.sample_axillary_whorl(batched_rng, lateral, 0.0)
    batched_vigors = [
        initialize_child(batched_rng).vigor for _ in batched_whorl.emitted_slots
    ]
    batched_next = rand(batched_rng, UInt64)
    @test (
        batched_whorl.emitted_slots,
        batched_vigors,
        batched_next,
    ) != (actual_slots, actual_vigors, actual_next)
end

@testitem "Internode-borne delayed planners reject non-Internode products explicitly" setup=[
    BotanicalArchitectureFixtures,
] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    scenarios = (
        (
            label="delayed",
            increment=1.0,
            seed=79,
            overrides=(;
                preformed_count=2.0,
                maximum_growth_units=1.0,
                topology_counting_unit=0.0,
                lateral_nature=0.0,
                axillary_count=1.0,
                axillary_probability=1.0,
                immediate_initial_probability=0.0,
                delayed_initial_state_0_probability=0.0,
                delayed_initial_state_1_probability=1.0,
                delayed_state_1_stay_probability=1.0,
                delayed_state_1_to_0_probability=0.0,
                maximum_branching_order=1.0,
            ),
        ),
        (
            label="cycle-delayed",
            increment=0.5,
            seed=89,
            overrides=(;
                initial_polycyclism_probability=0.0,
                maximum_test_count=4.0,
                second_cycle_preformed_count=2.0,
                lateral_nature=0.0,
                axillary_count=1.0,
                axillary_probability=1.0,
                branching_direction=1.0,
                immediate_initial_probability=0.0,
                immediate_unbranched_state_probability=1.0,
                cycle_delayed_initial_probability=1.0,
                cycle_delayed_branched_state_probability=0.0,
                cycle_delayed_minimum_jump=-4.0,
                cycle_delayed_initial_rhythm=0.5,
                maximum_branching_order=1.0,
            ),
        ),
        (
            label="traumatic",
            increment=0.5,
            seed=109,
            overrides=(;
                survival_probability=0.0,
                lateral_nature=0.0,
                axillary_probability=1.0,
                immediate_initial_probability=0.0,
                immediate_unbranched_state_probability=1.0,
                bearing_axis_death_influence=1.0,
                traumatic_initial_probability=1.0,
                traumatic_minimum_jump=-4.0,
                traumatic_initial_rhythm=0.5,
                maximum_branching_order=1.0,
            ),
        ),
    )

    for scenario in scenarios
        parameters = BotanicalArchitectureFixtures.parameters(
            ; scenario.overrides...,
        )
        topology = build_initial_topology(parameters)
        model = build_model(
            topology;
            development_increment=scenario.increment,
            parameters,
            seed=scenario.seed,
        )
        plant = only(model_objects(model; scale=:Plant))
        root_bud_id = UInt64(node_id(topology.bud))
        plant.status.bud_states[root_bud_id].organ_symbol = :Leaf

        failure = try
            run!(model; outputs=:none)
            nothing
        catch exception
            exception
        end
        @test failure isa ArgumentError
        if failure isa ArgumentError
            message = sprint(showerror, failure)
            @test occursin("$(scenario.label) branching", message)
            @test occursin("to be an Internode; got :Leaf", message)
        end
    end
end

@testitem "build_model composes required increments and diagnostics" setup=[ArchitectureModelFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    topology = build_initial_topology()
    driver = ModelSpec(
        ArchitectureModelFixtures.IncrementDriver(0.25);
        name=:increment_driver,
        on=Many(scale=:Plant),
    )
    model = build_model(
        topology;
        development_increment=0.0,
        applications=driver,
    )
    plant = only(model_objects(model; scale=:Plant))
    schedule_event!(plant.status.event_queue, node_id(topology.bud), 0.4, :noop)

    compiled = Advanced.refresh_bindings!(model)
    @test getproperty.(Diagnostics.explain_schedule(compiled), :application_id) ==
          [:increment_driver, :architecture_development]
    binding = only(
        row for row in Diagnostics.explain_bindings(compiled)
        if row.application_id == :architecture_development &&
           row.input == :development_increment
    )
    @test binding.source_application_ids == [:increment_driver]
    @test any(
        row -> row.variable == :event_queue && row.disposition == :supplied,
        Diagnostics.explain_initialization(model),
    )

    run!(model; steps=2, outputs=:none)
    @test plant.status.development_time == 0.5
    @test plant.status.development_increment == 0.25
    @test plant.status.processed_events == 1
end

@testitem "build_model keeps several plant queues and increments independent" begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    first_plant = build_initial_topology(plant_index=1)
    second_plant = add_initial_plant!(first_plant.scene; plant_index=2)
    model = build_model(
        [first_plant, second_plant];
        development_increment=Dict(1 => 0.25, 2 => 0.75),
    )
    plants = model_objects(model; scale=:Plant)
    by_index = Dict(index(source_node(model, object)) => object for object in plants)
    schedule_event!(
        by_index[1].status.event_queue,
        node_id(first_plant.bud),
        0.4,
        :noop,
    )
    schedule_event!(
        by_index[2].status.event_queue,
        node_id(second_plant.bud),
        0.7,
        :noop,
    )

    run!(model; steps=2, outputs=:none)
    @test by_index[1].status.development_time == 0.5
    @test by_index[2].status.development_time == 1.5
    @test by_index[1].status.processed_events == 1
    @test by_index[2].status.processed_events == 1
    @test by_index[1].status.event_queue !== by_index[2].status.event_queue
end

@testitem "ArchitectureCoordinator merges private queues chronologically" begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    first_plant = build_initial_topology(plant_index=1)
    second_plant = add_initial_plant!(first_plant.scene; plant_index=2)
    model = build_model(
        [first_plant, second_plant];
        development_increment=1.0,
        coordinate_plants=true,
    )
    plants = model_objects(model; scale=:Plant)
    by_index = Dict(index(source_node(model, object)) => object for object in plants)

    first_late = schedule_event!(
        by_index[1].status.event_queue,
        node_id(first_plant.bud),
        0.8,
        :noop;
        legacy_priority=0,
    )
    first_tie = schedule_event!(
        by_index[1].status.event_queue,
        node_id(first_plant.bud),
        0.8,
        :noop;
        legacy_priority=1,
    )
    second_early = schedule_event!(
        by_index[2].status.event_queue,
        node_id(second_plant.bud),
        0.2,
        :noop;
        legacy_priority=0,
    )
    second_tie = schedule_event!(
        by_index[2].status.event_queue,
        node_id(second_plant.bud),
        0.8,
        :noop;
        legacy_priority=1,
    )

    run!(model; outputs=:none)
    scene_status = only(model_objects(model; scale=:Scene)).status
    @test scene_status.coordinated_events == 4
    @test getfield.(scene_status.coordination_trace, :time) == [0.2, 0.8, 0.8, 0.8]
    @test getfield.(scene_status.coordination_trace, :plant_id) == [
        node_id(second_plant.plant),
        node_id(first_plant.plant),
        node_id(second_plant.plant),
        node_id(first_plant.plant),
    ]
    @test getfield.(scene_status.coordination_trace, :event_id) == [
        second_early.value,
        first_tie.value,
        second_tie.value,
        first_late.value,
    ]
    @test all(object.status.development_time == 1.0 for object in plants)
end

@testitem "ArchitectureCoordinator hard-calls observers after every event" setup=[ArchitectureModelFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    first_plant = build_initial_topology(plant_index=1)
    second_plant = add_initial_plant!(first_plant.scene; plant_index=2)
    observer = ModelSpec(
        ArchitectureModelFixtures.AfterEventObserver();
        name=:after_event_observer,
        on=One(scale=:Scene),
    )
    calls = (
        observe_scene=One(
            scale=:Scene,
            application=:after_event_observer,
        ),
    )
    model = build_model(
        [first_plant, second_plant];
        development_increment=1.0,
        applications=observer,
        coordinate_plants=true,
        after_event_calls=calls,
    )
    plants = model_objects(model; scale=:Plant)
    by_index = Dict(index(source_node(model, object)) => object for object in plants)
    schedule_event!(
        by_index[1].status.event_queue,
        node_id(first_plant.bud),
        0.8,
        :noop,
    )
    schedule_event!(
        by_index[2].status.event_queue,
        node_id(second_plant.bud),
        0.2,
        :noop,
    )

    compiled = Advanced.refresh_bindings!(model)
    call = only(Diagnostics.explain_calls(compiled))
    @test call.call == :observe_scene
    @test call.callee_application_ids == [:after_event_observer]
    schedule = Dict(
        row.application_id => row for row in Diagnostics.explain_schedule(compiled)
    )
    @test schedule[:after_event_observer].manual_call_only
    @test !schedule[:architecture_development].manual_call_only

    run!(model; outputs=:none)
    scene_status = only(model_objects(model; scale=:Scene)).status
    @test scene_status.coordinated_events == 2
    @test scene_status.after_event_call_count == 2
    @test scene_status.after_event_observations == 2

    schedule_event!(
        by_index[1].status.event_queue,
        node_id(first_plant.bud),
        0.1,
        :noop,
    )
    @test_throws ArgumentError run!(model; outputs=:none)
    @test scene_status.coordinated_events == 2

    @test_throws ArgumentError build_model(
        first_plant;
        development_increment=1.0,
        applications=observer,
        after_event_calls=calls,
    )
    @test_throws ArgumentError build_model(
        first_plant;
        development_increment=1.0,
        coordinate_plants=true,
        after_event_calls=(:observe_scene,),
    )
    @test_throws ArgumentError ArchitectureCoordinator{Float64}((:same, :same))
    @test_throws ArgumentError ArchitectureCoordinator{Float64}(("not-a-symbol",))
end

@testitem "ArchitectureCoordinator can follow a same-step increment producer" setup=[ArchitectureModelFixtures] begin
    using AMAPSim.Modeling
    using PlantSimEngine

    topology = build_initial_topology()
    driver = ModelSpec(
        ArchitectureModelFixtures.IncrementDriver(0.4);
        name=:increment_driver,
        on=Many(scale=:Plant),
    )
    model = build_model(
        topology;
        development_increment=0.0,
        applications=driver,
        coordinate_plants=true,
        development_increment_source=:increment_driver,
    )

    compiled = Advanced.refresh_bindings!(model)
    @test getproperty.(Diagnostics.explain_schedule(compiled), :application_id) ==
          [:increment_driver, :architecture_development]
    run!(model; outputs=:none)
    plant = only(model_objects(model; scale=:Plant))
    @test plant.status.development_time == 0.4
end

@testitem "MTG lifecycle additions join later applications" setup=[ArchitectureModelFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    topology = build_initial_topology()
    applications = (
        ModelSpec(
            ArchitectureModelFixtures.LifecycleProbe();
            name=:lifecycle_probe,
            on=Many(scale=:Plant),
        ),
        ModelSpec(
            ArchitectureModelFixtures.LifecycleObserver();
            name=:lifecycle_observer,
            on=Many(scale=:Phytomer),
            inputs=(
                :lifecycle_epoch => One(
                    scale=:Plant,
                    within=Ancestor(scale=:Plant),
                    application=:lifecycle_probe,
                    var=:lifecycle_epoch,
                ),
            ),
        ),
    )
    model = build_model(
        topology;
        development_increment=0.0,
        applications=applications,
    )

    run!(model; outputs=:none)
    phytomers = model_objects(model; scale=:Phytomer)
    @test length(phytomers) == 2
    @test all(object.status.observation_count == 1 for object in phytomers)
    internodes = model_objects(model; scale=:Internode)
    @test length(internodes) == 2
    @test isempty(model_objects(model; scale=:Bud))
    @test count(row -> row.symbol == :Phytomer, topology_signature(topology.scene)) == 2
    @test count(row -> row.symbol == :Internode, topology_signature(topology.scene)) == 2
    @test count(row -> row.symbol == :Bud, topology_signature(topology.scene)) == 0
end

@testitem "ArchitectureDevelopment rejects unsupported events transactionally" begin
    using AMAPSim.Modeling
    using PlantSimEngine

    queue = BudEventQueue{Float64}()
    id = schedule_event!(queue, 1, 0.0, :not_implemented)
    status = Status(
        development_increment=1.0,
        event_queue=queue,
        development_time=0.0,
        processed_events=0,
        last_event_id=UInt64(0),
    )

    @test_throws ArgumentError PlantSimEngine.run!(
        ArchitectureDevelopment{Float64}(),
        status,
        nothing,
    )
    @test status.development_time == 0.0
    @test status.processed_events == 0
    @test peek_event(queue).id == id
end

@testitem "build_model rejects botanical parameter restarts before status mutation" setup=[
    BotanicalArchitectureFixtures,
] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters()
    topology = build_initial_topology(parameters; runtime_scaffold=false)
    attributes_before = [
        (id=node_id(node), attributes=Dict(pairs(node_attributes(node))))
        for node in traverse(topology.scene, identity)
    ]

    error = try
        build_model(
            topology;
            development_increment=1.0,
            parameters=parameters,
            seed=42,
        )
        nothing
    catch caught
        caught
    end
    @test error isa ArgumentError
    @test occursin("private developmental state", sprint(showerror, error))
    @test attributes_before == [
        (id=node_id(node), attributes=Dict(pairs(node_attributes(node))))
        for node in traverse(topology.scene, identity)
    ]
    @test all(
        node -> !haskey(node_attributes(node), :plantsimengine_status),
        traverse(topology.scene, identity),
    )

    mixed_scene = build_initial_topology(
        parameters;
        plant_index=1,
        runtime_scaffold=true,
    ).scene
    second_topology = add_initial_plant!(
        mixed_scene,
        parameters;
        plant_index=2,
        runtime_scaffold=false,
    )
    mixed_attributes_before = [
        (id=node_id(node), attributes=Dict(pairs(node_attributes(node))))
        for node in traverse(mixed_scene, identity)
    ]
    mixed_error = try
        build_model(
            mixed_scene;
            development_increment=1.0,
            parameters=parameters,
            seed=42,
        )
        nothing
    catch caught
        caught
    end
    @test mixed_error isa ArgumentError
    @test occursin(
        "parameterized build_model cannot initialize Plant 2",
        sprint(showerror, mixed_error),
    )
    @test node_id(second_topology.plant) in node_id.(traverse(mixed_scene, identity))
    @test mixed_attributes_before == [
        (id=node_id(node), attributes=Dict(pairs(node_attributes(node))))
        for node in traverse(mixed_scene, identity)
    ]
    @test all(
        node -> !haskey(node_attributes(node), :plantsimengine_status),
        traverse(mixed_scene, identity),
    )

    scheduler_only = build_model(topology; development_increment=0.0)
    @test length(model_objects(scheduler_only; scale=:Plant)) == 1
end

@testitem "Apical events grow a deterministic unbranched MTG" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters()
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters=parameters,
        seed=42,
    )
    plant = only(model_objects(model; scale=:Plant))

    @test plant.status.random_seed == UInt64(42)
    @test length(plant.status.bud_states) == 1
    @test peek_event(plant.status.event_queue).process == :initial_dormancy
    @test peek_event(plant.status.event_queue).time == 0.5

    run!(model; outputs=:none)

    @test plant.status.development_time == 1.0
    @test plant.status.processed_events == 2
    @test length(plant.status.event_trace) == 2
    @test getfield.(plant.status.event_trace, :time) == [0.5, 1.0]
    @test getfield.(plant.status.event_trace, :realized) == [true, true]
    @test getfield.(plant.status.event_trace, :growth_unit_ended) == [false, true]
    @test getfield.(plant.status.event_trace, :mortality_position) == [0, 1]
    @test all(getfield.(plant.status.event_trace, :survived))
    @test !any(getfield.(plant.status.event_trace, :bud_died))
    @test peek_event(plant.status.event_queue).time == 1.5

    nodes = traverse(topology.scene, identity)
    @test count(node -> symbol(node) == :GrowthUnit, nodes) == 2
    @test count(node -> symbol(node) == :GrowthCycle, nodes) == 2
    @test count(node -> symbol(node) == :Zone, nodes) == 2
    @test count(node -> symbol(node) == :Phytomer, nodes) == 2
    @test count(node -> symbol(node) == :TestSite, nodes) == 0
    @test count(node -> symbol(node) == :Internode, nodes) == 3
    @test length(model_objects(model; scale=:Internode)) == 3
    @test length(model_objects(model; scale=:Phytomer)) == 2
    @test count(
        node -> symbol(node) == :Internode &&
                get(node_attributes(node), :RuntimeScaffold, false) === true,
        nodes,
    ) == 1

    bud = only(node for node in nodes if symbol(node) == :Bud)
    @test symbol(parent(bud)) == :Phytomer
    @test parent(bud)[:GrowthUnitPhytomerIndex] == 2
    @test parent(bud)[:LegacyGrowthUnitTestIndex] == 2
    @test all(id -> !isnothing(id), getfield.(plant.status.event_trace, :phytomer_id))
    new_internodes = filter(
        node -> symbol(node) == :Internode && node !== topology.internode,
        nodes,
    )
    @test getindex.(new_internodes, :Length) == [0.1, 0.1]
    @test all(node -> node[:Width] == 0.01, new_internodes)
    @test all(node -> symbol(parent(node)) == :Phytomer, new_internodes)
    @test all(node -> index(node) == node[:OrganIndex] == 1, new_internodes)
    phytomers = sort!(
        filter(node -> symbol(node) == :Phytomer, nodes);
        by=node -> node[:AxisPhytomerIndex],
    )
    @test getindex.(phytomers, :AxisPhytomerIndex) == [1, 2]
    @test getindex.(phytomers, :LegacyAxisTestIndex) == [1, 2]

    state = only(values(plant.status.bud_states))
    @test state isa ApicalBudState{Float64}
    @test state.organ_symbol == :Internode
    @test state.growth_unit_index == 1
    @test state.growth_unit_node_id == 0
end

@testitem "Meristem differentiation preserves stable axis age and growth-unit snapshots" setup=[
    BotanicalArchitectureFixtures,
] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=3.0,
        nondifferentiation_shift=1.0,
        differentiation_state_1_physiological_age=1.0,
    )
    category = AxisCategory(:orthotropic; initial_physiological_age=1)
    topology = build_initial_topology(parameters; axis_category=category)
    model = build_model(
        topology;
        development_increment=4.0,
        parameters,
        seed=9,
    )

    run!(model; outputs=:none)

    nodes = traverse(topology.axis, identity)
    growth_units = sort!(
        filter(nodes) do node
            symbol(node) == :GrowthUnit &&
                get(node_attributes(node), :PhysiologicalAge, nothing) isa Real
        end;
        by=node -> node[:GrowthUnitIndex],
    )
    snapshots = getindex.(growth_units, :PhysiologicalAge)
    bud = only(node for node in nodes if symbol(node) == :Bud)

    @test snapshots == [1.0, 2.0, 3.0]
    @test topology.axis[:AxisCategory] === :orthotropic
    @test topology.axis[:InitialPhysiologicalAge] == 1
    @test get(node_attributes(topology.axis), :PhysiologicalAge, nothing) === nothing
    @test bud[:CurrentPhysiologicalAge] == 4.0
    @test get(node_attributes(bud), :PhysiologicalAge, nothing) === nothing
    @test AMAPSim._validate_physiological_age_state(
        topology.scene;
        categories=(category,),
    )
end

@testitem "Initial growth-unit dormancy delays live apical growth" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        growth_unit_dormancy_duration=2.0,
    )
    topology = build_initial_topology(parameters)
    initial_test_sites = count(
        node -> symbol(node) == :TestSite,
        traverse(topology.scene, identity),
    )
    model = build_model(
        topology;
        development_increment=0.5,
        parameters,
        seed=14,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    @test plant.status.processed_events == 1
    @test length(plant.status.event_trace) == 1
    trace = only(plant.status.event_trace)
    @test trace.dormancy_phase == :growth_unit_delay
    @test trace.next_dormancy_time == 2.5
    @test trace.next_dormancy_process == :initial_dormancy
    @test count(
        node -> symbol(node) == :TestSite,
        traverse(topology.scene, identity),
    ) == initial_test_sites
    @test topology.bud[:State] == "dormant"
    state = only(values(plant.status.bud_states))
    @test state.initial_dormancy == InitialDormancy(2, 0, false, false)
    @test !state.dormancy_complete

    run!(model; steps=4, outputs=:none)

    @test plant.status.development_time == 2.5
    @test plant.status.processed_events == 2
    @test length(plant.status.event_trace) == 2
    @test plant.status.event_trace[2].time == 2.5
    @test plant.status.event_trace[2].realized
    @test topology.bud[:State] == "active"
    @test peek_event(plant.status.event_queue).process == :apical_growth
    @test peek_event(plant.status.event_queue).time == 3.0

    aging_parameters = BotanicalArchitectureFixtures.parameters(
        dormancy_aging_mode=1.0,
        growth_unit_dormancy_duration=2.0,
        nondifferentiation_shift=1.0,
        differentiation_state_1_physiological_age=1.0,
    )
    aging_topology = build_initial_topology(aging_parameters)
    aging_model = build_model(
        aging_topology;
        development_increment=0.5,
        parameters=aging_parameters,
        seed=18,
    )
    aging_plant = only(model_objects(aging_model; scale=:Plant))
    run!(aging_model; outputs=:none)
    aging_trace = only(aging_plant.status.event_trace)
    @test aging_trace.reference_age_before == 0.0
    @test aging_trace.reference_age_after == 2.0
    @test aging_topology.bud[:CurrentPhysiologicalAge] == 3.0
    @test get(
        node_attributes(aging_topology.bud),
        :PhysiologicalAge,
        nothing,
    ) === nothing
    @test AMAPSim._meristem_current_physiological_age(aging_topology.bud) == 3.0
end

@testitem "Initial test dormancy uses aggregate and aging schedules" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    aggregate_parameters = BotanicalArchitectureFixtures.parameters(
        test_dormancy_lag=2.0,
    )
    aggregate_topology = build_initial_topology(aggregate_parameters)
    aggregate_model = build_model(
        aggregate_topology;
        development_increment=0.5,
        parameters=aggregate_parameters,
        seed=15,
    )
    aggregate_plant = only(model_objects(aggregate_model; scale=:Plant))

    run!(aggregate_model; outputs=:none)

    aggregate_trace = only(aggregate_plant.status.event_trace)
    @test aggregate_trace.dormancy_phase == :test_delay
    @test aggregate_trace.next_dormancy_time == 1.5
    @test aggregate_trace.next_dormancy_process == :apical_growth
    @test only(values(aggregate_plant.status.bud_states)).dormancy_complete

    run!(aggregate_model; steps=2, outputs=:none)
    @test aggregate_plant.status.event_trace[2].time == 1.5
    @test aggregate_plant.status.event_trace[2].realized

    aging_parameters = BotanicalArchitectureFixtures.parameters(
        dormancy_aging_mode=1.0,
        test_dormancy_lag=2.0,
        nondifferentiation_shift=1.0,
        differentiation_state_1_physiological_age=1.0,
    )
    aging_topology = build_initial_topology(aging_parameters)
    aging_model = build_model(
        aging_topology;
        development_increment=0.5,
        parameters=aging_parameters,
        seed=16,
    )
    aging_plant = only(model_objects(aging_model; scale=:Plant))

    run!(aging_model; outputs=:none)
    first_trace = only(aging_plant.status.event_trace)
    @test first_trace.next_dormancy_time == 1.0
    @test first_trace.next_dormancy_process == :initial_dormancy
    @test first_trace.dormancy_test_delay_remaining == 1

    run!(aging_model; outputs=:none)
    second_trace = aging_plant.status.event_trace[2]
    @test second_trace.next_dormancy_time == 1.5
    @test second_trace.next_dormancy_process == :apical_growth
    @test second_trace.reference_age_after == 1.0
    @test only(values(aging_plant.status.bud_states)).dormancy_complete
end

@testitem "DRP zero trials and unit probability reach ordinary survival" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    for survival in (0.0, 1.0)
        parameters = BotanicalArchitectureFixtures.parameters(
            test_dormancy_probability=1.0, test_dormancy_trial_count=0.0,
            test_dormancy_lag=2.0, survival_probability=survival,
        )
        tree = generate_plant(parameters; stage=0, seed=17, outputs=:none)
        advance_to!(tree.model, 0.5; outputs=:none)
        event = only(event_table(tree))
        @test event.realized
        @test event.bud_died == iszero(survival)
        @test event.time == 0.5
        @test tree.topology.bud[:State] == (iszero(survival) ? "dead" : "active")
    end
end

@testitem "Fatal initial dormancy ends an unsprouted axis" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        # Signed binodec sentinel 0xffff, independent of the DRP (0, 1) case.
        test_dormancy_trial_count=-1.0,
        test_dormancy_probability=1.0,
        test_dormancy_lag=65535.0,
    )
    topology = build_initial_topology(parameters)
    initial_test_sites = count(
        node -> symbol(node) == :TestSite,
        traverse(topology.scene, identity),
    )
    model = build_model(
        topology;
        development_increment=0.5,
        parameters,
        seed=17,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    @test plant.status.processed_events == 1
    @test length(plant.status.event_queue) == 0
    @test topology.bud[:State] == "dead"
    @test topology.axis[:State] == "dead"
    @test only(values(plant.status.bud_states)).ended
    @test only(plant.status.event_trace).dormancy_phase == :death
    @test only(plant.status.event_trace).bud_died
    @test count(
        node -> symbol(node) == :TestSite,
        traverse(topology.scene, identity),
    ) == initial_test_sites
end

@testitem "Early cycle completion preserves the growth-unit time horizon" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=4.0,
        preformed_count=1.0,
        initial_polycyclism_probability=0.0,
        maximum_growth_units=2.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=0.5,
        parameters,
        seed=29,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    @test plant.status.processed_events == 2
    @test last(plant.status.event_trace).growth_unit_ended === true
    # The first dispatch is at 0.25: the fixed GU horizon is 1.0,
    # followed by the next GU's 0.25 test interval.
    @test peek_event(plant.status.event_queue).time ≈ 1.25
end

@testitem "Immediate Markov branching creates and schedules a whorl" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        lateral_nature=0.0,
        axillary_count=2.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=0.5,
        parameters=parameters,
        seed=61,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    @test plant.status.processed_events == 1
    @test length(plant.status.bud_states) == 3
    @test length(plant.status.event_queue) == 3
    trace = only(plant.status.event_trace)
    @test trace.immediate_branch_count == 2
    @test length(trace.immediate_branch_axis_ids) == 2
    @test length(trace.immediate_branch_bud_ids) == 2
    @test topology.phytomer === nothing
    @test trace.phytomer_id !== nothing
    bearer_phytomer = parent(topology.bud)
    @test symbol(bearer_phytomer) == :Phytomer
    @test node_id(bearer_phytomer) == trace.phytomer_id
    @test bearer_phytomer[:BranchingState] == "immediate"

    nodes = traverse(topology.scene, identity)
    branch_axes = filter(
        node -> symbol(node) == :Axis && node !== topology.axis,
        nodes,
    )
    @test length(branch_axes) == 2
    @test all(node -> link(node) == :+, branch_axes)
    @test all(node -> parent(node) === bearer_phytomer, branch_axes)
    @test AMAPSim._surviving_branching_state(bearer_phytomer) == "immediate"
    for axis in branch_axes
        axis[:BranchingType] = "traumatic"
    end
    bearer_phytomer[:BranchingState] = "cycle_delayed"
    @test AMAPSim._surviving_branching_state(bearer_phytomer) == "traumatic"
    for axis in branch_axes
        axis[:BranchingType] = "immediate"
    end
    bearer_phytomer[:BranchingState] = "immediate"
    @test all(
        node -> node[:BearerPhytomerID] == node_id(bearer_phytomer),
        branch_axes,
    )
    @test all(node -> node[:BearerAxisID] == node_id(topology.axis), branch_axes)
    @test all(
        node -> node[:BearerAxisPhytomerIndex] ==
                bearer_phytomer[:AxisPhytomerIndex],
        branch_axes,
    )
    @test all(
        node -> node[:BearerAxisInternodeIndex] ==
                bearer_phytomer[:AxisInternodeIndex],
        branch_axes,
    )
    bearer_internode = only(
        child for child in children(bearer_phytomer) if symbol(child) == :Internode
    )
    @test all(
        node -> node[:BearerInternodeID] == node_id(bearer_internode),
        branch_axes,
    )
    @test getindex.(branch_axes, :Nature) == [0, 0]
    @test getindex.(branch_axes, :Order) == [1, 1]
    @test getindex.(branch_axes, :ReiterationOrder) == [1, 1]
    @test topology.axis[:ReiterationOrder] == 0
    @test getindex.(branch_axes, :WhorlSlot) == [1, 2]
    @test getindex.(branch_axes, :WhorlSize) == [2, 2]
    @test getindex.(branch_axes, :Phyllotaxy) ≈ [0.0, π]
    @test getindex.(branch_axes, :InitialPhysiologicalAge) == [2.0, 2.0]
    @test all(
        axis -> get(node_attributes(axis), :PhysiologicalAge, nothing) === nothing,
        branch_axes,
    )
    @test getindex.(branch_axes, :DevelopmentSiteCount) == [0, 0]
    @test getindex.(branch_axes, :PhytomerCount) == [0, 0]
    branch_buds = filter(
        node -> symbol(node) == :Bud && node !== topology.bud,
        nodes,
    )
    @test getindex.(branch_buds, :CurrentPhysiologicalAge) == [2.0, 2.0]
    @test all(
        bud -> get(node_attributes(bud), :PhysiologicalAge, nothing) === nothing,
        branch_buds,
    )
    @test length(model_objects(model; scale=:Axis)) == 3
    @test length(model_objects(model; scale=:Bud)) == 3
    mktempdir() do directory
        path = joinpath(directory, "immediate-branches.mtg")
        @test write_plant(path, topology) == abspath(path)
    end

    events = sort!(collect(values(plant.status.event_queue.events)); by=event_priority)
    @test getfield.(events, :time) == [1.0, 1.0, 1.0]
    # At tied times, priority-21 children precede the priority-10 primary;
    # the newer persistent child process precedes its sibling.
    @test getfield.(events, :legacy_priority) == [21, 21, 10]
    @test events[1].legacy_priority == events[3].legacy_priority + 11
    @test getfield.(events, :bud_id)[1:2] == reverse(UInt64.(trace.immediate_branch_bud_ids))
    child_states = [
        plant.status.bud_states[bud_id] for bud_id in UInt64.(trace.immediate_branch_bud_ids)
    ]
    @test all(state -> state.rhythm == 1.0, child_states)
    @test all(state -> state.bud_id != 0, child_states)

    run!(model; outputs=:none)

    @test plant.status.processed_events == 4
    @test length(plant.status.event_trace) == 4
    @test getfield.(plant.status.event_trace, :immediate_branch_count) == [2, 0, 0, 0]
    @test length(plant.status.bud_states) == 3
    @test length(plant.status.event_queue) == 3
    @test count(
        node -> symbol(node) == :GrowthUnit,
        traverse(topology.scene, identity),
    ) == 4
    for branch_axis in branch_axes
        child_internode = only(
            node for node in traverse(branch_axis, identity)
            if symbol(node) == :Internode
        )
        @test symbol(parent(child_internode)) == :Phytomer
        @test child_internode[:Phyllotaxy] == branch_axis[:Phyllotaxy]
    end
end

@testitem "Immediate depth limit stops the first over-limit child event" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=1.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_initial_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=10.0,
        maximum_immediate_branching_order=0.0,
        maximum_reiteration_order=10.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=3.0,
        parameters,
        seed=62,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    states = collect(values(plant.status.bud_states))
    sort!(states; by=state -> state.immediate_branching_order)
    @test getfield.(states, :immediate_branching_order) == [0, 1, 2]
    @test states[2].growth_unit_index == 1
    @test states[3].growth_unit_index == 0
    @test states[3].ended

    nodes = traverse(topology.scene, identity)
    over_limit_bud = only(
        node for node in nodes if node_id(node) == states[3].bud_id
    )
    over_limit_axis = parent(parent(over_limit_bud))
    @test symbol(over_limit_axis) == :Axis
    @test over_limit_bud[:State] == "ended"
    @test over_limit_axis[:State] == "ended"
    @test count(
        node -> symbol(node) == :GrowthUnit,
        traverse(over_limit_axis, identity),
    ) == 0
    @test !any(
        event -> event.bud_id == states[3].bud_id,
        values(plant.status.event_queue.events),
    )

    limit_trace = only(filter(
        trace -> get(trace, :immediate_branching_limit, false),
        plant.status.event_trace,
    ))
    @test limit_trace.immediate_branching_order == 2
    @test limit_trace.maximum_immediate_branching_order == 0
    @test AMAPSim._immediate_branching_limit(states[3], parameters, 0).exceeded
    @test !AMAPSim._immediate_branching_limit(states[3], parameters, 2).exceeded
    already_checked_state = deepcopy(states[3])
    already_checked_state.initial_dormancy = states[2].initial_dormancy
    @test !AMAPSim._immediate_branching_limit(
        already_checked_state,
        parameters,
        0,
    ).exceeded

    bypass_topology = build_initial_topology(parameters)
    bypass_model = build_model(
        bypass_topology;
        development_increment=2.0,
        parameters,
        seed=62,
    )
    bypass_plant = only(model_objects(bypass_model; scale=:Plant))
    run!(bypass_model; outputs=:none)
    bypass_state = only(
        state for state in values(bypass_plant.status.bud_states)
        if state.immediate_branching_order == 2
    )
    bypass_bud = only(
        node for node in traverse(bypass_topology.scene, identity)
        if node_id(node) == bypass_state.bud_id
    )
    bypass_axis = parent(parent(bypass_bud))
    bypass_axis[:Nature] = 2

    run!(bypass_model; outputs=:none)

    bypass_state = bypass_plant.status.bud_states[bypass_state.bud_id]
    @test bypass_state.growth_unit_index == 1
    @test count(
        node -> symbol(node) == :GrowthUnit,
        traverse(bypass_axis, identity),
    ) == 1
    @test !any(bypass_plant.status.event_trace) do trace
        trace.bud_id == bypass_state.bud_id &&
            get(trace, :immediate_branching_limit, false)
    end
end

@testitem "Emitted child axes select one stable category from bearer context" setup=[
    BotanicalArchitectureFixtures,
] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        preformed_count=1.0,
        maximum_growth_units=2.0,
        nondifferentiation_shift=1.0,
        differentiation_state_1_physiological_age=1.0,
        topology_counting_unit=0.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
    )
    root = AxisCategory(:orthotropic; initial_physiological_age=1)
    juvenile = AxisCategory(:juvenile_lateral; initial_physiological_age=2)
    adult = AxisCategory(:adult_lateral; initial_physiological_age=3)
    categories = (root, juvenile, adult)
    contexts = AxisInitiationContext[]
    initiation = CategoryInitiationModel() do context
        push!(contexts, context)
        return context.bearer_current_physiological_age < 3 ?
               :juvenile_lateral : :adult_lateral
    end
    topology = build_initial_topology(parameters; axis_category=root)
    model = build_model(
        topology;
        development_increment=0.5,
        parameters,
        seed=71,
        axis_categories=categories,
        category_initiation=initiation,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    first_child = only(filter(traverse(topology.scene, identity)) do node
        symbol(node) == :Axis && node !== topology.axis
    end)
    first_bud = only(node for node in traverse(first_child, identity) if symbol(node) == :Bud)
    @test first_child[:AxisCategory] === :juvenile_lateral
    @test first_child[:InitialPhysiologicalAge] == 2
    @test first_bud[:CurrentPhysiologicalAge] == 2

    plant.status.development_increment = 1.0
    run!(model; outputs=:none)

    children = sort!(
        filter(traverse(topology.scene, identity)) do node
            symbol(node) == :Axis &&
                node !== topology.axis &&
                node[:BearerAxisID] == node_id(topology.axis)
        end;
        by=node -> node[:BirthTime],
    )
    @test getindex.(children, :AxisCategory) == [
        :juvenile_lateral,
        :adult_lateral,
    ]
    @test getindex.(children, :InitialPhysiologicalAge) == [2, 3]
    @test all(
        axis -> get(node_attributes(axis), :PhysiologicalAge, nothing) === nothing,
        children,
    )
    @test first_child[:AxisCategory] === :juvenile_lateral
    @test first_child[:InitialPhysiologicalAge] == 2
    @test getfield.(contexts, :bearer_category) == [:orthotropic, :orthotropic]
    @test getfield.(contexts, :bearer_current_physiological_age) == [2.0, 3.0]
    @test getfield.(contexts, :growth_unit_physiological_age) == [1.0, 2.0]
    @test getfield.(contexts, :branching_type) == [:immediate, :immediate]
    @test all(context -> context.environment === nothing, contexts)
    @test AMAPSim._validate_physiological_age_state(
        topology.scene;
        categories,
    )

    blocked_calls = Ref(0)
    blocked_parameters = BotanicalArchitectureFixtures.parameters(
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
        maximum_reiteration_order=0.0,
    )
    blocked_topology = build_initial_topology(
        blocked_parameters;
        axis_category=root,
    )
    blocked_model = build_model(
        blocked_topology;
        development_increment=0.5,
        parameters=blocked_parameters,
        seed=72,
        axis_categories=categories,
        category_initiation=CategoryInitiationModel(context -> begin
            blocked_calls[] += 1
            :juvenile_lateral
        end),
    )
    run!(blocked_model; outputs=:none)
    @test blocked_calls[] == 0
    @test count(
        node -> symbol(node) == :Axis,
        traverse(blocked_topology.scene, identity),
    ) == 1
end

@testitem "Live internode dimensions mature through PlantGeom attributes" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        preformed_count=2.0,
        maximum_growth_units=1.0,
        initial_organ_length=10.0,
        length_variation_ratio=2.0,
        length_variation_zone=1.0,
        length_variation_lag=0.0,
        initial_organ_diameter=2.0,
        diameter_variation_ratio=1.0,
        diameter_variation_zone=1.0,
        diameter_variation_lag=0.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters,
        seed=63,
    )

    run!(model; outputs=:none)

    simulated_internodes = filter(traverse(topology.axis, identity)) do node
        symbol(node) == :Internode || return false
        parent_site = parent(node)
        get(node_attributes(parent_site), :AxisInternodeIndex, nothing) isa Integer
    end
    sort!(simulated_internodes; by=node -> parent(node)[:AxisInternodeIndex])
    @test getindex.(simulated_internodes, :Length) == [20.0, 10.0]
    @test getindex.(simulated_internodes, :Width) == [2.0, 2.0]
    @test getindex.(simulated_internodes, :Thickness) == [2.0, 2.0]
    @test getindex.(simulated_internodes, :GeometryPosition) == [0, 1]
    @test getindex.(simulated_internodes, :IndexFromTheoreticalEnd) == [1, 0]
    @test topology.axis[:TheoreticalGrowthUnitTestCount] == 2
    @test topology.axis[:TheoreticalGrowthUnitEndTime] == 1.0
    @test topology.axis[:TheoreticalGrowthUnitDuration] == 1.0
    @test topology.axis[:ProjectedTheoreticalTestCount] == 2

    run!(model; outputs=:none)

    @test topology.axis[:ProjectedTheoreticalTestCount] == 4
    @test getindex.(simulated_internodes, :IndexFromTheoreticalEnd) == [3, 2]
    @test getindex.(simulated_internodes, :Length) == [20.0, 20.0]

    # A local response belongs to one internode. The potential still
    # matures from 10 to 20, and a second refresh must not apply it twice.
    simulated_internodes[2][:ElongationFactor] = 0.75
    for (count, expected) in ((2, 7.5), (4, 15.0), (4, 15.0))
        AMAPSim._update_axis_dimensions!(topology.axis, 2, parameters;
            theoretical_test_count=count)
        @test getindex.(simulated_internodes, :Length) == [20.0, expected]
        @test getindex.(simulated_internodes, :Width) == [2.0, 2.0]
    end
    simulated_internodes[2][:ElongationFactor] = -1.0
    @test_throws DomainError AMAPSim._update_axis_dimensions!(topology.axis, 2, parameters)
end

@testitem "Nature-zero order limit stays fixed at the bearer initial age" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    maximum_order_curve = "0 2 1 1 2 0"
    axillary_probability_curve = "0 2 1 0 2 1"

    function run_branching_case(; delayed)
        parameters = BotanicalArchitectureFixtures.parameters(
            maximum_test_count=1.0,
            preformed_count=1.0,
            maximum_growth_units=2.0,
            nondifferentiation_shift=0.0,
            differentiation_state_1_physiological_age=1.0,
            lateral_nature=0.0,
            axillary_count=1.0,
            axillary_probability=axillary_probability_curve,
            immediate_initial_probability=delayed ? 0.0 : 1.0,
            immediate_branched_state_probability=0.0,
            delayed_initial_state_0_probability=delayed ? 0.0 : 1.0,
            delayed_initial_state_1_probability=delayed ? 1.0 : 0.0,
            delayed_state_1_stay_probability=1.0,
            delayed_state_1_to_0_probability=0.0,
            maximum_branching_order=maximum_order_curve,
        )
        topology = build_initial_topology(parameters)
        model = build_model(
            topology;
            development_increment=2.0,
            parameters,
            seed=64,
        )
        plant = only(model_objects(model; scale=:Plant))
        run!(model; outputs=:none)
        parent_trace = filter(
            trace -> trace.bud_id == UInt64(node_id(topology.bud)),
            plant.status.event_trace,
        )
        return (; parameters, topology, parent_trace)
    end

    immediate = run_branching_case(delayed=false)
    @test getfield.(immediate.parent_trace, :immediate_branch_count) == [0, 1]

    delayed = run_branching_case(delayed=true)
    @test getfield.(delayed.parent_trace, :delayed_branch_count) == [0, 1]

    for result in (immediate, delayed)
        limit = result.parameters.axis.topology.maximum_branching_order_nature_zero
        @test valueat(limit, 0.0) == 1.0
        @test valueat(limit, 1.0) == 0.0
        growth_units = filter(traverse(result.topology.axis, identity)) do node
            symbol(node) == :GrowthUnit &&
                AMAPSim._ancestor_with_symbol(node, :Axis) === result.topology.axis &&
                haskey(node_attributes(node), :PhysiologicalAge)
        end
        sort!(growth_units; by=node -> node[:GrowthUnitIndex])
        @test getindex.(growth_units, :PhysiologicalAge) == [1.0, 2.0]
        branch_axes = filter(traverse(result.topology.scene, identity)) do node
            symbol(node) == :Axis && node !== result.topology.axis
        end
        @test only(branch_axes)[:Order] == 1
    end
end

@testitem "Maximum reiteration order inhibits a qualifying immediate whorl" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        lateral_nature=0.0,
        axillary_count=2.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
        maximum_reiteration_order=0.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=0.5,
        parameters,
        seed=65,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    trace = only(plant.status.event_trace)
    @test trace.immediate_branch_count == 0
    @test isempty(trace.immediate_branch_axis_ids)
    @test isempty(trace.immediate_branch_bud_ids)
    @test plant.status.processed_events == 1
    @test length(plant.status.bud_states) == 1
    @test length(plant.status.event_queue) == 1
    @test topology.axis[:ReiterationOrder] == 0
    @test count(
        node -> symbol(node) == :Axis,
        traverse(topology.scene, identity),
    ) == 1
end

@testitem "Immediate semi-Markov branching retains positional residence" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branching_model=1,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=0.5,
        parameters=parameters,
        seed=67,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    @test plant.status.processed_events == 1
    @test length(plant.status.bud_states) == 2
    @test length(plant.status.event_queue) == 2
    trace = only(plant.status.event_trace)
    @test trace.immediate_branch_count == 1
    @test length(trace.immediate_branch_axis_ids) == 1
    @test length(trace.immediate_branch_bud_ids) == 1

    parent_state = plant.status.bud_states[UInt64(node_id(topology.bud))]
    semi_markov_state = only(parent_state.immediate_semimarkov_states)
    @test semi_markov_state.branched === true
    @test semi_markov_state.remaining_positions == 1

    nodes = traverse(topology.scene, identity)
    branch_axis = only(
        node for node in nodes if symbol(node) == :Axis && node !== topology.axis
    )
    @test branch_axis[:Order] == 1
    @test branch_axis[:WhorlSlot] == 1
    events = sort!(collect(values(plant.status.event_queue.events)); by=event_priority)
    @test getfield.(events, :legacy_priority) == [21, 10]
end

@testitem "Immediate Markov state resets at growth-unit boundaries" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        preformed_count=1.0,
        maximum_growth_units=2.0,
        topology_counting_unit=0.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.5,
        parameters=parameters,
        seed=71,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    parent_bud_id = UInt64(node_id(topology.bud))
    parent_trace = filter(
        event -> event.bud_id == parent_bud_id,
        plant.status.event_trace,
    )
    @test length(parent_trace) == 2
    @test getfield.(parent_trace, :immediate_branch_count) == [1, 1]
    parent_state = plant.status.bud_states[parent_bud_id]
    @test only(parent_state.immediate_markov_states) === true
    @test count(
        node -> symbol(node) == :Axis,
        traverse(topology.scene, identity),
    ) == 3
end

@testitem "Immediate Markov state resets when initial probability changes" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    initial_probability_surface = "0 1 1 0 0 2 1 0 2 1"
    parameters = BotanicalArchitectureFixtures.parameters(
        preformed_count=2.0,
        maximum_growth_units=1.0,
        topology_counting_unit=0.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_initial_probability=initial_probability_surface,
        immediate_unbranched_state_probability=1.0,
        axillary_phase_angle=0.1,
        phyllotaxy_angle=0.2,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters=parameters,
        seed=72,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    parent_bud_id = UInt64(node_id(topology.bud))
    parent_trace = filter(
        event -> event.bud_id == parent_bud_id,
        plant.status.event_trace,
    )
    @test getfield.(parent_trace, :immediate_branch_count) == [0, 1]
    parent_state = plant.status.bud_states[parent_bud_id]
    @test only(parent_state.immediate_markov_states) === true
    @test only(parent_state.immediate_markov_initial_probabilities) == 1.0
    @test only(parent_state.immediate_markov_previous_positions) == 1.0
    @test only(parent_state.immediate_markov_previous_zone_indices) == 1
    @test count(
        node -> symbol(node) == :Axis,
        traverse(topology.scene, identity),
    ) == 2
    branch_axis = only(
        node for node in traverse(topology.scene, identity)
        if symbol(node) == :Axis && node !== topology.axis
    )
    lateral = only(parameters.lateral_productions)
    expected_phyllotaxy = valueat(
        lateral.global_parameters.phyllotaxy_angle,
        1.0,
    ) + valueat(
        lateral.global_parameters.axillary_phase_angle,
        0.0,
    )
    @test branch_axis[:Phyllotaxy] == expected_phyllotaxy
end

@testitem "Immediate Markov previous site follows every realized internode" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    initial_probability_surface = "0 1 1 0 0 2 1 0 2 1"
    parameters = BotanicalArchitectureFixtures.parameters(
        preformed_count=2.0,
        maximum_growth_units=1.0,
        production_start=2.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_initial_probability=initial_probability_surface,
        immediate_unbranched_state_probability=1.0,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=0.5,
        parameters,
        seed=74,
    )
    plant = only(model_objects(model; scale=:Plant))
    parent_bud_id = UInt64(node_id(topology.bud))

    run!(model; outputs=:none)

    parent_state = plant.status.bud_states[parent_bud_id]
    @test only(parent_state.immediate_markov_states) === nothing
    @test only(parent_state.immediate_markov_initial_probabilities) === nothing
    @test only(parent_state.immediate_markov_previous_positions) == 0.0
    @test only(parent_state.immediate_markov_previous_zone_indices) == 1
    @test only(plant.status.event_trace).immediate_branch_count == 0

    # Seed a prior automaton state to make the second-site reset observable.
    # The first realized site was outside the production window but is still
    # the C++ "previous internode" used to re-evaluate the initial surface.
    parent_state.immediate_markov_states[1] = false
    run!(model; outputs=:none)

    parent_state = plant.status.bud_states[parent_bud_id]
    @test last(plant.status.event_trace).immediate_branch_count == 1
    @test only(parent_state.immediate_markov_initial_probabilities) == 1.0
    @test only(parent_state.immediate_markov_previous_positions) == 1.0
    @test only(parent_state.immediate_markov_previous_zone_indices) == 1

    nature_two_topology = build_initial_topology(parameters)
    nature_two_topology.axis[:Nature] = 2
    nature_two_model = build_model(
        nature_two_topology;
        development_increment=0.5,
        parameters,
        seed=74,
    )
    nature_two_plant = only(model_objects(nature_two_model; scale=:Plant))
    run!(nature_two_model; outputs=:none)
    nature_two_state = nature_two_plant.status.bud_states[
        UInt64(node_id(nature_two_topology.bud))
    ]
    @test only(nature_two_state.immediate_markov_previous_positions) == 0.0
    @test only(nature_two_state.immediate_markov_previous_zone_indices) == 1
    @test only(nature_two_plant.status.event_trace).immediate_branch_count == 0
end

@testitem "Immediate semi-Markov residence resets at growth-unit boundaries" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        preformed_count=1.0,
        maximum_growth_units=2.0,
        topology_counting_unit=0.0,
        lateral_nature=0.0,
        axillary_count=0.0,
        axillary_probability=1.0,
        immediate_unbranched_minimum_residence=5.0,
        immediate_branching_model=1,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.5,
        parameters=parameters,
        seed=73,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    parent_state = plant.status.bud_states[UInt64(node_id(topology.bud))]
    semi_markov_state = only(parent_state.immediate_semimarkov_states)
    @test semi_markov_state.branched === true
    @test semi_markov_state.remaining_positions == 5
    @test plant.status.processed_events == 2
end

@testitem "Live insertion angle matures as the bearer extends" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=2.0,
        topology_counting_unit=2.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        initial_organ_insertion_angle=60.0,
        insertion_angle_variation_ratio=0.5,
        insertion_angle_variation_zone=1.0,
        insertion_angle_variation_lag=0.0,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=2.0,
        parameters,
        seed=74,
    )

    run!(model; outputs=:none)

    branch_axis = only(filter(traverse(topology.scene, identity)) do node
        symbol(node) == :Axis || return false
        get(node_attributes(node), :BranchingType, nothing) == "immediate"
    end)
    initial_angle = valueat(
        parameters.axis.geometry.initial_organ_insertion_angle,
        0.0,
    )
    @test branch_axis[:InsertionPositionFromTip] == 1
    @test branch_axis[:YInsertionAngle] == 0.5 * initial_angle
    first_internode = only(
        node for node in traverse(branch_axis, identity)
        if symbol(node) == :Internode
    )
    @test first_internode[:InsertionPositionFromTip] == 1
    @test first_internode[:YInsertionAngle] == branch_axis[:YInsertionAngle]
end

@testitem "Live sympodial boundaries retain topology mode and maturing angle" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    growth_unit_parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=3.0,
        sympodial_probability_between_growth_units=-1.0,
        initial_sympodial_angle=60.0,
        final_sympodial_angle=20.0,
        sympodial_angle_variation_zone=2.0,
    )
    growth_unit_topology = build_initial_topology(growth_unit_parameters)
    growth_unit_model = build_model(
        growth_unit_topology;
        development_increment=3.0,
        parameters=growth_unit_parameters,
        seed=75,
    )

    run!(growth_unit_model; outputs=:none)

    second_growth_unit = only(filter(
        traverse(growth_unit_topology.axis, identity),
    ) do node
        symbol(node) == :GrowthUnit && node[:GrowthUnitIndex] == 2
    end)
    @test second_growth_unit[:SympodialTransition] === true
    @test second_growth_unit[:SympodialPlanar] === true
    second_growth_unit_internode = only(filter(
        traverse(second_growth_unit, identity),
    ) do node
        symbol(node) == :Internode
    end)
    initial_angle = valueat(
        growth_unit_parameters.axis.geometry.initial_sympodial_angle,
        0.0,
    )
    final_angle = valueat(
        growth_unit_parameters.axis.geometry.final_sympodial_angle,
        0.0,
    )
    @test second_growth_unit_internode[:SympodialBoundary] == "growth_unit"
    @test second_growth_unit_internode[:SympodialTransition] === true
    @test second_growth_unit_internode[:SympodialPlanar] === true
    @test second_growth_unit_internode[:IndexFromTheoreticalEnd] == 1
    @test second_growth_unit_internode[:SympodialAngle] ==
          (initial_angle + final_angle) / 2

    cycle_parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=2.0,
        preformed_count=1.0,
        second_cycle_preformed_count=1.0,
        second_cycle_preformed_elongation_probability=1.0,
        second_cycle_two_zone=0.0,
        initial_polycyclism_probability=0.0,
        maximum_growth_units=1.0,
        sympodial_probability_between_growth_cycles=-1.0,
        initial_sympodial_angle=45.0,
        final_sympodial_angle=15.0,
        sympodial_angle_variation_zone=2.0,
    )
    cycle_topology = build_initial_topology(cycle_parameters)
    cycle_model = build_model(
        cycle_topology;
        development_increment=1.0,
        parameters=cycle_parameters,
        seed=76,
    )

    run!(cycle_model; outputs=:none)

    second_cycle = only(filter(traverse(cycle_topology.axis, identity)) do node
        symbol(node) == :GrowthCycle && node[:CycleIndex] == 2
    end)
    @test second_cycle[:SympodialTransition] === true
    @test second_cycle[:SympodialPlanar] === true
    second_cycle_internode = only(filter(traverse(second_cycle, identity)) do node
        symbol(node) == :Internode
    end)
    @test second_cycle_internode[:SympodialBoundary] == "growth_cycle"
    @test second_cycle_internode[:SympodialTransition] === true
    @test second_cycle_internode[:SympodialPlanar] === true
    @test second_cycle_internode[:SympodialAngle] == valueat(
        cycle_parameters.axis.geometry.initial_sympodial_angle,
        0.0,
    )
end

@testitem "PlantGeom bridge reconstructs branched axes without compounding insertion" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using LinearAlgebra: dot, norm
    using MultiScaleTreeGraph
    using PlantGeom
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=2.0,
        preformed_count=2.0,
        maximum_growth_units=1.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        initial_organ_insertion_angle=60.0,
        phyllotaxy_angle=90.0,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=2.0,
        parameters,
        seed=77,
    )

    run!(model; outputs=:none)
    signature = topology_signature(topology.scene)
    build_geometry!(topology; internode_sides=7)
    @test topology_signature(topology.scene) == signature

    branch_axis = only(filter(traverse(topology.scene, identity)) do node
        symbol(node) == :Axis || return false
        get(node_attributes(node), :BranchingType, nothing) == "immediate"
    end)
    branch_internodes = sort!(filter(traverse(branch_axis, identity)) do node
        symbol(node) == :Internode
    end; by=node -> parent(node)[:AxisInternodeIndex])
    @test length(branch_internodes) == 2
    @test all(node -> node[:geometry] isa PlantGeom.ExtrudedTubeGeometry, branch_internodes)
    @test get(node_attributes(branch_internodes[1]), :Phyllotaxy, nothing) isa Real
    @test get(node_attributes(branch_internodes[1]), :YInsertionAngle, nothing) isa Real
    @test get(node_attributes(branch_internodes[2]), :Phyllotaxy, nothing) === nothing
    @test get(node_attributes(branch_internodes[2]), :YInsertionAngle, nothing) === nothing

    bearer_index = branch_axis[:BearerAxisInternodeIndex]
    function owning_axis(node)
        current = parent(node)
        while current !== nothing && symbol(current) != :Axis
            current = parent(current)
        end
        return current
    end
    bearer_internode = only(filter(traverse(topology.axis, identity)) do node
        symbol(node) == :Internode || return false
        owning_axis(node) === topology.axis || return false
        get(
            node_attributes(parent(node)),
            :AxisInternodeIndex,
            nothing,
        ) == bearer_index
    end)
    bearer_geometry = bearer_internode[:geometry]
    bearer_base = bearer_geometry.transformation(first(bearer_geometry.path))
    bearer_tip = bearer_geometry.transformation(last(bearer_geometry.path))
    first_geometry = branch_internodes[1][:geometry]
    first_base = first_geometry.transformation(first(first_geometry.path))
    first_tip = first_geometry.transformation(last(first_geometry.path))
    second_geometry = branch_internodes[2][:geometry]
    second_base = second_geometry.transformation(first(second_geometry.path))
    second_tip = second_geometry.transformation(last(second_geometry.path))

    @test collect(first_base) ≈ collect(bearer_tip) atol=1.0e-12
    @test collect(second_base) ≈ collect(first_tip) atol=1.0e-12
    bearer_direction = (bearer_tip - bearer_base) / norm(bearer_tip - bearer_base)
    first_direction = (first_tip - first_base) / norm(first_tip - first_base)
    second_direction = (second_tip - second_base) / norm(second_tip - second_base)
    @test acos(clamp(dot(bearer_direction, first_direction), -1.0, 1.0)) ≈
          branch_axis[:YInsertionAngle] atol=1.0e-12
    @test collect(second_direction) ≈ collect(first_direction) atol=1.0e-12
    @test first_geometry.n_sides == 7

    # Geometry refreshes must select the first product by the explicit
    # AxisInternodeIndex, not by tree order, while ignoring nested-axis and
    # non-program products.
    direct_products = traverse(
        branch_axis,
        identity;
        type=typeof(branch_axis),
        filter_fun=node ->
            symbol(node) == :Internode &&
            AMAPSim._ancestor_with_symbol(node, :Axis) === branch_axis,
    )
    @test length(direct_products) == 2
    tree_first, tree_second = direct_products
    parent(tree_first)[:AxisInternodeIndex] = 2
    parent(tree_second)[:AxisInternodeIndex] = 1
    tree_first[:YInsertionAngle] = -101.0
    tree_second[:YInsertionAngle] = -102.0

    decoy = Node(
        parent(tree_first),
        NodeMTG(:/, :Flower, 2, AMAPSim.AMAPSIM_MTG_SCALES.organ),
        Dict{Symbol,Any}(
            :YInsertionAngle => -201.0,
            :InsertionPositionFromTip => -201,
        ),
    )
    nested_axis = Node(
        parent(tree_first),
        NodeMTG(:+, :Axis, 99, AMAPSim.AMAPSIM_MTG_SCALES.axis),
        Dict{Symbol,Any}(
            :BearerAxisID => node_id(branch_axis),
            :InitialPhysiologicalAge => 99.0,
        ),
    )
    nested_growth_unit = Node(
        nested_axis,
        NodeMTG(:/, :GrowthUnit, 99, AMAPSim.AMAPSIM_MTG_SCALES.growth_unit),
        Dict{Symbol,Any}(
            :GrowthUnitIndex => 99,
            :PhysiologicalAge => 99.0,
        ),
    )
    nested_phytomer = Node(
        nested_growth_unit,
        NodeMTG(:/, :Phytomer, 99, AMAPSim.AMAPSIM_MTG_SCALES.phytomer),
        Dict{Symbol,Any}(
            :AxisPhytomerIndex => 99,
            :AxisInternodeIndex => 0,
            :LegacyAxisTestIndex => 99,
        ),
    )
    nested_product = Node(
        nested_phytomer,
        NodeMTG(:/, :Internode, 1, AMAPSim.AMAPSIM_MTG_SCALES.organ),
        Dict{Symbol,Any}(
            :YInsertionAngle => -301.0,
            :InsertionPositionFromTip => -301,
        ),
    )
    @test nested_product in traverse(branch_axis, identity)

    expected_angle = branch_axis[:YInsertionAngle]
    expected_position = branch_axis[:InsertionPositionFromTip]
    scene_version_before = PlantGeom.scene_version(topology.scene)
    AMAPSim._update_axis_dimensions!(
        topology.axis,
        topology.axis[:DevelopmentSiteCount],
        parameters,
    )

    @test PlantGeom.scene_version(topology.scene) == scene_version_before + 1
    @test branch_axis[:YInsertionAngle] == expected_angle
    @test branch_axis[:InsertionPositionFromTip] == expected_position
    @test tree_first[:YInsertionAngle] == -101.0
    @test tree_second[:YInsertionAngle] == expected_angle
    @test decoy[:YInsertionAngle] == -201.0
    @test decoy[:InsertionPositionFromTip] == -201
    @test nested_product[:YInsertionAngle] == -301.0
    @test nested_product[:InsertionPositionFromTip] == -301
end

@testitem "Floating apical windows prune branches and pending events" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        preformed_count=2.0,
        maximum_growth_units=1.0,
        topology_counting_unit=0.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        production_end=0.0,
        branching_direction=1.0,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters=parameters,
        seed=75,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    parent_bud_id = UInt64(node_id(topology.bud))
    parent_trace = filter(
        event -> event.bud_id == parent_bud_id,
        plant.status.event_trace,
    )
    @test length(parent_trace) == 2
    @test getfield.(parent_trace, :immediate_branch_count) == [1, 1]
    @test getfield.(parent_trace, :floating_cancelled_event_count) == [0, 1]
    @test length(parent_trace[2].floating_branch_axis_ids) == 1
    @test length(parent_trace[2].floating_branch_bud_ids) == 1
    # At time 1.0, the child's priority 21 precedes the parent's cleanup priority 10.
    @test plant.status.processed_events == 3
    @test length(plant.status.bud_states) == 2
    @test length(plant.status.event_queue) == 2
    @test count(
        event -> event.process == :initial_dormancy,
        values(plant.status.event_queue.events),
    ) == 1
    @test count(
        event -> event.process == :total_pruning,
        values(plant.status.event_queue.events),
    ) == 1

    parent_axis_id = node_id(topology.axis)
    nodes = traverse(topology.scene, identity)
    surviving_branches = filter(nodes) do node
        symbol(node) == :Axis || return false
        attributes = node_attributes(node)
        get(attributes, :BearerAxisID, nothing) == parent_axis_id
    end
    @test length(surviving_branches) == 1
    @test only(surviving_branches)[:BearerAxisInternodeIndex] == 2
    @test symbol(parent(only(surviving_branches))) == :Phytomer
    removed_bearer_phytomer = only(filter(nodes) do node
        symbol(node) == :Phytomer || return false
        attributes = node_attributes(node)
        get(attributes, :GrowthUnitPhytomerIndex, nothing) == 1
    end)
    @test removed_bearer_phytomer[:LegacyGrowthUnitTestIndex] == 1
    @test removed_bearer_phytomer[:BranchingState] == "undifferentiated"
    @test plant.status.branching_site_states[
        UInt64(node_id(removed_bearer_phytomer))
    ] == [AMAPSim.BranchingSiteImmediate]
    @test !any(
        event -> event.bud_id in parent_trace[2].floating_branch_bud_ids,
        values(plant.status.event_queue.events),
    )
end

@testitem "Floating apical cleanup removes same-production delayed branches" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=2.0,
        topology_counting_unit=2.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        production_end=1.0,
        branching_direction=1.0,
        immediate_initial_probability=0.0,
        immediate_unbranched_state_probability=1.0,
        immediate_branched_state_probability=0.0,
        delayed_initial_state_0_probability=0.0,
        delayed_initial_state_1_probability=1.0,
        delayed_state_1_stay_probability=0.0,
        delayed_state_1_to_0_probability=1.0,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=2.0,
        parameters,
        seed=117,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    parent_bud_id = UInt64(node_id(topology.bud))
    parent_trace = filter(
        event -> event.bud_id == parent_bud_id,
        plant.status.event_trace,
    )
    @test length(parent_trace) == 2
    @test getfield.(parent_trace, :immediate_branch_count) == [0, 0]
    @test getfield.(parent_trace, :delayed_branch_count) == [1, 0]
    @test parent_trace[2].floating_branch_axis_ids ==
          parent_trace[1].delayed_branch_axis_ids
    @test parent_trace[2].floating_branch_bud_ids ==
          parent_trace[1].delayed_branch_bud_ids
    @test parent_trace[2].floating_cancelled_event_count == 1
    @test all(parent_trace[1].delayed_branch_bud_ids) do bud_id
        !haskey(plant.status.bud_states, UInt64(bud_id))
    end
    @test !any(traverse(topology.scene, identity)) do node
        symbol(node) == :Axis && node !== topology.axis
    end
end

@testitem "Delayed Markov branching scans a completed growth unit" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        preformed_count=2.0,
        maximum_growth_units=1.0,
        topology_counting_unit=0.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_initial_probability=0.0,
        delayed_initial_state_0_probability=0.0,
        delayed_initial_state_1_probability=1.0,
        delayed_state_1_stay_probability=1.0,
        delayed_state_1_to_0_probability=0.0,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters=parameters,
        seed=79,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    parent_bud_id = UInt64(node_id(topology.bud))
    parent_trace = filter(
        event -> event.bud_id == parent_bud_id,
        plant.status.event_trace,
    )
    @test getfield.(parent_trace, :immediate_branch_count) == [0, 0]
    @test getfield.(parent_trace, :delayed_branch_count) == [0, 2]
    @test length(parent_trace[2].delayed_branch_axis_ids) == 2
    @test length(parent_trace[2].delayed_branch_bud_ids) == 2
    @test plant.status.processed_events == 2
    @test length(plant.status.bud_states) == 3
    @test length(plant.status.event_queue) == 3
    @test all(parent_trace[2].delayed_branch_bud_ids) do bud_id
        plant.status.bud_states[UInt64(bud_id)].immediate_branching_order == 0
    end

    parent_state = plant.status.bud_states[parent_bud_id]
    @test only(parent_state.delayed_markov_states) == DelayedType1
    nodes = traverse(topology.scene, identity)
    branch_axes = filter(nodes) do node
        symbol(node) == :Axis || return false
        get(node_attributes(node), :BranchingType, nothing) == "delayed_type_1"
    end
    @test length(branch_axes) == 2
    @test getindex.(branch_axes, :InitialPhysiologicalAge) == [3.0, 3.0]
    @test all(
        axis -> get(node_attributes(axis), :PhysiologicalAge, nothing) === nothing,
        branch_axes,
    )
    @test getindex.(branch_axes, :ReiterationOrder) == [0, 0]
    @test getindex.(branch_axes, :DevelopmentSiteCount) == [0, 0]
    @test getindex.(branch_axes, :PhytomerCount) == [0, 0]
    @test sort(getindex.(branch_axes, :BearerAxisInternodeIndex)) == [1, 2]
    delayed_phytomers = filter(nodes) do node
        symbol(node) == :Phytomer || return false
        get(node_attributes(node), :BranchingState, nothing) == "delayed_type_1"
    end
    @test length(delayed_phytomers) == 2
    @test all(axis -> parent(axis) in delayed_phytomers, branch_axes)
    @test all(
        axis -> axis[:BearerPhytomerID] == node_id(parent(axis)),
        branch_axes,
    )
    @test all(axis -> axis[:BearerAxisID] == node_id(topology.axis), branch_axes)
    @test all(branch_axes) do axis
        phytomer = parent(axis)
        bearer_internode = only(
            child for child in children(phytomer) if symbol(child) == :Internode
        )
        axis[:BearerAxisPhytomerIndex] == phytomer[:AxisPhytomerIndex] &&
            axis[:BearerAxisInternodeIndex] == phytomer[:AxisInternodeIndex] &&
            axis[:BearerInternodeID] == node_id(bearer_internode)
    end
    mktempdir() do directory
        path = joinpath(directory, "delayed-branches.mtg")
        @test write_plant(path, topology) == abspath(path)
    end
    events = sort!(filter(
        event -> event.process == :initial_dormancy,
        collect(values(plant.status.event_queue.events)),
    ); by=event_priority)
    @test getfield.(events, :time) == [1.5, 1.5]
    @test getfield.(events, :legacy_priority) == [21, 21]
    pruning_event = only(filter(
        event -> event.process == :total_pruning,
        collect(values(plant.status.event_queue.events)),
    ))
    @test pruning_event.bud_id == parent_bud_id
    @test pruning_event.time == 10000.0
end

@testitem "Basal scans preserve exact predecessor codes according to topology scope" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    function run_case(topology_counting_unit)
        parameters = BotanicalArchitectureFixtures.parameters(
            topology_counting_unit=topology_counting_unit,
        )
        topology = build_initial_topology(parameters)
        model = build_model(
            topology;
            development_increment=1.0,
            parameters,
            seed=80,
        )
        plant = only(model_objects(model; scale=:Plant))
        parent_bud_id = UInt64(node_id(topology.bud))
        state = deepcopy(plant.status.bud_states[parent_bud_id])
        state.legacy_branching_states[1] = AMAPSim.BranchingSiteImmediate
        previous_phytomer = Node(
            topology.axis,
            NodeMTG(:/, :Phytomer, 1, AMAPSim.AMAPSIM_MTG_SCALES.phytomer),
            Dict{Symbol,Any}(
                :AxisInternodeIndex => 1,
                :LegacyGrowthUnitTestIndex => 1,
                :LegacyCycleTestIndex => 1,
                :LegacyAxisTestIndex => 1,
            ),
        )
        current_phytomer = Node(
            topology.axis,
            NodeMTG(:/, :Phytomer, 2, AMAPSim.AMAPSIM_MTG_SCALES.phytomer),
            Dict{Symbol,Any}(
                :AxisInternodeIndex => 2,
                :LegacyGrowthUnitTestIndex => 1,
                :LegacyCycleTestIndex => 1,
                :LegacyAxisTestIndex => 2,
            ),
        )
        ledger = Dict{UInt64,Vector{AMAPSim.LegacyBranchingSiteState}}(
            UInt64(node_id(previous_phytomer)) => [AMAPSim.BranchingSiteImmediate],
        )
        return AMAPSim._initial_markov_scan_state(
            state,
            parameters,
            topology.axis,
            current_phytomer,
            0.0,
            0,
            ledger,
            1,
            1,
        )
    end

    axis_scoped = run_case(2.0)
    @test axis_scoped == AMAPSim.BranchingSiteImmediate
    @test AMAPSim._delayed_markov_result_state(
        axis_scoped,
        AMAPSim.DelayedType1,
    ) == AMAPSim.BranchingSiteImmediate
    @test AMAPSim._immediate_state_from_branching_site(axis_scoped) === true
    @test run_case(0.0) == AMAPSim.BranchingSiteUndefined
end

@testitem "Branching reset topology uses the one-based growth-unit age" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    function run_case(topology_counting_unit)
        parameters = BotanicalArchitectureFixtures.parameters(
            topology_counting_unit=topology_counting_unit,
        )
        topology = build_initial_topology(parameters)
        model = build_model(
            topology;
            development_increment=1.0,
            parameters,
            seed=112,
        )
        plant = only(model_objects(model; scale=:Plant))
        parent_bud_id = UInt64(node_id(topology.bud))
        state = deepcopy(plant.status.bud_states[parent_bud_id])
        state.legacy_branching_states[1] = AMAPSim.BranchingSiteImmediate
        previous_phytomer = Node(
            topology.axis,
            NodeMTG(:/, :Phytomer, 1, AMAPSim.AMAPSIM_MTG_SCALES.phytomer),
            Dict{Symbol,Any}(
                :AxisInternodeIndex => 1,
                :LegacyGrowthUnitTestIndex => 1,
                :LegacyCycleTestIndex => 1,
                :LegacyAxisTestIndex => 1,
            ),
        )
        current_phytomer = Node(
            topology.axis,
            NodeMTG(:/, :Phytomer, 2, AMAPSim.AMAPSIM_MTG_SCALES.phytomer),
            Dict{Symbol,Any}(
                :AxisInternodeIndex => 2,
                :LegacyGrowthUnitTestIndex => 1,
                :LegacyCycleTestIndex => 1,
                :LegacyAxisTestIndex => 2,
            ),
        )
        ledger = Dict{UInt64,Vector{AMAPSim.LegacyBranchingSiteState}}(
            UInt64(node_id(previous_phytomer)) => [AMAPSim.BranchingSiteImmediate],
        )
        return (;
            parameters,
            seed=AMAPSim._initial_markov_scan_state(
                state,
                parameters,
                topology.axis,
                current_phytomer,
                0.0,
                0,
                ledger,
                1,
                1,
            ),
        )
    end

    age_varying_unit = "0 2 1 2 2 0"
    age_varying = run_case(age_varying_unit)
    unit = age_varying.parameters.axis.topology.topology_counting_unit
    @test valueat(unit, 0.0) == 2.0
    @test valueat(unit, 1.0) == 0.0
    @test age_varying.seed == AMAPSim.BranchingSiteUndefined
    @test run_case(2.0).seed == AMAPSim.BranchingSiteImmediate
end

@testitem "Outer branching nature uses one-based age while child nature uses reference age" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=1.0,
        lateral_nature="0 2 1 2 2 0",
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_initial_probability=1.0,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters,
        seed=113,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    trace = only(filter(
        event -> event.bud_id == UInt64(node_id(topology.bud)),
        plant.status.event_trace,
    ))
    @test trace.immediate_branch_count == 1
    child_axis = only(filter(traverse(topology.scene, identity)) do node
        symbol(node) == :Axis && node !== topology.axis
    end)
    @test child_axis[:Order] == 0
    @test child_axis[:Nature] == 2

    inhibited_parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=1.0,
        lateral_nature="0 2 1 0 2 10",
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_initial_probability=1.0,
        maximum_branching_order=1.0,
    )
    inhibited_topology = build_initial_topology(inhibited_parameters)
    inhibited_model = build_model(
        inhibited_topology;
        development_increment=1.0,
        parameters=inhibited_parameters,
        seed=113,
    )
    inhibited_plant = only(model_objects(inhibited_model; scale=:Plant))
    run!(inhibited_model; outputs=:none)
    @test only(inhibited_plant.status.event_trace).immediate_branch_count == 0
end

@testitem "Zero type-1 jump gives delayed Markov growth-unit coordinates" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    function run_case(minimum_jump)
        parameters = BotanicalArchitectureFixtures.parameters(
            maximum_test_count=1.0,
            preformed_count=1.0,
            maximum_growth_units=2.0,
            topology_counting_unit=2.0,
            lateral_nature=0.0,
            axillary_count=1.0,
            axillary_probability=1.0,
            production_start=1.0,
            production_end=1.0,
            immediate_initial_probability=0.0,
            immediate_unbranched_state_probability=1.0,
            delayed_type_1_minimum_jump=minimum_jump,
            delayed_initial_state_0_probability=0.0,
            delayed_initial_state_1_probability=1.0,
            delayed_state_1_stay_probability=1.0,
            delayed_state_1_to_0_probability=0.0,
            maximum_branching_order=1.0,
        )
        topology = build_initial_topology(parameters)
        model = build_model(
            topology;
            development_increment=1.0,
            parameters,
            seed=114,
        )
        plant = only(model_objects(model; scale=:Plant))
        run!(model; outputs=:none)
        run!(model; outputs=:none)
        parent_trace = filter(
            event -> event.bud_id == UInt64(node_id(topology.bud)),
            plant.status.event_trace,
        )
        return getfield.(parent_trace, :delayed_branch_count)
    end

    @test run_case(0.0) == [1, 1]
    @test run_case(-3.0) == [1, 0]
end

@testitem "Delayed Markov resets against an ineligible physical middle site" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    immediate_surface = "0 1 1 0 0 3 1 0 2 1 3 0"
    delayed_initial_zero_surface = "0 1 1 0 0 3 1 1 2 0 3 1"
    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=3.0,
        preformed_count=3.0,
        maximum_growth_units=1.0,
        topology_counting_unit=2.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_initial_probability=immediate_surface,
        delayed_initial_state_0_probability=delayed_initial_zero_surface,
        delayed_initial_state_1_probability=0.0,
        delayed_state_0_stay_probability=0.0,
        delayed_state_0_to_1_probability=1.0,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters,
        seed=82,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    parent_trace = filter(
        trace -> trace.bud_id == UInt64(node_id(topology.bud)),
        plant.status.event_trace,
    )
    @test getfield.(parent_trace, :immediate_branch_count) == [0, 1, 0]
    @test getfield.(parent_trace, :delayed_branch_count) == [0, 0, 0]
    phytomers = sort!(filter(traverse(topology.axis, identity)) do node
        symbol(node) == :Phytomer &&
            AMAPSim._ancestor_with_symbol(node, :Axis) === topology.axis
    end; by=node -> node[:AxisInternodeIndex])
    @test [
        only(plant.status.branching_site_states[UInt64(node_id(phytomer))])
        for phytomer in phytomers
    ] == [
        AMAPSim.BranchingSiteUnbranched,
        AMAPSim.BranchingSiteImmediate,
        AMAPSim.BranchingSiteUnbranched,
    ]
end

@testitem "Delayed branches start at the theoretical growth-unit end" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=5.0,
        preformed_count=2.0,
        maximum_growth_units=1.0,
        topology_counting_unit=0.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_initial_probability=0.0,
        delayed_initial_state_0_probability=0.0,
        delayed_initial_state_1_probability=1.0,
        delayed_state_1_stay_probability=1.0,
        delayed_state_1_to_0_probability=0.0,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters,
        seed=83,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    parent_bud_id = UInt64(node_id(topology.bud))
    parent_trace = filter(
        event -> event.bud_id == parent_bud_id,
        plant.status.event_trace,
    )
    @test getfield.(parent_trace, :time) == [0.2, 0.4]
    @test topology.axis[:TheoreticalGrowthUnitEndTime] == 1.0

    branch_axes = filter(traverse(topology.scene, identity)) do node
        symbol(node) == :Axis || return false
        get(node_attributes(node), :BranchingType, nothing) == "delayed_type_1"
    end
    @test length(branch_axes) == 2
    @test getindex.(branch_axes, :BirthTime) == [1.0, 1.0]

    child_events = sort!(filter(
        event -> event.process == :initial_dormancy,
        collect(values(plant.status.event_queue.events)),
    ); by=event_priority)
    @test getfield.(child_events, :time) == [1.2, 1.2]
end

@testitem "Lateral productions keep independent site occupancy" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        preformed_count=2.0,
        maximum_growth_units=1.0,
        topology_counting_unit=0.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_initial_probability=0.0,
        delayed_initial_state_0_probability=0.0,
        delayed_initial_state_1_probability=1.0,
        delayed_state_1_stay_probability=1.0,
        delayed_state_1_to_0_probability=0.0,
        maximum_branching_order=1.0,
    )
    immediate_parameters = BotanicalArchitectureFixtures.parameters(
        preformed_count=2.0,
        maximum_growth_units=1.0,
        lateral_nature=2.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_initial_probability=1.0,
        immediate_branched_state_probability=1.0,
        immediate_initial_rhythm=100.0,
        delayed_initial_state_0_probability=1.0,
        delayed_initial_state_1_probability=0.0,
    )
    push!(
        parameters.lateral_productions,
        only(immediate_parameters.lateral_productions),
    )

    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters,
        seed=81,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    parent_bud_id = UInt64(node_id(topology.bud))
    parent_trace = filter(
        event -> event.bud_id == parent_bud_id,
        plant.status.event_trace,
    )
    @test getfield.(parent_trace, :immediate_branch_count) == [1, 1]
    @test getfield.(parent_trace, :delayed_branch_count) == [0, 2]

    parent_axis_id = node_id(topology.axis)
    branches = filter(traverse(topology.scene, identity)) do node
        symbol(node) == :Axis || return false
        get(node_attributes(node), :BearerAxisID, nothing) == parent_axis_id
    end
    @test length(branches) == 4
    @test count(node -> node[:LateralProductionIndex] == 1, branches) == 2
    @test count(node -> node[:LateralProductionIndex] == 2, branches) == 2
    second_event_axis_ids = Set(vcat(parent_trace[2].delayed_branch_axis_ids,
        parent_trace[2].immediate_branch_axis_ids))
    second_event_branches = sort!(filter(branches) do axis
        node_id(axis) in second_event_axis_ids
    end; by=node_id)
    @test getindex.(second_event_branches, :LateralProductionIndex) == [1, 1, 2]
    @test getindex.(second_event_branches, :BranchingType) == [
        "delayed_type_1",
        "delayed_type_1",
        "immediate",
    ]
    @test getindex.(second_event_branches, :BirthTime) == [1.0, 1.0, 0.5]
    simple_immediate_axes = filter(node -> node[:Nature] == 2, branches)
    @test length(simple_immediate_axes) == 2
    @test all(axis -> !AMAPSim._axis_allows_lateral_branching(axis), simple_immediate_axes)
    simple_child_counts = map(simple_immediate_axes) do axis
        count(traverse(topology.scene, identity)) do node
            symbol(node) == :Axis || return false
            get(node_attributes(node), :BearerAxisID, nothing) == node_id(axis)
        end
    end
    @test simple_child_counts == [0, 0]

    bearer_phytomers = unique(parent.(branches))
    @test length(bearer_phytomers) == 2
    @test all(phytomer -> symbol(phytomer) == :Phytomer, bearer_phytomers)
    for phytomer in bearer_phytomers
        phytomer_axes = filter(
            child -> symbol(child) == :Axis,
            children(phytomer),
        )
        @test sort(getindex.(phytomer_axes, :LateralProductionIndex)) == [1, 2]
        @test all(
            axis -> axis[:BearerPhytomerID] == node_id(phytomer),
            phytomer_axes,
        )
    end
end

@testitem "Delayed semi-Markov residence spans a completed growth-unit scan" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        preformed_count=2.0,
        maximum_growth_units=1.0,
        topology_counting_unit=0.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_initial_probability=0.0,
        delayed_initial_state_0_probability=0.0,
        delayed_initial_state_1_probability=1.0,
        delayed_state_1_to_0_probability=1.0,
        delayed_state_1_minimum_residence=1.0,
        delayed_branching_model=1,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters=parameters,
        seed=83,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    parent_bud_id = UInt64(node_id(topology.bud))
    parent_trace = filter(
        event -> event.bud_id == parent_bud_id,
        plant.status.event_trace,
    )
    @test getfield.(parent_trace, :delayed_branch_count) == [0, 2]
    parent_state = plant.status.bud_states[parent_bud_id]
    @test only(parent_state.delayed_markov_states) == DelayedType1
    @test length(plant.status.bud_states) == 3
    @test length(plant.status.event_queue) == 3
    @test count(
        event -> event.process == :initial_dormancy,
        values(plant.status.event_queue.events),
    ) == 2
    @test count(
        event -> event.process == :total_pruning,
        values(plant.status.event_queue.events),
    ) == 1

    nodes = traverse(topology.scene, identity)
    delayed_axes = filter(nodes) do node
        symbol(node) == :Axis || return false
        get(node_attributes(node), :BranchingType, nothing) == "delayed_type_1"
    end
    @test length(delayed_axes) == 2
    @test sort(getindex.(delayed_axes, :BearerAxisInternodeIndex)) == [1, 2]
    @test all(axis -> symbol(parent(axis)) == :Phytomer, delayed_axes)
    @test all(
        axis -> axis[:BearerPhytomerID] == node_id(parent(axis)),
        delayed_axes,
    )
end

@testitem "Delayed semi-Markov scans zero-occurrence sites outside the emission window" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    function run_case(production_start)
        parameters = BotanicalArchitectureFixtures.parameters(
            preformed_count=2.0,
            maximum_growth_units=1.0,
            topology_counting_unit=0.0,
            lateral_nature=0.0,
            axillary_count=1.0,
            axillary_probability=0.0,
            production_start=production_start,
            branching_direction=1.0,
            immediate_initial_probability=0.0,
            delayed_initial_state_0_probability=0.0,
            delayed_initial_state_1_probability=1.0,
            delayed_state_1_to_0_probability=1.0,
            delayed_state_1_minimum_residence=0.0,
            delayed_branching_model=1,
            maximum_branching_order=1.0,
        )
        topology = build_initial_topology(parameters)
        model = build_model(
            topology;
            development_increment=1.0,
            parameters,
            seed=84,
        )
        plant = only(model_objects(model; scale=:Plant))

        run!(model; outputs=:none)

        parent_bud_id = UInt64(node_id(topology.bud))
        parent_state = plant.status.bud_states[parent_bud_id]
        phytomers = filter(traverse(topology.scene, identity)) do node
            symbol(node) == :Phytomer
        end
        return (;
            parent_state,
            plant,
            phytomers,
            next_draw=rand(copy(plant.status.rng)),
        )
    end

    inside_window = run_case(1.0)
    outside_window = run_case(99.0)
    for result in (inside_window, outside_window)
        @test only(result.parent_state.delayed_markov_states) == DelayedUnbranched
        @test only(result.parent_state.legacy_branching_states) ==
              AMAPSim.BranchingSiteUnbranched
        @test getfield.(result.plant.status.event_trace, :delayed_branch_count) ==
              [0, 0]
        @test length(result.phytomers) == 2
        @test all(result.phytomers) do phytomer
            result.plant.status.branching_site_states[UInt64(node_id(phytomer))] == [
                AMAPSim.BranchingSiteImmediateUnbranched,
            ]
        end
    end
    @test inside_window.next_draw == outside_window.next_draw
end

@testitem "Zero-occurrence Markov scans still reset the shared branching state" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=1.0,
        topology_counting_unit=0.0,
        lateral_nature=0.0,
        axillary_probability=0.0,
        immediate_initial_probability=0.0,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters,
        seed=85,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    parent_state = plant.status.bud_states[UInt64(node_id(topology.bud))]
    @test only(parent_state.immediate_markov_states) === false
    @test only(parent_state.legacy_branching_states) ==
          AMAPSim.BranchingSiteUndefined
    phytomer = only(node for node in traverse(topology.axis, identity) if
        symbol(node) == :Phytomer)
    @test only(plant.status.branching_site_states[UInt64(node_id(phytomer))]) ==
          AMAPSim.BranchingSiteImmediateUnbranched
    @test only(plant.status.event_trace).delayed_branch_count == 0
end

@testitem "Traumatic semi-Markov zero occurrence skips child initialization RNG" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    function run_case(production_start)
        parameters = BotanicalArchitectureFixtures.parameters(
            maximum_test_count=1.0,
            preformed_count=1.0,
            maximum_growth_units=1.0,
            survival_probability=0.0,
            lateral_nature=0.0,
            axillary_count=1.0,
            axillary_probability=0.0,
            production_start=production_start,
            branching_direction=1.0,
            immediate_initial_probability=0.0,
            bearing_axis_death_influence="0 2 1 0 2 1",
            delayed_branching_model=1,
            delayed_initial_state_0_probability=1.0,
            delayed_initial_state_1_probability=0.0,
            maximum_branching_order=1.0,
        )
        topology = build_initial_topology(parameters)
        model = build_model(
            topology;
            development_increment=1.0,
            parameters,
            seed=115,
        )
        plant = only(model_objects(model; scale=:Plant))
        run!(model; outputs=:none)
        trace = only(filter(
            event -> event.bud_id == UInt64(node_id(topology.bud)),
            plant.status.event_trace,
        ))
        return (;
            trace,
            next_draw=rand(copy(plant.status.rng)),
        )
    end

    inside_window = run_case(1.0)
    outside_window = run_case(99.0)
    for result in (inside_window, outside_window)
        @test result.trace.bud_died === true
        @test result.trace.traumatic_branch_count == 0
        @test result.trace.delayed_branch_count == 0
    end
    @test inside_window.next_draw == outside_window.next_draw
end

@testitem "Cycle-delayed branches materialize at an internal cycle boundary" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        initial_polycyclism_probability=0.0,
        maximum_test_count=4.0,
        second_cycle_preformed_count=2.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        branching_direction=1.0,
        immediate_initial_probability=0.0,
        immediate_unbranched_state_probability=1.0,
        cycle_delayed_initial_probability=1.0,
        cycle_delayed_branched_state_probability=0.0,
        cycle_delayed_minimum_jump=-4.0,
        cycle_delayed_initial_rhythm=0.5,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=0.5,
        parameters,
        seed=89,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    parent_bud_id = UInt64(node_id(topology.bud))
    parent_trace = filter(
        event -> event.bud_id == parent_bud_id,
        plant.status.event_trace,
    )
    @test getfield.(parent_trace, :cycle_ended) == [false, true]
    @test getfield.(parent_trace, :growth_unit_ended) == [false, false]
    @test getfield.(parent_trace, :cycle_delayed_branch_count) == [0, 1]
    @test isempty(parent_trace[1].cycle_delayed_branch_axis_ids)
    @test length(parent_trace[2].cycle_delayed_branch_bud_ids) == 1
    @test plant.status.processed_events == 2
    @test length(plant.status.bud_states) == 2
    @test length(plant.status.event_queue) == 2
    cycle_delayed_bud_id = UInt64(only(parent_trace[2].cycle_delayed_branch_bud_ids))
    @test plant.status.bud_states[cycle_delayed_bud_id].immediate_branching_order == 1

    nodes = traverse(topology.scene, identity)
    branch_axis = only(filter(nodes) do node
        symbol(node) == :Axis || return false
        get(node_attributes(node), :BranchingType, nothing) == "cycle_delayed"
    end)
    @test branch_axis[:InitialPhysiologicalAge] == 4.0
    @test get(node_attributes(branch_axis), :PhysiologicalAge, nothing) === nothing
    @test branch_axis[:ReiterationOrder] == 0
    @test branch_axis[:BearerAxisInternodeIndex] == 2
    @test branch_axis[:WhorlSlot] == 1
    @test branch_axis[:WhorlSize] == 1
    bearer_phytomer = parent(branch_axis)
    @test symbol(bearer_phytomer) == :Phytomer
    @test bearer_phytomer[:BranchingState] == "cycle_delayed"
    @test branch_axis[:BearerPhytomerID] == node_id(bearer_phytomer)
    @test branch_axis[:BearerAxisID] == node_id(topology.axis)
    @test branch_axis[:BearerAxisPhytomerIndex] ==
          bearer_phytomer[:AxisPhytomerIndex]
    @test branch_axis[:BearerAxisInternodeIndex] ==
          bearer_phytomer[:AxisInternodeIndex]
    bearer_internode = only(
        child for child in children(bearer_phytomer) if symbol(child) == :Internode
    )
    @test branch_axis[:BearerInternodeID] == node_id(bearer_internode)
    events = sort!(collect(values(plant.status.event_queue.events)); by=event_priority)
    @test getfield.(events, :time) == [0.75, 1.0]
    @test getfield.(events, :legacy_priority) == [10, 21]
end

@testitem "Cycle-delayed semi-Markov flag preserves the inactive source path" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        initial_polycyclism_probability=0.0,
        maximum_test_count=4.0,
        second_cycle_preformed_count=2.0,
        lateral_nature=0.0,
        axillary_probability=1.0,
        immediate_initial_probability=0.0,
        immediate_unbranched_state_probability=1.0,
        cycle_delayed_branching_model=1,
        cycle_delayed_initial_probability=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=0.5,
        parameters,
        seed=97,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    parent_bud_id = UInt64(node_id(topology.bud))
    parent_trace = filter(
        event -> event.bud_id == parent_bud_id,
        plant.status.event_trace,
    )
    @test getfield.(parent_trace, :cycle_delayed_branch_count) == [0, 0]
    @test length(plant.status.bud_states) == 1
    @test length(plant.status.event_queue) == 1
    @test !any(traverse(topology.scene, identity)) do node
        symbol(node) == :Axis || return false
        get(node_attributes(node), :BranchingType, nothing) == "cycle_delayed"
    end
end

@testitem "Immediate branching on a lethal site precedes traumatic branching" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=1.0,
        survival_probability=0.0,
        lateral_nature=0.0,
        axillary_probability=1.0,
        immediate_initial_probability=1.0,
        bearing_axis_death_influence=1.0,
        traumatic_initial_probability=1.0,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters,
        seed=110,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    parent_bud_id = UInt64(node_id(topology.bud))
    trace = only(filter(
        event -> event.bud_id == parent_bud_id,
        plant.status.event_trace,
    ))
    @test trace.bud_died === true
    @test trace.immediate_branch_count == 1
    @test trace.traumatic_branch_count == 0
    @test trace.delayed_branch_count == 0
    @test length(trace.immediate_branch_axis_ids) == 1
    @test isempty(trace.traumatic_branch_axis_ids)

    branch_axis = only(filter(traverse(topology.scene, identity)) do node
        symbol(node) == :Axis || return false
        get(node_attributes(node), :BranchingType, nothing) == "immediate"
    end)
    bearer_phytomer = parent(branch_axis)
    @test bearer_phytomer[:BranchingState] == "immediate"
    child_bud_id = UInt64(only(trace.immediate_branch_bud_ids))
    @test plant.status.bud_states[child_bud_id].immediate_branching_order == 1
end

@testitem "An immediate Markov decision occupies a site without an axillary slot" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=1.0,
        survival_probability=0.0,
        lateral_nature=0.0,
        axillary_count=0.0,
        axillary_probability=1.0,
        immediate_initial_probability=1.0,
        bearing_axis_death_influence=1.0,
        traumatic_initial_probability=1.0,
        delayed_initial_state_0_probability=0.0,
        delayed_initial_state_1_probability=1.0,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters,
        seed=111,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    trace = only(plant.status.event_trace)
    @test trace.bud_died === true
    @test trace.immediate_branch_count == 0
    @test trace.traumatic_branch_count == 0
    @test trace.delayed_branch_count == 0
    phytomer = only(node for node in traverse(topology.scene, identity) if
        symbol(node) == :Phytomer)
    @test phytomer[:BranchingState] == "immediate"
    @test plant.status.branching_site_states[UInt64(node_id(phytomer))] == [
        AMAPSim.BranchingSiteImmediate,
    ]
    @test !any(traverse(topology.scene, identity)) do node
        symbol(node) == :Axis && node !== topology.axis
    end
end

@testitem "Traumatic Markov branches use the theoretical growth-unit end" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        survival_probability=0.0,
        lateral_nature=0.0,
        axillary_probability=1.0,
        immediate_initial_probability=0.0,
        bearing_axis_death_influence="0 2 1 0 2 1",
        traumatic_initial_probability=1.0,
        traumatic_minimum_jump=-4.0,
        traumatic_initial_rhythm=0.5,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=0.5,
        parameters,
        seed=109,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    parent_bud_id = UInt64(node_id(topology.bud))
    trace = only(filter(
        event -> event.bud_id == parent_bud_id,
        plant.status.event_trace,
    ))
    @test trace.bud_died === true
    @test trace.traumatic_branch_count == 1
    @test length(trace.traumatic_branch_axis_ids) == 1
    @test length(trace.traumatic_branch_bud_ids) == 1
    @test trace.delayed_branch_count == 0
    @test plant.status.processed_events == 1
    @test length(plant.status.bud_states) == 2
    @test length(plant.status.event_queue) == 2
    @test plant.status.bud_states[parent_bud_id].ended === true
    traumatic_bud_id = UInt64(only(trace.traumatic_branch_bud_ids))
    @test plant.status.bud_states[traumatic_bud_id].immediate_branching_order == 0

    nodes = traverse(topology.scene, identity)
    branch_axis = only(filter(nodes) do node
        symbol(node) == :Axis || return false
        get(node_attributes(node), :BranchingType, nothing) == "traumatic"
    end)
    @test branch_axis[:InitialPhysiologicalAge] == 4.0
    @test get(node_attributes(branch_axis), :PhysiologicalAge, nothing) === nothing
    @test branch_axis[:ReiterationOrder] == 0
    @test branch_axis[:BirthTime] == 1.0
    @test branch_axis[:BearerAxisInternodeIndex] == 1
    bearer_phytomer = parent(branch_axis)
    @test symbol(bearer_phytomer) == :Phytomer
    @test bearer_phytomer[:BranchingState] == "traumatic"
    @test branch_axis[:BearerPhytomerID] == node_id(bearer_phytomer)
    @test branch_axis[:BearerAxisID] == node_id(topology.axis)
    @test branch_axis[:BearerAxisPhytomerIndex] ==
          bearer_phytomer[:AxisPhytomerIndex]
    bearer_internode = only(
        child for child in children(bearer_phytomer) if symbol(child) == :Internode
    )
    @test branch_axis[:BearerInternodeID] == node_id(bearer_internode)
    child_bud = only(node for node in nodes if
        symbol(node) == :Bud && node_id(node) != Int(parent_bud_id))
    @test child_bud[:BirthTime] == 1.0
    child_event = only(filter(
        event -> event.process == :initial_dormancy,
        collect(values(plant.status.event_queue.events)),
    ))
    @test child_event.bud_id == UInt64(node_id(child_bud))
    @test child_event.time == 2.0
    @test child_event.legacy_priority == 21
end

@testitem "Traumatic semi-Markov branches preserve the source death scan" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        survival_probability=0.0,
        lateral_nature=0.0,
        axillary_probability=1.0,
        immediate_initial_probability=0.0,
        bearing_axis_death_influence=1.0,
        delayed_branching_model=1,
        traumatic_initial_probability=0.0,
        traumatic_minimum_jump=-4.0,
        traumatic_initial_rhythm=0.5,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=0.5,
        parameters,
        seed=113,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    parent_bud_id = UInt64(node_id(topology.bud))
    trace = only(filter(
        event -> event.bud_id == parent_bud_id,
        plant.status.event_trace,
    ))
    @test trace.bud_died === true
    @test trace.traumatic_branch_count == 1
    @test trace.delayed_branch_count == 0
    @test length(plant.status.bud_states) == 2
    @test length(plant.status.event_queue) == 2

    nodes = traverse(topology.scene, identity)
    branch_axis = only(filter(nodes) do node
        symbol(node) == :Axis || return false
        get(node_attributes(node), :BranchingType, nothing) == "traumatic"
    end)
    @test branch_axis[:BirthTime] == 1.0
    @test branch_axis[:InitialPhysiologicalAge] == 4.0
    @test get(node_attributes(branch_axis), :PhysiologicalAge, nothing) === nothing
    @test branch_axis[:ReiterationOrder] == 0
    bearer_phytomer = parent(branch_axis)
    @test symbol(bearer_phytomer) == :Phytomer
    @test bearer_phytomer[:BranchingState] == "delayed_unbranched"
    @test branch_axis[:BearerPhytomerID] == node_id(bearer_phytomer)
    @test branch_axis[:BearerAxisID] == node_id(topology.axis)
    @test branch_axis[:BearerAxisPhytomerIndex] ==
          bearer_phytomer[:AxisPhytomerIndex]
    bearer_internode = only(
        child for child in children(bearer_phytomer) if symbol(child) == :Internode
    )
    @test branch_axis[:BearerInternodeID] == node_id(bearer_internode)
    child_event = only(filter(
        event -> event.process == :initial_dormancy,
        collect(values(plant.status.event_queue.events)),
    ))
    @test child_event.time == 2.0
    @test child_event.legacy_priority == 21
end

@testitem "Apical mortality ends the current axis without rescheduling" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(survival_probability=0.0)
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=2.0,
        parameters=parameters,
        seed=23,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    @test plant.status.processed_events == 1
    @test length(plant.status.event_queue) == 1
    @test peek_event(plant.status.event_queue).process == :total_pruning
    @test peek_event(plant.status.event_queue).time == 9999.5
    trace = only(plant.status.event_trace)
    @test trace.mortality_position == 0
    @test trace.survived === false
    @test trace.bud_died === true
    @test trace.growth_unit_ended === true
    @test trace.axis_ended === false
    state = only(values(plant.status.bud_states))
    @test state.ended === true
    @test state.pruning_reference_age == 0.0
    @test state.test_count_on_axis == 1
    @test state.internode_count_on_axis == 1
    @test topology.axis[:State] == "dead"
    @test topology.bud[:State] == "dead"
    nodes = traverse(topology.scene, identity)
    @test count(node -> symbol(node) == :GrowthUnit, nodes) == 2
    @test count(node -> symbol(node) == :Phytomer, nodes) == 1
    @test count(node -> symbol(node) == :TestSite, nodes) == 0
    @test count(node -> symbol(node) == :Internode, nodes) == 2
    @test trace.phytomer_id !== nothing
end

@testitem "Cycle-end mortality records unrealized tests without phytomers" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        preformed_elongation_probability=0.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=0.5,
        parameters=parameters,
        seed=29,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    trace = only(plant.status.event_trace)
    @test trace.cycle_ended === true
    @test trace.growth_unit_ended === true
    @test trace.cycle_tail_test_count == 1
    @test trace.cycle_tail_survival_test_count == 1
    @test trace.survived === true
    @test trace.mortality_death_position === nothing
    @test trace.phytomer_id === nothing
    @test trace.organ_id === nothing
    nodes = traverse(topology.scene, identity)
    @test count(node -> symbol(node) == :Phytomer, nodes) == 0
    @test count(node -> symbol(node) == :TestSite, nodes) == 0
    @test count(node -> symbol(node) == :Internode, nodes) == 1
    @test parent(topology.bud) === topology.zone
    @test topology.zone[:DevelopmentSiteCount] == 0
    @test topology.zone[:PhytomerCount] == 0
    @test topology.axis[:DevelopmentSiteCount] == 2
    @test topology.axis[:PhytomerCount] == 0
    active_zone_id = first(plant.status.development_sites).zone_id
    active_zone = only(node for node in nodes if UInt64(node_id(node)) == active_zone_id)
    @test active_zone[:DevelopmentSiteCount] == 2
    @test active_zone[:PhytomerCount] == 0
    state = only(values(plant.status.bud_states))
    @test state.test_count_on_axis == 2
    @test state.internode_count_on_axis == 0
end

@testitem "A bud may die in the cycle-end mortality tail" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    survival_surface = "0 1 1 0 0 2 1 1 2 0"
    parameters = BotanicalArchitectureFixtures.parameters(
        preformed_elongation_probability=0.0,
        survival_probability=survival_surface,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=2.0,
        parameters=parameters,
        seed=31,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    @test plant.status.processed_events == 1
    @test length(plant.status.event_queue) == 1
    @test peek_event(plant.status.event_queue).process == :total_pruning
    @test peek_event(plant.status.event_queue).time == 9999.5
    trace = only(plant.status.event_trace)
    @test trace.mortality_position == 0
    @test trace.mortality_death_position == 1
    @test trace.cycle_tail_test_count == 1
    @test trace.cycle_tail_survival_test_count == 1
    @test trace.bud_died === true
    @test topology.axis[:State] == "dead"
    @test topology.bud[:State] == "dead"
    @test trace.phytomer_id === nothing
    @test trace.organ_id === nothing
    @test parent(topology.bud) === topology.zone
    nodes = traverse(topology.scene, identity)
    @test count(node -> symbol(node) == :Phytomer, nodes) == 0
    @test count(node -> symbol(node) == :TestSite, nodes) == 0
    @test count(node -> symbol(node) == :Internode, nodes) == 1
end

@testitem "Neoformed apical events create the second cycle zone" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(two_zone=1.0)
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters=parameters,
        seed=7,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    @test plant.status.processed_events == 2
    @test getfield.(plant.status.event_trace, :zone_kind) ==
          [:neoformed, :neoformed]
    @test getfield.(plant.status.event_trace, :realized) == [true, true]
    @test getfield.(plant.status.event_trace, :cycle_ended) == [false, true]
    nodes = traverse(topology.scene, identity)
    zones = filter(node -> symbol(node) == :Zone, nodes)
    @test count(node -> node[:ZoneKind] == "neoformed", zones) == 1
    @test all(zone -> zone[:DevelopmentSiteCount] isa Integer, zones)
    @test all(zone -> zone[:PhytomerCount] isa Integer, zones)
    @test only(summary_table(topology)).phytomer_count == 2
    @test count(node -> symbol(node) == :Phytomer, nodes) == 2
    @test count(node -> symbol(node) == :TestSite, nodes) == 0
    @test count(node -> symbol(node) == :Internode, nodes) == 3
    bud = only(node for node in nodes if symbol(node) == :Bud)
    @test parent(parent(bud))[:ZoneKind] == "neoformed"
end

@testitem "Neoformed entry may end without a phytomer" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        two_zone=1.0,
        neoformed_lag=0.0,
    )
    topology = build_initial_topology(parameters)
    original_bud_parent = parent(topology.bud)
    model = build_model(
        topology;
        development_increment=0.5,
        parameters=parameters,
        seed=7,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    @test plant.status.processed_events == 1
    @test length(plant.status.event_trace) == 1
    trace = only(plant.status.event_trace)
    @test trace.zone_kind == :neoformed
    @test trace.phytomer_id === nothing
    @test trace.organ_id === nothing
    @test trace.cycle_ended === true
    @test trace.growth_unit_ended === true
    @test parent(topology.bud) === original_bud_parent
    nodes = traverse(topology.scene, identity)
    @test count(node -> symbol(node) == :GrowthUnit, nodes) == 2
    @test count(node -> symbol(node) == :Zone, nodes) == 2
    @test count(node -> symbol(node) == :Phytomer, nodes) == 0
    @test count(node -> symbol(node) == :TestSite, nodes) == 0
    # An empty entry still occupies the first dispatch at 0.5: GU end 1.0,
    # then the next test interval 0.5, independently of created test sites.
    @test peek_event(plant.status.event_queue).time == 1.5
end

@testitem "Coordinated botanical growth keeps plant state private" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters()
    first = build_initial_topology(parameters; plant_index=1)
    second = add_initial_plant!(
        first.scene,
        parameters;
        plant_index=2,
        position=(1.0, 0.0, 0.0),
    )
    model = build_model(
        [first, second];
        development_increment=0.5,
        parameters=parameters,
        seed=100,
        coordinate_plants=true,
    )
    plants = model_objects(model; scale=:Plant)
    by_index = Dict(index(source_node(model, plant)) => plant for plant in plants)

    run!(model; outputs=:none)

    scene_status = only(model_objects(model; scale=:Scene)).status
    @test scene_status.coordinated_events == 2
    @test getfield.(scene_status.coordination_trace, :plant_id) ==
          [node_id(first.plant), node_id(second.plant)]
    @test by_index[1].status.random_seed == UInt64(100)
    @test by_index[2].status.random_seed == UInt64(101)
    @test by_index[1].status.rng !== by_index[2].status.rng
    @test by_index[1].status.event_queue !== by_index[2].status.event_queue
    @test by_index[1].status.bud_states !== by_index[2].status.bud_states
    @test length(by_index[1].status.event_trace) == 1
    @test length(by_index[2].status.event_trace) == 1
    @test all(plant.status.development_time == 0.5 for plant in plants)
    @test count(node -> symbol(node) == :Internode, traverse(first.scene, identity)) == 4
end

@testitem "Event tables retain deterministic multi-plant identity" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine
    using Tables

    parameters = BotanicalArchitectureFixtures.parameters()
    first = build_initial_topology(parameters; plant_index=1)
    second = add_initial_plant!(first.scene, parameters; plant_index=2)
    model = build_model(
        [first, second];
        development_increment=0.5,
        parameters=parameters,
        seed=70,
        coordinate_plants=true,
    )

    run!(model; outputs=:none)
    rows = event_table(model)

    @test Tables.istable(rows)
    @test length(rows) == 2
    @test getfield.(rows, :plant_id) == [node_id(first.plant), node_id(second.plant)]
    @test getfield.(rows, :plant_index) == [1, 2]
    @test getfield.(rows, :event_index) == [1, 1]
    @test getfield.(rows, :time) == [0.5, 0.5]
    @test all(row -> row.immediate_branch_count == 0, rows)
    @test :mortality_position in propertynames(Base.first(rows))
end

@testitem "Apical growth ends at the configured growth-unit limit" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(maximum_growth_units=1.0)
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=2.0,
        parameters=parameters,
        seed=3,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    @test plant.status.processed_events == 2
    @test length(plant.status.event_queue) == 1
    @test peek_event(plant.status.event_queue).process == :total_pruning
    @test peek_event(plant.status.event_queue).time == 10000.0
    state = only(values(plant.status.bud_states))
    @test state.ended === true
    @test state.growth_unit_index == 1
    @test last(plant.status.event_trace).axis_ended === true
    @test topology.axis[:State] == "ended"
    @test topology.bud[:State] == "ended"
end

@testitem "Total pruning removes an ended axis and cancels descendant events" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=1.0,
        pruning_lag_after_axis_end=0.0,
        progressive_pruning_coefficient=0.0,
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=2.0,
        parameters,
        seed=703,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    @test plant.status.processed_events == 2
    @test isempty(plant.status.event_queue)
    @test isempty(plant.status.bud_states)
    @test isempty(model_objects(model; scale=:Axis))
    nodes = traverse(topology.scene, identity)
    @test count(node -> symbol(node) == :Axis, nodes) == 0
    @test count(node -> symbol(node) == :Bud, nodes) == 0

    apical, pruning = plant.status.event_trace
    @test apical.axis_ended === true
    @test apical.immediate_branch_count == 1
    @test apical.pruning_process == :total_pruning
    @test apical.pruning_time == 1.0000020265579224
    @test pruning.pruning_event == :total_pruning
    @test pruning.pruning_action == :total_axis_pruning
    @test pruning.pruned_axis_id == node_id(topology.axis)
    @test pruning.pruning_cancelled_event_count == 1
    @test length(pruning.removed_axis_ids) == 2
    @test length(pruning.removed_bud_ids) == 2
    @test pruning.next_pruning_time === nothing
    rows = event_table(model)
    @test length(rows) == 2
    @test ismissing(rows[1].pruning_action)
    @test rows[2].pruning_action == :total_axis_pruning
end

@testitem "Progressive pruning removes terminal growth units before the axis" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=2.0,
        pruning_lag_after_axis_end=10.0,
        progressive_pruning_coefficient=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=5.0,
        parameters,
        seed=709,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    @test plant.status.processed_events == 5
    @test isempty(plant.status.event_queue)
    @test isempty(plant.status.bud_states)
    @test isempty(model_objects(model; scale=:Axis))
    pruning_trace = filter(
        row -> hasproperty(row, :pruning_action),
        plant.status.event_trace,
    )
    @test getfield.(pruning_trace, :time) == [3.0, 4.0, 5.0]
    @test getfield.(pruning_trace, :pruning_action) == [
        :remove_terminal_growth_unit,
        :remove_terminal_growth_unit,
        :total_axis_pruning,
    ]
    @test all(
        !isnothing(row.pruned_growth_unit_id) for row in pruning_trace[1:2]
    )
    @test pruning_trace[1].pruned_growth_unit_id !=
          pruning_trace[2].pruned_growth_unit_id
    @test pruning_trace[1].next_pruning_time == 4.0
    @test pruning_trace[2].next_pruning_time == 5.0
    @test pruning_trace[3].pruned_axis_id == node_id(topology.axis)
end

@testitem "Progressive pruning refreshes surviving canonical axis counts" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=2.0,
        pruning_lag_after_axis_end=10.0,
        progressive_pruning_coefficient=1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=3.0,
        parameters,
        seed=709,
    )
    plant = only(model_objects(model; scale=:Plant))

    run!(model; outputs=:none)

    @test plant.status.processed_events == 3
    @test length(model_objects(model; scale=:Axis)) == 1
    growth_units = filter(traverse(topology.axis, identity)) do node
        symbol(node) == :GrowthUnit
    end
    phytomers = filter(traverse(topology.axis, identity)) do node
        symbol(node) == :Phytomer
    end
    zones = filter(traverse(topology.axis, identity)) do node
        symbol(node) == :Zone
    end
    # The runtime scaffold retains its empty initial growth unit. The first
    # progressive step removes the terminal developed unit, leaving that
    # scaffold scope plus the first developed growth unit.
    @test length(growth_units) == 2
    @test length(phytomers) == 1
    pruning_trace = filter(
        row -> hasproperty(row, :pruning_action),
        plant.status.event_trace,
    )
    @test length(pruning_trace) == 1
    @test only(pruning_trace).pruning_action == :remove_terminal_growth_unit
    @test topology.axis[:PhytomerCount] == length(phytomers)
    @test topology.axis[:DevelopmentSiteCount] ==
          sum(zone[:DevelopmentSiteCount] for zone in zones)

    build_geometry!(topology; parameters)
    mktempdir() do directory
        path = joinpath(directory, "progressively-pruned.mtg")
        @test write_plant(path, topology) == abspath(path)
    end
end

@testitem "Invalid preformation is rejected before graph mutation" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using Random: rand
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters(
        preformed_count=0.0,
        preformed_shift=-1.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters=parameters,
        seed=7,
    )
    plant = only(model_objects(model; scale=:Plant))
    before_signature = topology_signature(topology.scene)
    before_event = peek_event(plant.status.event_queue)
    next_random = rand(copy(plant.status.rng))

    @test_throws DomainError run!(model; outputs=:none)
    @test topology_signature(topology.scene) == before_signature
    @test peek_event(plant.status.event_queue).id == before_event.id
    @test isempty(plant.status.event_trace)
    @test plant.status.processed_events == 0
    @test plant.status.development_time == 0.0
    @test rand(copy(plant.status.rng)) == next_random
end

@testitem "Product declarations respect the plants in the scene" setup=[BotanicalArchitectureFixtures] begin
    using PlantSimEngine

    parameters = BotanicalArchitectureFixtures.parameters()
    topology = build_initial_topology(parameters)
    @test_throws ArgumentError build_model(topology; development_increment=1.0, parameters=Dict(1 => :invalid))
    model = build_model(topology; development_increment=1.0, parameters=Dict(1 => parameters, 2 => :unused))
    @test only(model_objects(model; scale=:Plant)).status.amapsim_parameters === parameters
end

@testitem "Prepared PSE accepts new MTG nodes and typed product dimensions" setup=[BotanicalArchitectureFixtures] begin
    using PlantSimEngine, MultiScaleTreeGraph

    parameters = BotanicalArchitectureFixtures.parameters()
    for T in (Float32, Float64)
        topology = build_initial_topology(parameters)
        model = build_model(topology; development_increment=one(T), parameters, time_type=T)
        run!(model; outputs=:none)
        internodes = filter(o -> hasproperty(o.status, :EmissionTime) &&
            o.status.EmissionTime > 0, collect(model_objects(model; scale=:Internode)))
        @test !isempty(internodes)
        for organ in internodes
            @test organ.status.EmissionTime isa T
            @test organ.status.Length isa Float64
            @test organ.status.OrganIndex == source_node(model, organ)[:OrganIndex]
        end
        units = model_objects(model; scale=:GrowthUnit)
        @test any(o -> source_node(model, o)[:BirthTime] isa T, units)
    end
end

@testitem "Polycyclic branching uses the scope of each bearer" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    for base in (0, 1)
        p = BotanicalArchitectureFixtures.parameters(
            initial_polycyclism_probability=0.0, maximum_test_count=4.0,
            preformed_count=3.0, second_cycle_preformed_count=1.0,
            second_cycle_preformed_elongation_probability=1.0,
            second_cycle_two_zone=0.0,
            topology_counting_base=base, topology_counting_unit=1.0,
            lateral_nature=0.0, axillary_probability=1.0,
            immediate_initial_probability=0.0, cycle_delayed_initial_probability=0.0,
            delayed_initial_state_0_probability=0.0, delayed_initial_state_1_probability=1.0,
            maximum_branching_order=1.0,
        )
        tree = generate_plant(p; stage=1, seed=89, outputs=:none)
        nodes = traverse(tree.topology.scene, identity)
        sites = filter(n -> symbol(n) == :Phytomer && haskey(n, :CycleInternodeIndex) &&
            get(node_attributes(n), :CycleInternodeIndex, nothing) isa Integer, nodes)
        @test length(sites) == 4
        # The active counter is the one-site second cycle. Rank from the tip
        # must also use the original scope when the basal index fits both.
        state = (test_index_within_cycle=1, internode_count_within_cycle=1)
        rank(n, d) = AMAPSim._branching_position_for_phytomer(n, state, p, 0, d)
        @test rank.(sites, 0) == [0,1,2,0]
        @test rank.(sites, 1) == [2,1,0,0]
    end
end
