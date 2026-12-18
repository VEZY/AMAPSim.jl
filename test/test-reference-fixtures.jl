@testmodule CoupledFixtureModel begin
    using AMAPSim.Modeling
    using AMAPSim
    using MultiScaleTreeGraph
    using PlantSimEngine

    PlantSimEngine.@process "amapsim_synthetic_cross_plant_modifier" verbose = false

    struct SyntheticCrossPlantModifier{T<:Real} <:
           AbstractAmapsim_Synthetic_Cross_Plant_ModifierModel
        source_plant_index::Int
        target_plant_index::Int
        injected_time::T
    end

    PlantSimEngine.inputs_(::SyntheticCrossPlantModifier) = NamedTuple()
    PlantSimEngine.outputs_(::SyntheticCrossPlantModifier) = (
        modifier_call_count=0,
        modifier_observations=NamedTuple[],
        injected_event_id=UInt64(0),
        injected_target_plant_id=0,
    )

    function PlantSimEngine.run!(
        modifier::SyntheticCrossPlantModifier,
        status,
        environment,
        constants=nothing,
        context=nothing,
    )
        isnothing(context) && throw(ArgumentError(
            "synthetic cross-plant modifier requires a runtime context",
        ))
        runtime = runtime_model(context)
        plants = Dict(
            index(source_node(runtime, object)) => object for
            object in model_objects(runtime; scale=:Plant)
        )
        source = plants[modifier.source_plant_index]
        target = plants[modifier.target_plant_index]
        if status.injected_event_id == 0 &&
           source.status.processed_events == 1 &&
           target.status.processed_events == 0
            target_bud_id = only(keys(target.status.bud_states))
            injected = schedule_event!(
                target.status.event_queue,
                target_bud_id,
                modifier.injected_time,
                :noop;
                legacy_priority=5,
            )
            status.injected_event_id = injected.value
            status.injected_target_plant_id = node_id(source_node(runtime, target))
        end
        coordinated = last(status.coordination_trace)
        push!(
            status.modifier_observations,
            (
                call_index=status.modifier_call_count + 1,
                coordination_event_index=status.coordinated_events,
                time=coordinated.time,
                plant_id=coordinated.plant_id,
                process=coordinated.process,
                source_processed_events=source.status.processed_events,
                target_processed_events=target.status.processed_events,
                source_internode_count=count(
                    node -> symbol(node) == :Internode,
                    traverse(source_node(runtime, source), identity),
                ),
                target_internode_count=count(
                    node -> symbol(node) == :Internode,
                    traverse(source_node(runtime, target), identity),
                ),
                injected_event_id=Int(status.injected_event_id),
            ),
        )
        status.modifier_call_count += 1
        return nothing
    end
end

@testmodule ReferenceFixtureSupport begin
    using AMAPSim.Modeling
    using AMAPSim
    using MultiScaleTreeGraph
    using PlantSimEngine
    using SHA
    using Test
    using TOML

    const FIXTURE_ROOT = joinpath(pkgdir(AMAPSim), "test", "fixtures")
    const MEASUREMENT_CONTRACT = "developed_internodes_excluding_runtime_scaffold"

    const BASE_EVENT_FIELDS = (
        "plant_id",
        "plant_index",
        "event_index",
        "time",
        "bud_id",
        "growth_unit_index",
        "cycle_index",
        "zone_kind",
        "phytomer_id",
        "growth_unit_test_index",
        "realized",
        "growth_unit_ended",
        "cycle_ended",
        "axis_ended",
        "survived",
        "bud_died",
        "organ_id",
        "immediate_branch_count",
        "delayed_branch_count",
        "cycle_delayed_branch_count",
        "traumatic_branch_count",
    )

    const INDEPENDENCE_EVENT_FIELDS = (
        "time",
        "growth_unit_index",
        "cycle_index",
        "zone_kind",
        "growth_unit_test_index",
        "realized",
        "growth_unit_ended",
        "cycle_ended",
        "axis_ended",
        "survived",
        "bud_died",
        "immediate_branch_count",
        "delayed_branch_count",
        "cycle_delayed_branch_count",
        "traumatic_branch_count",
    )

    file_sha256(path) = bytes2hex(SHA.sha256(read(path)))

    function assert_measurement_contract(expected)
        measurements = expected["measurements"]
        rows = measurements isa AbstractDict ? (measurements,) : measurements
        @test expected["normalization_version"] == 3
        @test all(
            get(measurement, "contract", nothing) == MEASUREMENT_CONTRACT for
            measurement in rows
        )
        return nothing
    end

    # Compare against the immutable, hash-checked synthetic captures. All their
    # realized products are internodes. Verify the redundant fields before
    # projecting the recorded rows onto today's event and summary tables.
    function fixture_tables(path)
        expected = TOML.parsefile(path)
        for event in expected["events"]
            @test pop!(event, "test_site_id") in ("<nothing>", "<missing>")
            event["organ_id"] = pop!(event, "internode_id")
        end
        summaries = haskey(expected, "summary") ? (expected["summary"],) : expected["summaries"]
        for summary in summaries
            @test pop!(summary, "test_site_count") == 0
            @test pop!(summary, "developed_test_site_count") == 0
        end
        return expected
    end

    function normalize_event_value(field::AbstractString, value)
        ismissing(value) && return "<missing>"
        isnothing(value) && return "<nothing>"
        field == "bud_id" && return string(Int(value))
        value isa Symbol && return string(value)
        value isa AbstractVector{<:Integer} && return Int.(value)
        return value
    end

    function normalize_event(row, expected)
        return Dict{String,Any}(
            field => normalize_event_value(
                field,
                getproperty(row, Symbol(field)),
            ) for field in keys(expected)
        )
    end

    function normalize_topology(source)
        return [
            Dict{String,Any}(
                "node_id" => row.node_id,
                "parent_id" => something(row.parent_id, 0),
                "link" => string(row.link),
                "symbol" => string(row.symbol),
                "index" => row.index,
                "scale" => row.scale,
            ) for row in snapshot_table(source)
        ]
    end

    function local_topology_signature(plant)
        nodes = collect(traverse(plant, identity))
        local_ids = Dict(node_id(node) => position for (position, node) in enumerate(nodes))
        return map(nodes) do node
            parent_node = parent(node)
            parent_position = if isnothing(parent_node)
                0
            else
                get(local_ids, node_id(parent_node), 0)
            end
            (
                parent=parent_position,
                link=link(node),
                symbol=symbol(node),
                index=index(node),
                scale=scale(node),
            )
        end
    end

    independence_event(row) =
        Tuple(getproperty(row, Symbol(field)) for field in INDEPENDENCE_EVENT_FIELDS)

    function resolve_within(root, relative)
        relative isa AbstractString || throw(ArgumentError(
            "fixture paths must be strings",
        ))
        isabspath(relative) && throw(ArgumentError(
            "fixture paths must be relative: $relative",
        ))
        resolved_root = realpath(root)
        candidate = realpath(joinpath(resolved_root, relative))
        relative_candidate = relpath(candidate, resolved_root)
        (relative_candidate == ".." || startswith(
            relative_candidate,
            "..$(Base.Filesystem.path_separator)",
        )) && throw(ArgumentError(
            "fixture path escapes its owning directory: $relative",
        ))
        return candidate
    end

    function assert_exact_fixture(case_name; historical_export_scope::Bool=false)
        manifest_path = resolve_within(
            FIXTURE_ROOT,
            joinpath("reference", case_name, "fixture.toml"),
        )
        case_root = dirname(manifest_path)
        fixture = TOML.parsefile(manifest_path)
        parameter_path = resolve_within(case_root, fixture["parameter_file"])
        expected_path = resolve_within(case_root, fixture["expected_file"])
        parameter_hash_before = file_sha256(parameter_path)
        expected_hash_before = file_sha256(expected_path)
        expected = fixture_tables(expected_path)
        assert_measurement_contract(expected)

        @test fixture["case_name"] == case_name
        @test fixture["classification"] == "synthetic"
        @test fixture["biological_interpretation"] ==
              "algorithmic_only_not_calibrated"
        @test fixture["comparison_mode"] ==
              "exact_event_trace_and_topology"
        @test fixture["provenance"]["legacy_capture"] == "not_applicable"
        @test expected["schema_version"] == 1
        @test expected["normalization_version"] ==
              fixture["normalization_version"]

        parameters = read_parameters(parameter_path)
        @test parameters.source.version == fixture["parameter_format_version"]
        @test parameters.source.sha256 == fixture["parameter_sha256"]

        result = generate_plant(
            parameters;
            stage=fixture["stage"],
            seed=fixture["seed"],
        )

        summary = only(summary_table(result))
        actual_summary = Dict(
            field => getproperty(summary, Symbol(field)) for
            field in keys(expected["summary"])
        )
        expected_summary = copy(expected["summary"])
        if historical_export_scope
            case_name in (
                "synthetic_failed_test_stage1",
                "synthetic_cycle_delayed_stage1",
            ) || throw(ArgumentError("no historical export-scope diagnostic for $case_name"))
            # Preserve the frozen bytes and all native/event/topology claims.
            # Only the explicitly identified observation fields differ.
            if case_name == "synthetic_failed_test_stage1"
                # A failed test supplies no realized E or own container.
                for field in (
                    "legacy_mtg_axis_count",
                    "legacy_mtg_developed_growth_unit_count",
                    "legacy_mtg_developed_zone_count",
                    "legacy_mtg_element_count",
                )
                    @test expected_summary[field] == 1
                    expected_summary[field] = 0
                end
            else
                # The frozen topology has realized internodes only in Zones
                # 12 and 22. Zone 21 is the empty second-cycle preformed zone.
                by_id = Dict(row["node_id"] => row for row in expected["topology"])
                realized_zone_ids = Set(
                    by_id[by_id[event["organ_id"]]["parent_id"]]["parent_id"]
                    for event in expected["events"] if event["realized"]
                )
                @test realized_zone_ids == Set([12, 22])
                @test all(id -> by_id[id]["symbol"] == "Zone", realized_zone_ids)
                @test by_id[21]["symbol"] == "Zone"
                @test !any(row -> row["parent_id"] == 21, expected["topology"])
                @test expected_summary["legacy_mtg_developed_zone_count"] == 3
                expected_summary["legacy_mtg_developed_zone_count"] =
                    length(realized_zone_ids)
            end
        end
        @test actual_summary == expected_summary
        @test summary.total_internode_length ≈
              expected["measurements"]["total_internode_length"] atol =
                  expected["measurements"]["absolute_tolerance"] rtol = 0.0

        rows = event_table(result.model)
        @test length(rows) == length(expected["events"])
        @test all(
            all(field -> haskey(expected_event, field), BASE_EVENT_FIELDS) for
            expected_event in expected["events"]
        )
        actual_events = [
            normalize_event(row, expected_event) for
            (row, expected_event) in zip(rows, expected["events"])
        ]
        @test actual_events == expected["events"]

        actual_topology = normalize_topology(result)
        @test actual_topology == expected["topology"]
        @test file_sha256(parameter_path) == parameter_hash_before
        @test file_sha256(expected_path) == expected_hash_before
        return result
    end


    function assert_independent_multi_plant_fixture(case_name)
        manifest_path = resolve_within(
            FIXTURE_ROOT,
            joinpath("reference", case_name, "fixture.toml"),
        )
        case_root = dirname(manifest_path)
        fixture = TOML.parsefile(manifest_path)
        parameter_path = resolve_within(case_root, fixture["parameter_file"])
        expected_path = resolve_within(case_root, fixture["expected_file"])
        parameter_hash_before = file_sha256(parameter_path)
        expected_hash_before = file_sha256(expected_path)
        expected = fixture_tables(expected_path)
        assert_measurement_contract(expected)

        @test fixture["case_name"] == case_name
        @test fixture["classification"] == "synthetic"
        @test fixture["biological_interpretation"] ==
              "algorithmic_only_not_calibrated"
        @test fixture["comparison_mode"] ==
              "exact_independent_multi_plant_trace_and_topology"
        @test fixture["provenance"]["legacy_capture"] == "not_applicable"
        @test fixture["coordinate_plants"] === false
        @test expected["schema_version"] == 1
        @test expected["normalization_version"] == fixture["normalization_version"]
        @test expected["scenario"] == fixture["scenario"]

        parameters = read_parameters(parameter_path)
        @test parameters.source.version == fixture["parameter_format_version"]
        @test parameters.source.sha256 == fixture["parameter_sha256"]
        positions = [Tuple(Float64.(position)) for position in fixture["plant_positions"]]
        @test length(positions) == fixture["plant_count"]

        first = build_initial_topology(
            parameters;
            plant_index=1,
            position=positions[1],
        )
        topologies = [first]
        for plant_index in 2:fixture["plant_count"]
            push!(
                topologies,
                add_initial_plant!(
                    first.scene,
                    parameters;
                    plant_index,
                    position=positions[plant_index],
                ),
            )
        end
        model = build_model(
            topologies;
            development_increment=0.0,
            parameters,
            seed=fixture["seed"],
            coordinate_plants=fixture["coordinate_plants"],
        )
        advance_to!(model, fixture["stage"]; outputs=:none)
        for (topology, position) in zip(topologies, positions)
            topology.plant[:Stage] = fixture["stage"]
            @test (
                topology.plant[:X],
                topology.plant[:Y],
                topology.plant[:Z],
            ) == position
        end

        plants = sort!(
            collect(model_objects(model; scale=:Plant));
            by=object -> index(source_node(model, object)),
        )
        actual_seeds = Int.(getproperty.(getproperty.(plants, :status), :random_seed))
        @test actual_seeds == expected["plant_seeds"]
        @test plants[1].status.rng !== plants[2].status.rng
        @test plants[1].status.event_queue !== plants[2].status.event_queue
        @test plants[1].status.bud_states !== plants[2].status.bud_states

        summaries = summary_table(first.scene)
        @test length(summaries) == fixture["plant_count"]
        actual_summaries = [
            Dict(
                field => getproperty(summary, Symbol(field)) for
                field in keys(expected_summary)
            ) for (summary, expected_summary) in zip(summaries, expected["summaries"])
        ]
        @test actual_summaries == expected["summaries"]
        for (summary, measurement) in zip(summaries, expected["measurements"])
            @test summary.plant_index == measurement["plant_index"]
            @test summary.total_internode_length ≈
                  measurement["total_internode_length"] atol =
                      measurement["absolute_tolerance"] rtol = 0.0
        end

        rows = event_table(model)
        @test length(rows) == length(expected["events"])
        actual_events = [
            normalize_event(row, expected_event) for
            (row, expected_event) in zip(rows, expected["events"])
        ]
        @test actual_events == expected["events"]
        @test normalize_topology(first.scene) == expected["topology"]

        for (plant_index, topology) in enumerate(topologies)
            single = generate_plant(
                parameters;
                stage=fixture["stage"],
                seed=fixture["seed"],
                plant_index,
                position=positions[plant_index],
            )
            multi_events = filter(row -> row.plant_index == plant_index, rows)
            @test independence_event.(multi_events) ==
                  independence_event.(event_table(single))
            summary_fields = filter(
                field -> field ∉ ("plant_id", "plant_index"),
                collect(keys(expected["summaries"][plant_index])),
            )
            multi_summary = summaries[plant_index]
            single_summary = only(summary_table(single))
            @test all(
                field -> getproperty(multi_summary, Symbol(field)) ==
                         getproperty(single_summary, Symbol(field)),
                summary_fields,
            )
            @test local_topology_signature(topology.plant) ==
                  local_topology_signature(single.topology.plant)
        end

        @test file_sha256(parameter_path) == parameter_hash_before
        @test file_sha256(expected_path) == expected_hash_before
        return (; model, topologies, plants)
    end

    function assert_coupled_multi_plant_fixture(case_name, modifier)
        manifest_path = resolve_within(
            FIXTURE_ROOT,
            joinpath("reference", case_name, "fixture.toml"),
        )
        case_root = dirname(manifest_path)
        fixture = TOML.parsefile(manifest_path)
        parameter_path = resolve_within(case_root, fixture["parameter_file"])
        expected_path = resolve_within(case_root, fixture["expected_file"])
        parameter_hash_before = file_sha256(parameter_path)
        expected_hash_before = file_sha256(expected_path)
        expected = fixture_tables(expected_path)
        assert_measurement_contract(expected)

        @test fixture["case_name"] == case_name
        @test fixture["classification"] == "synthetic"
        @test fixture["biological_interpretation"] ==
              "algorithmic_only_not_calibrated"
        @test fixture["comparison_mode"] ==
              "exact_coupled_multi_plant_trace_and_topology"
        @test fixture["provenance"]["legacy_capture"] == "not_applicable"
        @test fixture["coordinate_plants"] === true
        @test fixture["modifier_contract"] == "after_event_hard_call_v1"
        @test modifier.source_plant_index == fixture["modifier_source_plant_index"]
        @test modifier.target_plant_index == fixture["modifier_target_plant_index"]
        @test modifier.injected_time == fixture["modifier_injected_time"]
        @test expected["schema_version"] == 1
        @test expected["normalization_version"] == fixture["normalization_version"]
        @test expected["scenario"] == fixture["scenario"]

        parameters = read_parameters(parameter_path)
        @test parameters.source.version == fixture["parameter_format_version"]
        @test parameters.source.sha256 == fixture["parameter_sha256"]
        positions = [Tuple(Float64.(position)) for position in fixture["plant_positions"]]
        @test length(positions) == fixture["plant_count"]

        first = build_initial_topology(
            parameters;
            plant_index=1,
            position=positions[1],
        )
        topologies = [first]
        for plant_index in 2:fixture["plant_count"]
            push!(
                topologies,
                add_initial_plant!(
                    first.scene,
                    parameters;
                    plant_index,
                    position=positions[plant_index],
                ),
            )
        end
        modifier_spec = ModelSpec(
            modifier;
            name=:synthetic_cross_plant_modifier,
            on=One(scale=:Scene),
        )
        model = build_model(
            topologies;
            development_increment=0.0,
            parameters,
            seed=fixture["seed"],
            applications=modifier_spec,
            coordinate_plants=fixture["coordinate_plants"],
            after_event_calls=(
                modify_scene=One(
                    scale=:Scene,
                    application=:synthetic_cross_plant_modifier,
                ),
            ),
        )
        advance_to!(model, fixture["stage"]; outputs=:none)
        for (topology, position) in zip(topologies, positions)
            topology.plant[:Stage] = fixture["stage"]
            @test (
                topology.plant[:X],
                topology.plant[:Y],
                topology.plant[:Z],
            ) == position
        end

        plants = sort!(
            collect(model_objects(model; scale=:Plant));
            by=object -> index(source_node(model, object)),
        )
        scene_status = only(model_objects(model; scale=:Scene)).status
        @test Int.(getproperty.(getproperty.(plants, :status), :random_seed)) ==
              expected["plant_seeds"]
        @test getproperty.(getproperty.(plants, :status), :processed_events) ==
              expected["processed_event_counts"]
        @test scene_status.after_event_call_count == expected["after_event_call_count"]
        @test scene_status.modifier_call_count == expected["modifier_call_count"]
        @test Int(scene_status.injected_event_id) == expected["injected_event_id"]
        @test scene_status.injected_target_plant_id ==
              expected["injected_target_plant_id"]

        summaries = summary_table(first.scene)
        @test length(summaries) == length(expected["summaries"])
        @test length(summaries) == length(expected["measurements"])
        actual_summaries = [
            Dict(
                field => getproperty(summary, Symbol(field)) for
                field in keys(expected_summary)
            ) for (summary, expected_summary) in zip(summaries, expected["summaries"])
        ]
        @test actual_summaries == expected["summaries"]
        for (summary, measurement) in zip(summaries, expected["measurements"])
            @test summary.plant_index == measurement["plant_index"]
            @test summary.total_internode_length ≈
                  measurement["total_internode_length"] atol =
                      measurement["absolute_tolerance"] rtol = 0.0
        end

        rows = event_table(model)
        @test length(rows) == length(expected["events"])
        @test [
            normalize_event(row, expected_event) for
            (row, expected_event) in zip(rows, expected["events"])
        ] == expected["events"]
        @test length(scene_status.coordination_trace) ==
              length(expected["coordination"])
        @test [
            normalize_event(row, expected_row) for
            (row, expected_row) in
            zip(scene_status.coordination_trace, expected["coordination"])
        ] == expected["coordination"]
        @test length(scene_status.modifier_observations) ==
              length(expected["modifier_observations"])
        @test [
            normalize_event(row, expected_row) for
            (row, expected_row) in
            zip(scene_status.modifier_observations, expected["modifier_observations"])
        ] == expected["modifier_observations"]
        @test normalize_topology(first.scene) == expected["topology"]
        @test file_sha256(parameter_path) == parameter_hash_before
        @test file_sha256(expected_path) == expected_hash_before
        return (; model, topologies, plants, scene_status)
    end
end

@testitem "Reference fixture index pins self-contained immutable bundles" setup=[ReferenceFixtureSupport] begin
    using AMAPSim.Modeling
    using TOML

    index_path = joinpath(ReferenceFixtureSupport.FIXTURE_ROOT, "index.toml")
    index = TOML.parsefile(index_path)

    @test index["schema_version"] == 1
    @test !isempty(index["fixtures"])
    @test length(unique(row["case_name"] for row in index["fixtures"])) ==
          length(index["fixtures"])

    for row in index["fixtures"]
        manifest_path = ReferenceFixtureSupport.resolve_within(
            ReferenceFixtureSupport.FIXTURE_ROOT,
            row["manifest"],
        )
        @test ReferenceFixtureSupport.file_sha256(manifest_path) ==
              row["manifest_sha256"]

        fixture = TOML.parsefile(manifest_path)
        @test fixture["fixture_schema_version"] == 1
        @test fixture["case_name"] == row["case_name"]
        @test fixture["classification"] == row["classification"]
        @test fixture["classification"] in ("synthetic", "private_reference")
        @test fixture["private_reference"] ==
              (fixture["classification"] == "private_reference")

        case_root = dirname(manifest_path)
        parameter_path = ReferenceFixtureSupport.resolve_within(
            case_root,
            fixture["parameter_file"],
        )
        expected_path = ReferenceFixtureSupport.resolve_within(
            case_root,
            fixture["expected_file"],
        )
        @test ReferenceFixtureSupport.file_sha256(parameter_path) ==
              fixture["parameter_sha256"]
        @test ReferenceFixtureSupport.file_sha256(expected_path) ==
              fixture["expected_sha256"]
        @test fixture["normalization_version"] >= 1
        @test !isempty(fixture["comparison_mode"])
    end
end

@testitem "Synthetic unbranched fixture preserves exact trace and topology" setup=[ReferenceFixtureSupport] begin
    using AMAPSim.Modeling
    result = ReferenceFixtureSupport.assert_exact_fixture(
        "synthetic_unbranched_stage1",
    )
    events = event_table(result.model)
    @test length(events) == 2
    @test all(row -> row.immediate_branch_count == 0, events)
    @test all(row -> row.delayed_branch_count == 0, events)
end

@testitem "Synthetic immediate fixture preserves exact whorl trace and topology" setup=[ReferenceFixtureSupport] begin
    using AMAPSim.Modeling
    result = ReferenceFixtureSupport.assert_exact_fixture(
        "synthetic_immediate_stage1",
    )
    event = only(event_table(result.model))
    @test event.immediate_branch_count == 2
    @test event.delayed_branch_count == 0
    @test only(summary_table(result)).axis_count == 3
end

@testitem "Synthetic delayed fixture branches only at growth-unit completion" setup=[ReferenceFixtureSupport] begin
    using AMAPSim.Modeling
    result = ReferenceFixtureSupport.assert_exact_fixture(
        "synthetic_delayed_stage1",
    )
    events = event_table(result.model)
    @test getproperty.(events, :immediate_branch_count) == [0, 0]
    @test getproperty.(events, :delayed_branch_count) == [0, 2]
    @test getproperty.(events, :growth_unit_ended) == [false, true]
end

@testitem "Synthetic cycle-delayed fixture branches at an internal cycle boundary" setup=[ReferenceFixtureSupport] begin
    using AMAPSim.Modeling
    result = ReferenceFixtureSupport.assert_exact_fixture(
        "synthetic_cycle_delayed_stage1",
        historical_export_scope=true,
    )
    events = event_table(result.model)
    @test getproperty.(events, :cycle_ended) == [false, true, true]
    @test getproperty.(events, :growth_unit_ended) == [false, false, true]
    @test getproperty.(events, :cycle_delayed_branch_count) == [0, 1, 0]
    @test all(row -> row.immediate_branch_count == 0, events)
    @test all(row -> row.delayed_branch_count == 0, events)
    @test all(row -> row.traumatic_branch_count == 0, events)
end

@testitem "Historical traumatic input branches with corrected source timing" setup=[ReferenceFixtureSupport] begin
    using AMAPSim.Modeling
    using TOML
    # Preserve the original synthetic expectation bytes as historical
    # diagnostics. Their BirthTime=0 claim predates independent C++ capture;
    # endGu()/previousInstant establishes BirthTime=1 for this input instead.
    # The independent cpp_mechanisms fixtures exercise the source contract.
    fixture_path = ReferenceFixtureSupport.resolve_within(
        ReferenceFixtureSupport.FIXTURE_ROOT,
        joinpath("reference", "synthetic_traumatic_stage1", "fixture.toml"),
    )
    fixture = TOML.parsefile(fixture_path)
    case_root = dirname(fixture_path)
    parameter_path = ReferenceFixtureSupport.resolve_within(case_root, fixture["parameter_file"])
    expected_path = ReferenceFixtureSupport.resolve_within(case_root, fixture["expected_file"])
    @test ReferenceFixtureSupport.file_sha256(parameter_path) == fixture["parameter_sha256"]
    @test ReferenceFixtureSupport.file_sha256(expected_path) == fixture["expected_sha256"]
    result = generate_plant(
        parameter_path; stage=fixture["stage"], seed=fixture["seed"],
    )
    event = only(event_table(result.model))
    summary = only(summary_table(result))
    @test event.survived === false
    @test event.bud_died === true
    @test event.traumatic_branch_count == 1
    @test event.immediate_branch_count == 0
    @test event.delayed_branch_count == 0
    @test event.cycle_delayed_branch_count == 0
    @test summary.dead_axis_count == 1
    @test summary.active_axis_count == 1
end

@testitem "Synthetic dormancy fixture delays and resumes apical growth" setup=[ReferenceFixtureSupport] begin
    using AMAPSim.Modeling
    result = ReferenceFixtureSupport.assert_exact_fixture(
        "synthetic_dormancy_stage3",
    )
    events = event_table(result.model)
    @test getproperty.(events, :time) == [0.5, 2.5, 3.0]
    @test events[1].dormancy_phase == :growth_unit_delay
    @test events[1].dormancy_growth_unit_delay == 2
    @test events[1].next_dormancy_process == :initial_dormancy
    @test all(ismissing(row.dormancy_phase) for row in events[2:3])
    @test getproperty.(events[2:3], :realized) == [true, true]
end

@testitem "Synthetic semi-Markov fixture pins the selected branching model" setup=[ReferenceFixtureSupport] begin
    using AMAPSim.Modeling
    result = ReferenceFixtureSupport.assert_exact_fixture(
        "synthetic_immediate_semimarkov_stage1",
    )
    parameters = result.parameters
    event = only(event_table(result.model))
    @test first(parameters.lateral_productions).branching_models[1] ==
          SemiMarkovModel
    @test event.immediate_branch_count == 2
    @test only(summary_table(result)).axis_count == 3
end

@testitem "Synthetic progressive-pruning fixture removes growth units then the axis" setup=[ReferenceFixtureSupport] begin
    using AMAPSim.Modeling
    result = ReferenceFixtureSupport.assert_exact_fixture(
        "synthetic_progressive_pruning_stage5",
    )
    events = event_table(result.model)
    summary = only(summary_table(result))
    @test getproperty.(events, :time) == [1.0, 2.0, 3.0, 4.0, 5.0]
    @test getproperty.(events[3:5], :pruning_action) == [
        :remove_terminal_growth_unit,
        :remove_terminal_growth_unit,
        :total_axis_pruning,
    ]
    @test getproperty.(events[3:4], :pruned_growth_unit_id) == [15, 10]
    @test events[5].pruned_axis_id == 3
    @test summary.axis_count == 0
    @test summary.bud_count == 0
end

@testitem "Synthetic failed-test fixture keeps a private attempt without a phytomer" setup=[ReferenceFixtureSupport] begin
    using AMAPSim.Modeling
    result = ReferenceFixtureSupport.assert_exact_fixture(
        "synthetic_failed_test_stage1",
        historical_export_scope=true,
    )
    event = only(event_table(result.model))
    summary = only(summary_table(result))
    @test event.realized === false
    @test event.phytomer_id === nothing
    @test event.organ_id === nothing
    @test event.growth_unit_ended === true
    @test summary.phytomer_count == 0
    @test summary.developed_phytomer_count == 0
    @test summary.developed_internode_count == 0
end

@testitem "Synthetic mortality fixture prunes the dead axis at the same time" setup=[ReferenceFixtureSupport] begin
    using AMAPSim.Modeling
    result = ReferenceFixtureSupport.assert_exact_fixture(
        "synthetic_death_total_pruning_stage1",
    )
    death, pruning = event_table(result.model)
    summary = only(summary_table(result))
    @test death.time == pruning.time == 1.0
    @test death.survived === false
    @test death.bud_died === true
    @test death.mortality_death_position == 0
    @test death.pruning_process == :total_pruning
    @test pruning.pruning_action == :total_axis_pruning
    @test pruning.pruned_axis_id == 3
    @test pruning.removed_axis_ids == [3]
    @test summary.axis_count == 0
    @test summary.bud_count == 0
end

@testitem "Synthetic two-plant fixture preserves independent streams and results" setup=[ReferenceFixtureSupport] begin
    using AMAPSim.Modeling
    result = ReferenceFixtureSupport.assert_independent_multi_plant_fixture(
        "synthetic_independent_two_plant_stage1",
    )
    rows = event_table(result.model)
    @test getproperty.(rows, :plant_index) == [1, 1, 2, 2]
    @test getproperty.(rows, :time) == [0.5, 1.0, 0.5, 1.0]
    @test getproperty.(getproperty.(result.plants, :status), :random_seed) ==
          UInt64[719, 720]
end

@testitem "Synthetic coupled two-plant fixture observes and modifies each event" setup=[
    ReferenceFixtureSupport,
    CoupledFixtureModel,
] begin
    using AMAPSim.Modeling
    modifier = CoupledFixtureModel.SyntheticCrossPlantModifier(1, 2, 0.75)
    result = ReferenceFixtureSupport.assert_coupled_multi_plant_fixture(
        "synthetic_coupled_two_plant_stage1",
        modifier,
    )
    trace = result.scene_status.coordination_trace
    @test getproperty.(trace, :time) == [0.5, 0.5, 0.75, 1.0, 1.0]
    @test getproperty.(trace, :process) == [
        :initial_dormancy,
        :initial_dormancy,
        :noop,
        :apical_growth,
        :apical_growth,
    ]
    @test getproperty.(trace, :plant_id) == [2, 10, 10, 2, 10]
    @test result.scene_status.modifier_call_count == 5
end
