@testitem "Coffee scientific workflow keeps declarations separate from runtime" begin
    using PlantSimEngine
    using Pkg
    using SHA
    using TOML

    example_dir = normpath(joinpath(@__DIR__, "..", "examples", "coffee"))
    include(joinpath(example_dir, "workflow.jl"))
    using .CoffeeScientificWorkflow

    mktempdir() do directory
        source_path = joinpath(directory, "source.jl")
        write(source_path, "value = 1\n")
        expected_hash = bytes2hex(CoffeeScientificWorkflow.Pkg.GitTools.tree_hash(directory))
        source = CoffeeScientificWorkflow._registry_tree_record(directory, expected_hash)
        @test source["revision_kind"] == "git-tree-sha1"
        @test source["revision"] == source["observed_tree_hash"] == expected_hash
        @test source["state"] == "clean"
        @test source["reproducible"]
        write(source_path, "value = 2\n")
        changed = CoffeeScientificWorkflow._registry_tree_record(directory, expected_hash)
        @test changed["state"] == "dirty"
        @test !changed["reproducible"]
        @test changed["working_tree_sha256"] != source["working_tree_sha256"]
        @test_throws ArgumentError CoffeeScientificWorkflow._registry_tree_record(
            directory, "unknown",
        )
    end

    workflow = default_coffee_workflow(
        horizon=3,
        seed=2026,
        ensemble_seeds=2026:2028,
    )
    scenario = workflow.scenario
    rubi_evaluation = only(filter(
        evaluation -> evaluation.name == :rubi_s3_architecture,
        workflow.evaluations,
    ))
    geometry_evaluation = only(filter(
        evaluation -> evaluation.name == :geometry_invariants,
        workflow.evaluations,
    ))
    @test rubi_evaluation.criteria.canonical_validator.source ==
          CoffeeScientificWorkflow._source_file_record(
        CoffeeScientificWorkflow.COFFEE_SOURCE_PATHS.validation,
    )
    integration_workflow = ScientificWorkflow(
        workflow.scenario,
        workflow.parameters,
        workflow.observations,
        (geometry_evaluation,),
    )

    @test scenario.name == :rubi_coffee_architecture
    @test scenario.environment isa NoEnvironment
    @test !isempty(scenario.environment.reason)
    @test scenario.ensemble_seeds == [2026, 2027, 2028]
    @test scenario.topology_builder == :build_initial_topology
    @test scenario.application_builder == :build_model
    @test length(scenario.output_requests) == 1
    @test only(scenario.output_requests) isa PlantSimEngine.OutputRequest
    @test only(scenario.output_requests).name == :workflow_development_time
    request_record = CoffeeScientificWorkflow._output_request_record(
        only(scenario.output_requests),
    )
    @test request_record["selector"] == Dict(
        "multiplicity" => "many",
        "criteria" => Dict("scale" => "Plant"),
    )
    @test request_record["policy"] == Dict(
        "type" => "HoldLast",
        "parameters" => Dict{String,Any}(),
    )
    @test request_record["clock"] == Dict(
        "mode" => "default",
        "dt" => 1.0,
        "phase" => 0.0,
    )
    @test request_record["context"] == Dict("mode" => "none")
    @test_throws ArgumentError CoffeeScientificWorkflow._validate_output_requests(
        PlantSimEngine.OutputRequest[],
    )
    @test_throws ArgumentError CoffeeScientificWorkflow._validate_output_requests(
        [only(scenario.output_requests), only(scenario.output_requests)],
    )

    example_project = joinpath(example_dir, "Project.toml")
    example_manifest = joinpath(example_dir, "Manifest.toml")
    # Pkg's project-hash format changes across Julia releases. The retained
    # coffee Manifest is checked with its generating Julia minor version;
    # every test version also checks a genuinely resolved temporary environment.
    recorded_julia = VersionNumber(TOML.parsefile(example_manifest)["julia_version"])
    if (VERSION.major, VERSION.minor) == (recorded_julia.major, recorded_julia.minor)
        @test CoffeeScientificWorkflow._project_manifest_consistency(
            example_project,
            example_manifest,
        )["matches_project"]
    end
    mktempdir() do environment_directory
        project_path = joinpath(environment_directory, "Project.toml")
        manifest_path = joinpath(environment_directory, "Manifest.toml")
        project_document = Dict(
            "deps" => Dict("Dates" => "ade2ca70-3891-5945-98fb-dc099432e06a"),
            "compat" => Dict("Dates" => "1"),
        )
        open(project_path, "w") do io
            TOML.print(io, project_document; sorted=true)
        end
        active_project = Base.active_project()
        Pkg.resolve(Pkg.Types.Context(; env=Pkg.Types.EnvCache(project_path), io=devnull))
        @test Base.active_project() == active_project
        @test CoffeeScientificWorkflow._project_manifest_consistency(
            project_path,
            manifest_path,
        )["matches_project"]

        # Widen a valid compat without resolving again. This remains a valid
        # stdlib requirement, but the previously recorded hash must be rejected.
        project_document["compat"]["Dates"] = "1, 2"
        open(project_path, "w") do io
            TOML.print(io, project_document; sorted=true)
        end
        stale_consistency = CoffeeScientificWorkflow._project_manifest_consistency(
            project_path,
            manifest_path,
        )
        @test !stale_consistency["matches_project"]
        @test stale_consistency["resolved_project_hash"] != "unavailable"
        @test stale_consistency["recorded_project_hash"] !=
              stale_consistency["resolved_project_hash"]
    end

    parameters = workflow.parameters
    parameter_path = joinpath(example_dir, "input", "coffee_demo.fpa")
    provenance_path = joinpath(example_dir, "input", "parameter_provenance.toml")
    @test parameters.name == :rubi_coffee
    @test parameters.resolver == :coffee_parameters
    @test parameters.sources.parameters["sha256"] ==
          bytes2hex(SHA.sha256(read(parameter_path)))
    @test parameters.sources.provenance["sha256"] ==
          bytes2hex(SHA.sha256(read(provenance_path)))
    @test !isempty(parameters.declarations)
    resolved_parameters = CoffeeScientificWorkflow._resolve_parameter_values(parameters)
    @test resolved_parameters.source.path == parameter_path
    @test resolved_parameters.source.sha256 == parameters.sources.parameters["sha256"]
    @test all(parameters.declarations) do declaration
        !isempty(declaration.name) &&
            !isempty(declaration.value) &&
            !isempty(declaration.unit) &&
            !isempty(declaration.scope) &&
            !isempty(declaration.source) &&
            !isempty(declaration.classification) &&
            !isempty(declaration.basis) &&
            !isempty(declaration.revision) &&
            length(declaration.sha256) == 64
    end
    provenance = TOML.parsefile(provenance_path)
    @test getfield.(parameters.declarations, :name) ==
          getindex.(provenance["parameters"], "id")
    @test getfield.(parameters.declarations, :classification) ==
          getindex.(provenance["parameters"], "evidence_class")
    @test getfield.(parameters.declarations, :source_ids) ==
          [String.(get(record, "source_ids", String[])) for record in provenance["parameters"]]
    invalid_parameter_file = deepcopy(provenance)
    invalid_parameter_file["parameter_file"] = "another.fpa"
    @test_throws ArgumentError CoffeeScientificWorkflow._validate_parameter_provenance(
        invalid_parameter_file,
    )
    duplicate_parameter = deepcopy(provenance)
    push!(duplicate_parameter["parameters"], deepcopy(first(provenance["parameters"])))
    @test_throws ArgumentError CoffeeScientificWorkflow._validate_parameter_provenance(
        duplicate_parameter,
    )
    unknown_source = deepcopy(provenance)
    unknown_source["parameters"][1]["source_ids"] = ["unknown-source"]
    @test_throws ArgumentError CoffeeScientificWorkflow._validate_parameter_provenance(
        unknown_source,
    )
    @test CoffeeScientificWorkflow._toml_sha256((seed=2026,)) !=
          CoffeeScientificWorkflow._toml_sha256((seed=2027,))
    @test_throws ArgumentError default_coffee_workflow(horizon=1.5)
    @test_throws DomainError default_coffee_workflow(horizon=-1)
    @test_throws ArgumentError default_coffee_workflow(ensemble_seeds=Int[])
    @test_throws ArgumentError default_coffee_workflow(ensemble_seeds=[1, 1])
    forged_resolver = ParameterSet(
        parameters.name,
        :unregistered_resolver,
        parameters.sources,
        parameters.declarations,
    )
    @test_throws ArgumentError CoffeeScientificWorkflow._resolve_parameter_values(
        forged_resolver,
    )
    forged_sources = ParameterSet(
        parameters.name,
        parameters.resolver,
        merge(parameters.sources, (
            parameters=merge(
                parameters.sources.parameters,
                Dict("sha256" => repeat("0", 64)),
            ),
        )),
        parameters.declarations,
    )
    @test_throws ArgumentError CoffeeScientificWorkflow._resolve_parameter_values(
        forged_sources,
    )
    forged_declaration = ParameterDeclaration(
        parameters.declarations[1].name,
        parameters.declarations[1].value,
        parameters.declarations[1].unit,
        parameters.declarations[1].scope,
        parameters.declarations[1].source,
        parameters.declarations[1].source_ids,
        parameters.declarations[1].classification,
        parameters.declarations[1].basis,
        parameters.declarations[1].revision,
        repeat("0", 64),
    )
    forged_declarations = copy(parameters.declarations)
    forged_declarations[1] = forged_declaration
    @test_throws ArgumentError CoffeeScientificWorkflow._resolve_parameter_values(
        ParameterSet(
            parameters.name,
            parameters.resolver,
            parameters.sources,
            forged_declarations,
        ),
    )

    @test getfield.(workflow.observations, :name) == (:rubi_s3, :geometry_only)
    @test isnothing(workflow.observations[2].values)
    @test !isempty(workflow.observations[2].absence_reason)
    empty_observations = ObservationSet(
        :synthetic_only,
        :none,
        nothing,
        "not applicable";
        absence_reason="This synthetic scenario has no empirical observations.",
    )
    @test empty_observations.values === nothing
    @test_throws ArgumentError ObservationSet(
        :unexplained_empty,
        :none,
        nothing,
        "not applicable",
    )
    @test_throws ArgumentError ObservationSet(
        :unexplained_empty_vector,
        :none,
        Float64[],
        "not applicable",
    )
    @test_throws ArgumentError ObservationSet(
        :blank_source,
        :none,
        nothing,
        "   ";
        absence_reason="explicit absence",
    )
    @test_throws ArgumentError ObservationSet(
        :blank_reason,
        :none,
        nothing,
        "not applicable";
        absence_reason="   ",
    )

    @test CoffeeScientificWorkflow._toml_value(nothing) !=
          CoffeeScientificWorkflow._toml_value("nothing")
    @test CoffeeScientificWorkflow._toml_value(missing) !=
          CoffeeScientificWorkflow._toml_value("missing")
    @test CoffeeScientificWorkflow._toml_value(Inf) !=
          CoffeeScientificWorkflow._toml_value("Inf")
    @test_throws ArgumentError CoffeeScientificWorkflow._toml_value(Ref(1))
    @test_throws ArgumentError CoffeeScientificWorkflow._require_reproducible_run(
        ["SyntheticPackage: dirty checkout"],
        false,
    )
    @test isnothing(CoffeeScientificWorkflow._require_reproducible_run(
        ["SyntheticPackage: dirty checkout"],
        true,
    ))

    mktempdir() do directory
        record_path = joinpath(directory, "coffee-workflow-record.toml")
        result = run_coffee_workflow(
            integration_workflow;
            record_path,
            allow_unreproducible=true,
        )

        @test result.record_path == record_path
        @test isfile(record_path)
        @test !isnothing(result.output_path)
        @test isfile(result.output_path)
        @test result.snapshot.horizon == 3.0
        @test length(result.ensemble) == 3
        @test getfield.(result.ensemble, :seed) == [2026, 2027, 2028]
        @test Set(keys(result.outputs)) == Set(["workflow_development_time"])
        @test length(result.outputs["workflow_development_time"]) == 1
        @test getindex.(result.record.evaluations, "status") ==
              ["passed"]
        @test result.record.schema_version == 1
        @test result.record.workflow_revision == "coffee-scientific-workflow-v1"
        @test length(result.record.run_id) == 16
        @test result.record.reproducible == isempty(
            CoffeeScientificWorkflow._software_reproducibility_problems(
                result.record.software,
            ),
        )
        @test !isempty(result.record.reproducibility_reason)
        @test only(result.record.artifacts)["persisted"]

        artifact = only(result.record.artifacts)
        resolved_artifact = normpath(joinpath(dirname(record_path), artifact["relative_path"]))
        @test resolved_artifact == result.output_path
        @test artifact["sha256"] == bytes2hex(SHA.sha256(read(result.output_path)))
        @test artifact["bytes"] == filesize(result.output_path)
        @test only(artifact["outputs"])["sample_count"] == 1
        @test TOML.parsefile(result.output_path) ==
              CoffeeScientificWorkflow._outputs_document(result.outputs)

        parsed = TOML.parsefile(record_path)
        @test parsed == CoffeeScientificWorkflow._run_record_dict(result.record)
        @test parsed["schema_version"] == 1
        @test parsed["scenario"]["environment"]["mode"] == "absent"
        @test length(parsed["scenario"]["declaration_sha256"]) == 64
        @test length(parsed["parameters"]["declarations_sha256"]) == 64
        @test length(parsed["parameters"]["record_sha256"]) == 64
        @test parsed["parameters"]["resolver"] == "coffee_parameters"
        @test !haskey(parsed["parameters"], "values_sha256")
        @test parsed["observations"][2]["name"] == "geometry_only"
        @test parsed["observations"][2]["absence_reason"] ==
              "Geometry invariants are synthetic and have no empirical observation set."
        @test getindex.(parsed["evaluations"], "status") ==
              ["passed"]
        @test getindex.(parsed["evaluations"], "implementation") ==
              ["evaluate_geometry"]
        @test all(
            length(evaluation["implementation_source"]["sha256"]) == 64 for
            evaluation in parsed["evaluations"]
        )
        @test parsed["software"]["PlantSimEngine"]["revision"] ==
              result.record.software["PlantSimEngine"]["revision"]
        @test haskey(parsed["software"]["PlantSimEngine"], "working_tree_sha256")
        @test haskey(parsed["software"], "active_environment")
        @test haskey(parsed["software"], "example_environment")
        code_records = parsed["software"]["code"]
        @test Set(keys(code_records)) == Set([
            "workflow",
            "coffee_entrypoint",
            "coffee_run",
            "coffee_profile",
            "coffee_traits_geometry",
            "coffee_validation",
            "coffee_report",
        ])
        code_paths = Dict(
            "workflow" => CoffeeScientificWorkflow.WORKFLOW_SOURCE_PATH,
            "coffee_entrypoint" =>
                CoffeeScientificWorkflow.COFFEE_SOURCE_PATHS.entrypoint,
            "coffee_run" => CoffeeScientificWorkflow.COFFEE_SOURCE_PATHS.run,
            "coffee_profile" => CoffeeScientificWorkflow.COFFEE_SOURCE_PATHS.profile,
            "coffee_traits_geometry" =>
                CoffeeScientificWorkflow.COFFEE_SOURCE_PATHS.traits_geometry,
            "coffee_validation" =>
                CoffeeScientificWorkflow.COFFEE_SOURCE_PATHS.validation,
            "coffee_report" => CoffeeScientificWorkflow.COFFEE_SOURCE_PATHS.report,
        )
        @test all(pairs(code_paths)) do (name, path)
            code_records[name] == CoffeeScientificWorkflow._source_file_record(path)
        end
        @test_throws ArgumentError CoffeeScientificWorkflow._toml_value(result.snapshot)

        smoke_runtime = (; snapshot=result.snapshot, ensemble=result.ensemble)
        seed_error = try
            CoffeeScientificWorkflow._evaluate_workflow(workflow, smoke_runtime)
            nothing
        catch exception
            exception
        end
        @test seed_error isa ErrorException
        @test occursin(
            "exact predeclared ensemble seeds",
            sprint(showerror, seed_error),
        )

        target = CoffeeScientificWorkflow.RUBI_S3_TARGETS
        synthetic_ensemble = [(;
            seed,
            trunk_internode_count=target.trunk_metamers.mean,
            primary_branch_count=target.primary_branches.mean,
            primary_branch_metamer_count=target.primary_metamers.mean,
            secondary_branch_count=target.secondary_branches.mean,
            secondary_branch_metamer_count=target.secondary_metamers.mean,
            developed_leaf_count=target.leaves.mean,
            estimated_leaf_area_m2=target.leaf_area_m2.mean,
            trunk_basal_area_cm2=target.trunk_basal_area_cm2.mean,
        ) for seed in CoffeeScientificWorkflow.ENSEMBLE_SEEDS]
        scientific_runtime = (;
            snapshot=result.snapshot,
            ensemble=synthetic_ensemble,
        )
        scientific_evaluations = CoffeeScientificWorkflow._evaluate_workflow(
            workflow,
            scientific_runtime,
        )
        @test getindex.(scientific_evaluations, "status") == ["passed", "passed"]
        @test first(scientific_evaluations)["value"]["confidence_degrees_freedom"] == 9
        @test first(scientific_evaluations)["value"]["ensemble_size"] == 20

        bad_targets = merge(
            CoffeeScientificWorkflow.RUBI_S3_TARGETS,
            (leaves=(mean=-1.0, se=0.01),),
        )
        bad_observation = ObservationSet(
            :rubi_s3,
            :empirical,
            bad_targets,
            "deliberately perturbed test target",
        )
        bad_workflow = ScientificWorkflow(
            workflow.scenario,
            workflow.parameters,
            (bad_observation, workflow.observations[2]),
            workflow.evaluations,
        )
        @test_throws ErrorException CoffeeScientificWorkflow._evaluate_workflow(
            bad_workflow,
            scientific_runtime,
        )

        invalid_sample_targets = merge(
            CoffeeScientificWorkflow.RUBI_S3_TARGETS,
            (sample_size=1,),
        )
        invalid_sample_workflow = ScientificWorkflow(
            workflow.scenario,
            workflow.parameters,
            (
                ObservationSet(
                    :rubi_s3,
                    :empirical,
                    invalid_sample_targets,
                    "invalid sample-size test target",
                ),
                workflow.observations[2],
            ),
            workflow.evaluations,
        )
        @test_throws ErrorException CoffeeScientificWorkflow._evaluate_workflow(
            invalid_sample_workflow,
            scientific_runtime,
        )
        @test rubi_evaluation.criteria.metrics.trunk_basal_area_cm2 ==
              :trunk_basal_area_cm2
        @test rubi_evaluation.criteria.ensemble_seeds ==
              Tuple(CoffeeScientificWorkflow.ENSEMBLE_SEEDS)
        @test hasproperty(
            rubi_evaluation.criteria.excluded_observation_fields,
            :days_after_planting,
        )

        missing_evaluation = EvaluationDefinition(
            :rubi_s3_architecture,
            "The callback must not run when the observation name is unresolved.",
            (:missing,),
            rubi_evaluation.criteria,
            :evaluate_rubi_ensemble,
            CoffeeScientificWorkflow._evaluate_rubi_ensemble,
        )
        unresolved_workflow = ScientificWorkflow(
            workflow.scenario,
            workflow.parameters,
            workflow.observations,
            (missing_evaluation,),
        )
        @test_throws ArgumentError CoffeeScientificWorkflow._evaluate_workflow(
            unresolved_workflow,
            scientific_runtime,
        )
        forged_callback_evaluation = EvaluationDefinition(
            rubi_evaluation.name,
            rubi_evaluation.description,
            rubi_evaluation.observation_sets,
            rubi_evaluation.criteria,
            rubi_evaluation.implementation,
            (_, _, _) -> Dict("forged" => true),
        )
        @test_throws ArgumentError CoffeeScientificWorkflow._evaluate_workflow(
            ScientificWorkflow(
                workflow.scenario,
                workflow.parameters,
                workflow.observations,
                (forged_callback_evaluation,),
            ),
            scientific_runtime,
        )
        empty_observation_evaluation = EvaluationDefinition(
            rubi_evaluation.name,
            rubi_evaluation.description,
            (),
            rubi_evaluation.criteria,
            rubi_evaluation.implementation,
            rubi_evaluation.evaluate,
        )
        @test_throws ArgumentError CoffeeScientificWorkflow._evaluate_workflow(
            ScientificWorkflow(
                workflow.scenario,
                workflow.parameters,
                workflow.observations,
                (empty_observation_evaluation,),
            ),
            scientific_runtime,
        )
        @test_throws ArgumentError CoffeeScientificWorkflow._evaluate_workflow(
            ScientificWorkflow(
                workflow.scenario,
                workflow.parameters,
                workflow.observations,
                (),
            ),
            scientific_runtime,
        )
        duplicate_evaluation_workflow = ScientificWorkflow(
            workflow.scenario,
            workflow.parameters,
            workflow.observations,
            (rubi_evaluation, rubi_evaluation),
        )
        @test_throws ArgumentError CoffeeScientificWorkflow._evaluate_workflow(
            duplicate_evaluation_workflow,
            scientific_runtime,
        )
    end
end
