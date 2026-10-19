@testitem "Run manifests preserve deterministic model and output provenance" setup=[BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom
    using PlantSimEngine
    using SHA
    using TOML

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=1.0,
        preformed_count=1.0,
        maximum_growth_units=1.0,
    )
    topology = build_initial_topology(parameters; stage=2)
    model = build_model(
        topology;
        development_increment=1.0,
        parameters,
        seed=123,
    )
    run!(model; outputs=:none)

    mktempdir() do directory
        plant_path = write_plant(joinpath(directory, "plant.mtg"), topology)
        manifest = run_manifest(model; outputs=(plant_path,))
        @test manifest == run_manifest(model; outputs=(plant_path,))
        @test manifest["schema_version"] == 1
        @test manifest["generator"] == "AMAPSim.jl"
        @test length(manifest["plants"]) == 1
        plant = only(manifest["plants"])
        @test plant["plant_index"] == 1
        @test plant["random_seed"] == "123"
        @test plant["processed_events"] == 1
        @test plant["event_trace_count"] == 1
        @test plant["parameters"]["sha256"] == parameters.source.sha256
        effective_programs = plant["parameters"]["effective_lateral_productions"]
        @test length(effective_programs) == length(parameters.lateral_productions)
        @test getindex.(effective_programs, "lateral_production_index") ==
              collect(eachindex(parameters.lateral_productions))
        @test getindex.(effective_programs, "name") ==
              getfield.(parameters.lateral_productions, :name)
        @test getindex.(effective_programs, "organ_symbol") ==
              string.(getfield.(parameters.lateral_productions, :organ_symbol))

        mapped_productions = copy(parameters.lateral_productions)
        mapped_profile = first(mapped_productions)
        mapped_productions[1] = LateralProductionParameters(
            mapped_profile.name,
            mapped_profile.global_parameters,
            mapped_profile.branching_models,
            mapped_profile.zones;
            organ_symbol=:Leaf,
        )
        mapped_parameters = AMAPSimParameters(
            parameters.source,
            parameters.initialization,
            parameters.axis,
            mapped_productions,
            parameters.legacy,
        )
        mapped_source = AMAPSim._manifest_parameter_source(mapped_parameters)
        @test mapped_source["sha256"] == plant["parameters"]["sha256"]
        @test mapped_source["path"] == plant["parameters"]["path"]
        @test mapped_source["effective_lateral_productions"][1][
            "organ_symbol"
        ] == "Leaf"
        @test mapped_source["effective_lateral_productions"][2:end] ==
              effective_programs[2:end]
        mapped_io = IOBuffer()
        TOML.print(mapped_io, Dict("parameters" => mapped_source))
        @test TOML.parse(String(take!(mapped_io)))["parameters"] == mapped_source
        @test plant["summary"]["stage"] == 2
        @test plant["summary"]["zone_count"] == 2
        @test plant["summary"]["developed_growth_unit_count"] == 1
        @test plant["summary"]["developed_zone_count"] == 1
        @test plant["summary"]["developed_internode_count"] == 1
        @test plant["summary"]["legacy_mtg_axis_count"] == 1
        @test plant["summary"]["legacy_mtg_developed_growth_unit_count"] == 1
        @test plant["summary"]["legacy_mtg_developed_zone_count"] == 1
        @test plant["summary"]["legacy_mtg_element_count"] == 1
        branch_orders = plant["legacy_mtg_branch_orders"]
        @test length(branch_orders) == 1
        @test only(branch_orders)["branching_order"] == 0
        @test only(branch_orders)["axis_count"] == 1
        @test only(branch_orders)["growth_unit_count"] == 1
        @test only(branch_orders)["zone_count"] == 1
        @test only(branch_orders)["element_count"] == 1
        physiological_ages = plant["legacy_mtg_physiological_ages"]
        @test physiological_ages == [
            Dict{String,Any}("physiological_age" => 1, "axis_count" => 1),
        ]
        branch_types = plant["legacy_mtg_branch_types"]
        @test branch_types == [
            Dict{String,Any}("branch_type" => "primary", "axis_count" => 1),
        ]
        bearer_ranks = plant["legacy_mtg_bearer_ranks"]
        @test bearer_ranks == Dict{String,Any}[]
        @test only(manifest["outputs"])["sha256"] ==
              bytes2hex(SHA.sha256(read(plant_path)))

        manifest_path = joinpath(directory, "run.toml")
        @test write_run_manifest(
            manifest_path,
            model;
            outputs=(plant_path,),
        ) == abspath(manifest_path)
        parsed = TOML.parsefile(manifest_path)
        @test parsed["schema_version"] == 1
        @test parsed["plants"][1]["parameters"]["sha256"] ==
              parameters.source.sha256
        @test parsed["plants"][1]["parameters"][
            "effective_lateral_productions"
        ] == effective_programs
        @test parsed["plants"][1]["legacy_mtg_branch_orders"] == branch_orders
        @test parsed["plants"][1]["legacy_mtg_physiological_ages"] ==
              physiological_ages
        @test parsed["plants"][1]["legacy_mtg_branch_types"] == branch_types
        @test parsed["plants"][1]["legacy_mtg_bearer_ranks"] == bearer_ranks
        @test parsed["outputs"][1]["path"] == abspath(plant_path)

        physiological_age = topology.axis[:InitialPhysiologicalAge]
        topology.axis[:InitialPhysiologicalAge] = true
        @test_throws ArgumentError run_manifest(model)
        topology.axis[:InitialPhysiologicalAge] = physiological_age

        @test_throws ArgumentError write_run_manifest(manifest_path, model)
        @test write_run_manifest(
            manifest_path,
            model;
            outputs=(plant_path,),
            overwrite=true,
        ) == abspath(manifest_path)
        @test_throws ArgumentError run_manifest(
            model;
            outputs=(joinpath(directory, "missing.mtg"),),
        )
        @test_throws ArgumentError run_manifest(
            model;
            outputs=(plant_path, plant_path),
        )

        @test_throws ArgumentError run_manifest(model; include_geometry=true)
        @test_throws ArgumentError run_manifest(
            model;
            include_lateral_geometry=true,
        )
        @test_throws ArgumentError run_manifest(
            model;
            include_mesh_summary=true,
        )
        build_geometry!(topology; parameters)
        geometry_manifest = run_manifest(model; include_geometry=true)
        geometry = only(geometry_manifest["plants"])["geometry"]
        @test geometry["complete_internode_rows"] == 1
        @test geometry["incomplete_internode_rows"] == 0
        @test geometry["complete_leaf_rows"] == 0
        @test geometry["incomplete_leaf_rows"] == 0
        @test geometry["ranges"]["XX"]["minimum"] ≈ 0.0 atol = 1.0e-12
        @test geometry["ranges"]["XX"]["maximum"] ≈ 0.0 atol = 1.0e-12
        @test geometry["ranges"]["YY"]["minimum"] ≈ 0.0 atol = 1.0e-12
        @test geometry["ranges"]["YY"]["maximum"] ≈ 0.0 atol = 1.0e-12
        @test geometry["ranges"]["ZZ"]["minimum"] > 0.0
        @test geometry["ranges"]["ZZ"]["maximum"] ≥
              geometry["ranges"]["ZZ"]["minimum"]
        @test geometry["ranges"]["Dia"]["minimum"] > 0.0
        @test geometry["ranges"]["Dia"]["maximum"] ≥
              geometry["ranges"]["Dia"]["minimum"]
        primary_axis = geometry["primary_axis_internodes"]
        @test length(primary_axis) == 1
        @test only(primary_axis)["axis_internode_index"] == 1
        @test only(primary_axis)["XX"] == geometry["ranges"]["XX"]["maximum"]
        @test only(primary_axis)["YY"] == geometry["ranges"]["YY"]["maximum"]
        @test only(primary_axis)["ZZ"] == geometry["ranges"]["ZZ"]["maximum"]
        @test only(primary_axis)["Dia"] > 0.0
        axis_geometry_manifest = run_manifest(
            model;
            include_geometry=true,
            include_lateral_geometry=true,
        )
        axis_geometry = only(axis_geometry_manifest["plants"])["geometry"]
        axes = axis_geometry["axis_internodes"]
        @test length(axes) == 1
        @test only(axes)["axis_path"] == Int[]
        @test only(axes)["branching_order"] == 0
        @test only(axes)["internodes"] == primary_axis
        @test !haskey(only(axes), "bearer_axis_internode_index")
        @test !haskey(only(axes), "bearer_child_index")
        @test !haskey(geometry, "mesh_summary")
        @test !haskey(only(manifest["plants"]), "geometry")

        mesh_manifest = run_manifest(
            model;
            include_geometry=true,
            include_mesh_summary=true,
        )
        mesh_summary = only(mesh_manifest["plants"])["geometry"]["mesh_summary"]
        @test mesh_summary["schema_version"] == 1
        @test mesh_summary["coordinate_unit"] == "cm"
        @test mesh_summary["geometry_count"] ==
              geometry["complete_internode_rows"] + geometry["complete_leaf_rows"]
        @test mesh_summary["materialized_vertex_count"] >
              mesh_summary["geometry_count"]
        @test mesh_summary["materialized_triangle_count"] > 0
        for field in ("XX", "YY", "ZZ")
            @test isfinite(mesh_summary["bounds"][field]["minimum"])
            @test isfinite(mesh_summary["bounds"][field]["maximum"])
            @test mesh_summary["bounds"][field]["minimum"] <=
                  mesh_summary["bounds"][field]["maximum"]
        end

        developed_internode = only(
            node for node in traverse(topology.scene, identity)
            if symbol(node) == :Internode && node !== topology.internode
        )
        topology.internode[:geometry] = developed_internode[:geometry]
        residual_scaffold_summary = only(run_manifest(
            model;
            include_geometry=true,
            include_mesh_summary=true,
        )["plants"])["geometry"]["mesh_summary"]
        @test residual_scaffold_summary == mesh_summary
        topology.internode[:geometry] = nothing

        geometry_manifest_path = joinpath(directory, "geometry-run.toml")
        write_run_manifest(
            geometry_manifest_path,
            model;
            include_geometry=true,
        )
        parsed_geometry = TOML.parsefile(geometry_manifest_path)
        @test parsed_geometry["plants"][1]["geometry"] == geometry

        lateral_geometry_manifest_path = joinpath(directory, "axis-geometry-run.toml")
        write_run_manifest(
            lateral_geometry_manifest_path,
            model;
            include_geometry=true,
            include_lateral_geometry=true,
        )
        parsed_lateral_geometry = TOML.parsefile(lateral_geometry_manifest_path)
        @test parsed_lateral_geometry["plants"][1]["geometry"] == axis_geometry

        mesh_geometry_manifest_path = joinpath(directory, "mesh-geometry-run.toml")
        write_run_manifest(
            mesh_geometry_manifest_path,
            model;
            include_geometry=true,
            include_mesh_summary=true,
        )
        parsed_mesh_geometry = TOML.parsefile(mesh_geometry_manifest_path)
        @test parsed_mesh_geometry["plants"][1]["geometry"]["mesh_summary"] ==
              mesh_summary
    end
end

@testitem "Run manifests summarize direct native Leaf geometry" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom
    using PlantSimEngine

    topology = build_initial_topology(
        internode_length=1.0,
        internode_width=0.2,
    )
    native_leaf = topology.internode
    MultiScaleTreeGraph.symbol!(native_leaf, :Leaf)
    native_leaf[:RuntimeScaffold] = false
    native_leaf[:OrganIndex] = 1
    native_leaf[:WhorlSlot] = 1
    native_leaf[:PhysiologicalAge] = 4.0
    native_leaf[:BirthTime] = 0.0
    native_leaf[:Lifespan] = 10.0
    native_leaf[:OrganState] = :active
    model = build_model(topology; development_increment=0.0)
    build_geometry!(topology)

    plant = only(run_manifest(
        model;
        include_geometry=true,
        include_mesh_summary=true,
    )["plants"])
    geometry = plant["geometry"]
    @test plant["summary"]["leaf_count"] == 1
    @test plant["summary"]["active_leaf_count"] == 1
    @test plant["summary"]["inactive_leaf_count"] == 0
    @test geometry["complete_internode_rows"] == 0
    @test geometry["incomplete_internode_rows"] == 0
    @test geometry["complete_leaf_rows"] == 1
    @test geometry["incomplete_leaf_rows"] == 0
    @test isempty(geometry["primary_axis_internodes"])
    @test geometry["mesh_summary"]["geometry_count"] == 1
    @test PlantGeom.has_geometry(native_leaf)
end

@testitem "Run manifests stratify legacy-visible structure by global branch order" setup=[BotanicalArchitectureFixtures] begin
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
        parameters,
        seed=123,
    )
    run!(model; outputs=:none)
    run!(model; outputs=:none)

    plant = only(run_manifest(model)["plants"])
    branch_orders = plant["legacy_mtg_branch_orders"]
    @test getindex.(branch_orders, "branching_order") == [0, 1]
    @test getindex.(branch_orders, "axis_count") == [1, 2]
    for (order_field, summary_field) in (
        ("axis_count", "legacy_mtg_axis_count"),
        ("active_axis_count", "legacy_mtg_active_axis_count"),
        ("ended_axis_count", "legacy_mtg_ended_axis_count"),
        ("dead_axis_count", "legacy_mtg_dead_axis_count"),
        ("pruned_axis_count", "legacy_mtg_pruned_axis_count"),
        ("other_axis_state_count", "legacy_mtg_other_axis_state_count"),
        ("growth_unit_count", "legacy_mtg_developed_growth_unit_count"),
        ("zone_count", "legacy_mtg_developed_zone_count"),
        ("element_count", "legacy_mtg_element_count"),
    )
        @test sum(row[order_field] for row in branch_orders) ==
              plant["summary"][summary_field]
    end
    physiological_ages = plant["legacy_mtg_physiological_ages"]
    branch_types = plant["legacy_mtg_branch_types"]
    bearer_ranks = plant["legacy_mtg_bearer_ranks"]
    @test sum(row["axis_count"] for row in physiological_ages) == 3
    @test sum(row["axis_count"] for row in branch_types) == 3
    @test only(filter(row -> row["branch_type"] == "primary", branch_types))[
        "axis_count"
    ] == 1
    @test all(row -> row["physiological_age"] >= 1, physiological_ages)
    @test bearer_ranks == [
        Dict{String,Any}(
            "bearer_axis_internode_index" => 1,
            "axis_count" => 2,
        ),
    ]
    @test sum(row["axis_count"] for row in bearer_ranks) ==
          plant["summary"]["legacy_mtg_axis_count"] - 1
    observation_contract = plant["legacy_mtg_observation_contract"]
    @test observation_contract["element_count"] == "own_realized_developed_internodes"
    @test observation_contract["growth_unit_zone_counts"] ==
          "candidate_containers_before_global_writer_level_compression"
    @test observation_contract["bearer_rank"] == "realized_axis_internode_ordinal"


    build_geometry!(topology; parameters)
    geometry = only(run_manifest(
        model;
        include_geometry=true,
        include_lateral_geometry=true,
    )["plants"])["geometry"]
    axes = geometry["axis_internodes"]
    @test length(axes) == 3
    @test getindex.(axes, "axis_path") == [Int[], [1, 1], [1, 2]]
    @test getindex.(axes, "branching_order") == [0, 1, 1]
    @test getindex.(axes[2:3], "bearer_axis_internode_index") == [1, 1]
    @test getindex.(axes[2:3], "bearer_child_index") == [1, 2]
    @test all(axis -> !haskey(axis, "axis_id"), axes)

    # A failed test before this bearer changes the test rank, but not its
    # realized E ordinal. Preserve the separately declared geometry convention
    # used by the frozen source-oracle comparisons.
    lateral_axes = filter(traverse(topology.axis, identity)) do node
        symbol(node) == :Axis && parent(node) !== nothing &&
            symbol(parent(node)) == :Phytomer
    end
    bearer = only(unique(parent.(lateral_axes)))
    @test bearer[:AxisInternodeIndex] == 1
    @test all(axis -> axis[:BearerAxisInternodeIndex] == 1, lateral_axes)
    for name in (
        :LegacyAxisTestIndex,
        :LegacyGrowthUnitTestIndex,
        :LegacyCycleTestIndex,
        :LegacyZoneTestIndex,
    )
        bearer[name] = 2
    end
    let current_scope = parent(bearer)
        while !isnothing(current_scope) && symbol(current_scope) != :Plant
            symbol(current_scope) in (:Axis, :GrowthUnit, :GrowthCycle, :Zone) &&
                (current_scope[:DevelopmentSiteCount] = 2)
            current_scope = parent(current_scope)
        end
    end

    shifted = only(run_manifest(
        model;
        include_geometry=true,
        include_lateral_geometry=true,
    )["plants"])
    @test shifted["legacy_mtg_bearer_ranks"] == [
        Dict{String,Any}(
            "bearer_axis_internode_index" => 1,
            "axis_count" => 2,
        ),
    ]
    shifted_axes = shifted["geometry"]["axis_internodes"]
    @test shifted["geometry"]["axis_path_contract"] == "historical_test_rank_geometry_view"
    @test getindex.(shifted_axes, "axis_path") == [Int[], [2, 1], [2, 2]]
    @test getindex.(shifted_axes[2:3], "bearer_axis_internode_index") == [2, 2]

    # A realized ordinal is valid only when the recorded bearer identifies
    # that Phytomer's own Internode, with no contradictory product rank.
    bearer_internode = only(filter(MultiScaleTreeGraph.children(bearer)) do node
        symbol(node) == :Internode
    end)
    bearer_attributes = MultiScaleTreeGraph.node_attributes(bearer_internode)
    original_rank = get(bearer_attributes, :AxisInternodeIndex, nothing)
    bearer_internode[:AxisInternodeIndex] = 2
    @test_throws ArgumentError run_manifest(model)
    if isnothing(original_rank)
        delete!(bearer_attributes, :AxisInternodeIndex)
    else
        bearer_internode[:AxisInternodeIndex] = original_rank
    end
    lateral_axis = first(lateral_axes)
    original_bearer_id = lateral_axis[:BearerInternodeID]
    lateral_axis[:BearerInternodeID] = -1
    @test_throws ArgumentError run_manifest(model)
    lateral_axis[:BearerInternodeID] = original_bearer_id
end
