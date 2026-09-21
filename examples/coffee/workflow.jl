module CoffeeScientificWorkflow

include(joinpath(@__DIR__, "run.jl"))

using Dates
import Pkg

export EvaluationDefinition,
    NoEnvironment,
    ObservationSet,
    ParameterDeclaration,
    ParameterSet,
    RunRecord,
    Scenario,
    ScientificWorkflow,
    WorkflowRun,
    default_coffee_workflow,
    run_coffee_workflow,
    write_run_record

const WORKFLOW_SCHEMA_VERSION = 1
const WORKFLOW_REVISION = "coffee-scientific-workflow-v1"
const WORKFLOW_SOURCE_PATH = @__FILE__

"A resolved simulation scenario, including the real PlantSimEngine output request."
struct Scenario{I,E,O}
    name::Symbol
    horizon::Int
    seed::Int
    ensemble_seeds::Vector{Int}
    reconstruct_geometry::Bool
    inputs::I
    topology_builder::Symbol
    application_builder::Symbol
    environment::E
    output_requests::O
end

"An explicit declaration that the scenario has no runtime environment."
struct NoEnvironment
    reason::String

    function NoEnvironment(reason::AbstractString)
        isempty(strip(reason)) && throw(ArgumentError(
            "an absent environment needs a non-empty reason",
        ))
        return new(String(reason))
    end
end

"One inspectable parameter declaration used by a `ParameterSet`."
struct ParameterDeclaration
    name::String
    value::String
    unit::String
    scope::String
    source::String
    source_ids::Vector{String}
    classification::String
    basis::String
    revision::String
    sha256::String
end

"A named package resolver plus portable declarations and source hashes."
struct ParameterSet{S,D}
    name::Symbol
    resolver::Symbol
    sources::S
    declarations::D
end

"Observed or reference values, or an explicit reason that no observations exist."
struct ObservationSet{V}
    name::Symbol
    kind::Symbol
    values::V
    source::String
    absence_reason::Union{Nothing,String}

    function ObservationSet(
        name::Symbol,
        kind::Symbol,
        values::V,
        source::AbstractString;
        absence_reason=nothing,
    ) where {V}
        normalized_source = strip(String(source))
        isempty(normalized_source) && throw(ArgumentError(
            "an observation set needs a non-empty source or applicability note",
        ))
        normalized_absence_reason = isnothing(absence_reason) ? nothing :
                                    strip(String(absence_reason))
        !isnothing(normalized_absence_reason) &&
            isempty(normalized_absence_reason) && throw(ArgumentError(
                "an explicit observation absence needs a non-empty reason",
            ))
        empty_values = isnothing(values) || (
            values isa Union{
                Tuple,
                NamedTuple,
                AbstractArray,
                AbstractDict,
                AbstractSet,
            } && isempty(values)
        )
        if empty_values
            isnothing(normalized_absence_reason) && throw(ArgumentError(
                "an empty observation set needs an explicit absence reason",
            ))
        elseif !isnothing(normalized_absence_reason)
            throw(ArgumentError(
                "an observation set with values cannot also have an absence reason",
            ))
        end
        return new{V}(
            name,
            kind,
            values,
            normalized_source,
            normalized_absence_reason,
        )
    end
end

"A named, executable acceptance check and the observation sets it interprets."
struct EvaluationDefinition{N,C,F}
    name::Symbol
    description::String
    observation_sets::N
    criteria::C
    implementation::Symbol
    evaluate::F
end

"The complete, example-local declaration consumed by the workflow runner."
struct ScientificWorkflow{S,P,O,E}
    scenario::S
    parameters::P
    observations::O
    evaluations::E
end

"Portable run provenance. It deliberately contains no live model, MTG, or status."
struct RunRecord{S,P,O,E,W,A}
    schema_version::Int
    workflow_revision::String
    run_id::String
    created_at_utc::String
    reproducible::Bool
    reproducibility_reason::String
    scenario::S
    parameters::P
    observations::O
    evaluations::E
    software::W
    artifacts::A
end

"Runtime result kept separate from its portable `RunRecord`."
struct WorkflowRun{S,E,O,R}
    snapshot::S
    ensemble::E
    outputs::O
    record::R
    record_path::Union{Nothing,String}
    output_path::Union{Nothing,String}
end

_toml_value(value::Symbol) = String(value)
_toml_value(::Nothing) = Dict("__type" => "Nothing")
_toml_value(::Missing) = Dict("__type" => "Missing")
_toml_value(value::NamedTuple) = Dict(
    string(name) => _toml_value(field) for (name, field) in pairs(value)
)
_toml_value(value::Tuple) = [_toml_value(field) for field in value]
_toml_value(value::AbstractVector) = [_toml_value(field) for field in value]
_toml_value(value::AbstractDict) = Dict(
    string(name) => _toml_value(field) for (name, field) in pairs(value)
)
_toml_value(value::AbstractString) = String(value)
_toml_value(value::Bool) = value
_toml_value(value::Integer) = value
_toml_value(value::AbstractFloat) = isfinite(value) ? value : Dict(
    "__type" => string(typeof(value)),
    "value" => string(value),
)
_toml_value(value::PlantSimEngine.ObjectId) = Dict(
    "__type" => "PlantSimEngine.ObjectId",
    "value" => string(value),
)
_toml_value(value::Dates.Date) = Dict(
    "__type" => "Dates.Date",
    "value" => string(value),
)
_toml_value(value::Dates.DateTime) = Dict(
    "__type" => "Dates.DateTime",
    "value" => string(value),
)
_toml_value(value) = throw(ArgumentError(
    "workflow records do not support values of type $(typeof(value)); " *
    "declare an explicit portable representation",
))

function _toml_sha256(value)
    io = IOBuffer()
    TOML.print(io, Dict("value" => _toml_value(value)); sorted=true)
    return bytes2hex(SHA.sha256(take!(io)))
end

function _source_file_snapshot(path::AbstractString)
    isfile(path) || throw(ArgumentError("workflow source not found at $path"))
    bytes = read(path)
    return (
        bytes=bytes,
        record=Dict(
            "relative_path" => relpath(abspath(path), abspath(EXAMPLE_DIR)),
            "sha256" => bytes2hex(SHA.sha256(bytes)),
        ),
    )
end

_source_file_record(path::AbstractString) = _source_file_snapshot(path).record

function _parameter_declaration(record::AbstractDict)
    fields = (
        name=String(record["id"]),
        value=String(record["value"]),
        unit=String(record["unit"]),
        scope="coffee example",
        source=relpath(PROVENANCE_PATH, EXAMPLE_DIR),
        source_ids=String.(get(record, "source_ids", String[])),
        classification=String(record["evidence_class"]),
        basis=String(record["meaning"]),
        revision="parameter-provenance-schema-2",
    )
    return ParameterDeclaration(
        fields.name,
        fields.value,
        fields.unit,
        fields.scope,
        fields.source,
        fields.source_ids,
        fields.classification,
        fields.basis,
        fields.revision,
        _toml_sha256(fields),
    )
end

function _parameter_declaration_record(declaration::ParameterDeclaration)
    fields = (
        name=declaration.name,
        value=declaration.value,
        unit=declaration.unit,
        scope=declaration.scope,
        source=declaration.source,
        source_ids=declaration.source_ids,
        classification=declaration.classification,
        basis=declaration.basis,
        revision=declaration.revision,
    )
    declaration.sha256 == _toml_sha256(fields) || throw(ArgumentError(
        "parameter declaration $(repr(declaration.name)) no longer matches its hash",
    ))
    return Dict(
        "name" => declaration.name,
        "value" => declaration.value,
        "unit" => declaration.unit,
        "scope" => declaration.scope,
        "source" => declaration.source,
        "source_ids" => declaration.source_ids,
        "classification" => declaration.classification,
        "basis" => declaration.basis,
        "revision" => declaration.revision,
        "sha256" => declaration.sha256,
    )
end

function _validate_parameter_provenance(provenance::AbstractDict)
    provenance["schema_version"] == 2 || throw(ArgumentError(
        "the coffee workflow requires parameter provenance schema 2",
    ))
    get(provenance, "parameter_file", nothing) == basename(PARAMETER_PATH) ||
        throw(ArgumentError(
            "the parameter provenance ledger must name $(basename(PARAMETER_PATH))",
        ))
    records = provenance["parameters"]
    identifiers = String[String(record["id"]) for record in records]
    length(unique(identifiers)) == length(identifiers) || throw(ArgumentError(
        "parameter provenance identifiers must be unique",
    ))
    known_source_ids = Set(String.(keys(provenance["sources"])))
    for record in records
        for source_id in String.(get(record, "source_ids", String[]))
            source_id in known_source_ids || throw(ArgumentError(
                "parameter $(repr(record["id"])) cites unknown source " *
                repr(source_id),
            ))
        end
    end
    return provenance
end

function _parameter_set_snapshot()
    parameter_snapshot = _source_file_snapshot(PARAMETER_PATH)
    provenance_snapshot = _source_file_snapshot(PROVENANCE_PATH)
    provenance = _validate_parameter_provenance(
        TOML.parse(String(provenance_snapshot.bytes)),
    )
    sources = (
        parameters=parameter_snapshot.record,
        provenance=provenance_snapshot.record,
    )
    declarations = _parameter_declaration.(provenance["parameters"])
    return (
        declaration=ParameterSet(
            :rubi_coffee,
            :coffee_parameters,
            sources,
            declarations,
        ),
        parameter_bytes=parameter_snapshot.bytes,
    )
end

_resolve_parameter_set() = _parameter_set_snapshot().declaration

function _resolve_parameter_values(parameters::ParameterSet)
    snapshot = _parameter_set_snapshot()
    expected = snapshot.declaration
    parameters.name == expected.name || throw(ArgumentError(
        "the first coffee workflow supports only parameter set $(expected.name)",
    ))
    parameters.resolver == expected.resolver || throw(ArgumentError(
        "the coffee workflow requires resolver $(expected.resolver)",
    ))
    parameters.sources == expected.sources || throw(ArgumentError(
        "the parameter sources no longer match the exact files used by the resolver",
    ))
    declaration_records = _parameter_declaration_record.(parameters.declarations)
    expected_records = _parameter_declaration_record.(expected.declarations)
    declaration_records == expected_records || throw(ArgumentError(
        "the parameter declarations no longer match the versioned provenance ledger",
    ))
    parsed = read_parameters(
        IOBuffer(snapshot.parameter_bytes);
        source=String(PARAMETER_PATH),
    )
    return coffee_parameters(parsed)
end

function _default_scenario(
    ;
    horizon=FINAL_HORIZON,
    seed=CANONICAL_SEED,
    ensemble_seeds=ENSEMBLE_SEEDS,
)
    horizon isa Integer && !(horizon isa Bool) || throw(ArgumentError(
        "workflow horizon must be an integer",
    ))
    horizon >= 0 || throw(DomainError(horizon, "workflow horizon cannot be negative"))
    seed isa Integer && !(seed isa Bool) || throw(ArgumentError(
        "workflow seed must be an integer",
    ))
    normalized_ensemble_seeds = Int[]
    for ensemble_seed in ensemble_seeds
        ensemble_seed isa Integer && !(ensemble_seed isa Bool) || throw(
            ArgumentError("workflow ensemble seeds must be integers"),
        )
        push!(normalized_ensemble_seeds, Int(ensemble_seed))
    end
    isempty(normalized_ensemble_seeds) && throw(ArgumentError(
        "workflow ensemble seeds cannot be empty",
    ))
    length(unique(normalized_ensemble_seeds)) == length(normalized_ensemble_seeds) ||
        throw(ArgumentError("workflow ensemble seeds must be unique"))
    output_requests = PlantSimEngine.OutputRequest[
        PlantSimEngine.OutputRequest(
            :Plant,
            :development_time;
            name=:workflow_development_time,
            application=:architecture_development,
        ),
    ]
    inputs = (
        parameters=_source_file_record(PARAMETER_PATH),
        parameter_provenance=_source_file_record(PROVENANCE_PATH),
        leaf_mesh=_source_file_record(COFFEE_LEAF_MESH_SOURCE_PATH),
    )
    environment = NoEnvironment(
        "This architecture-only workflow has no meteorological forcing.",
    )
    return Scenario(
        :rubi_coffee_architecture,
        Int(horizon),
        Int(seed),
        normalized_ensemble_seeds,
        true,
        inputs,
        :build_initial_topology,
        :build_model,
        environment,
        output_requests,
    )
end

function _default_observations()
    empirical = ObservationSet(
        :rubi_s3,
        :empirical,
        RUBI_S3_TARGETS,
        "Pérez-Molina (2018), irrigated S3 treatment",
    )
    geometry_only = ObservationSet(
        :geometry_only,
        :none,
        nothing,
        "AMAPSim internal geometry invariants";
        absence_reason=
            "Geometry invariants are synthetic and have no empirical observation set.",
    )
    return (empirical, geometry_only)
end

function _validator_record(name::Symbol)
    return (
        name=name,
        source=_source_file_record(COFFEE_SOURCE_PATHS.validation),
    )
end

function _verify_validator(record, expected_name::Symbol)
    record.name == expected_name || error(
        "evaluation expected validator $expected_name, got $(record.name)",
    )
    record.source == _source_file_record(COFFEE_SOURCE_PATHS.validation) || error(
        "the recorded validator source no longer matches " *
        "examples/coffee/coffee_validation.jl",
    )
    return nothing
end

function _evaluate_rubi_ensemble(runtime, observations, criteria)
    runtime.snapshot.horizon == criteria.horizon || error(
        "the Rubi S3 evaluation requires developmental horizon $(criteria.horizon)",
    )
    realized_seeds = Int[getproperty(row, :seed) for row in runtime.ensemble]
    required_seeds = Int[criteria.ensemble_seeds...]
    realized_seeds == required_seeds || error(
        "the Rubi S3 population evaluation requires the exact predeclared " *
        "ensemble seeds $(required_seeds)",
    )
    _verify_validator(criteria.canonical_validator, :validate_architecture)
    metrics = validate_architecture(runtime.snapshot)
    rows = runtime.ensemble
    target = observations.rubi_s3
    target.sample_size isa Integer && target.sample_size >= 2 || error(
        "Rubi S3 confidence intervals require an observed sample size of at least 2",
    )
    0.0 < criteria.confidence_level < 1.0 || error(
        "the confidence level must lie strictly between zero and one",
    )
    degrees_freedom = target.sample_size - 1
    confidence_multiplier = quantile(
        TDist(degrees_freedom),
        0.5 + criteria.confidence_level / 2,
    )
    means = Dict{String,Float64}()
    for (metric, target_field) in pairs(criteria.metrics)
        mean_value = sum(Float64(getproperty(row, metric)) for row in rows) / length(rows)
        target_value = getproperty(target, target_field)
        tolerance = confidence_multiplier * target_value.se
        abs(mean_value - target_value.mean) <= tolerance || error(
            "ensemble mean for $metric left the declared Rubi S3 envelope",
        )
        means[string(metric)] = mean_value
    end
    return Dict(
        "canonical_seed_metrics" => _toml_value(metrics),
        "ensemble_means" => means,
        "ensemble_size" => length(rows),
        "confidence_level" => criteria.confidence_level,
        "confidence_degrees_freedom" => degrees_freedom,
        "confidence_multiplier" => confidence_multiplier,
        "excluded_observation_fields" => _toml_value(
            criteria.excluded_observation_fields,
        ),
    )
end

function _evaluate_geometry(runtime, observations, criteria)
    propertynames(observations) == (:geometry_only,) || error(
        "the geometry invariant evaluation requires its explicit absence record",
    )
    isnothing(observations.geometry_only) || error(
        "the geometry-only evaluation cannot consume empirical values",
    )
    _verify_validator(criteria.validator, :validate_geometry)
    return validate_geometry(
        runtime.snapshot;
        check_idempotence=criteria.check_idempotence,
    )
end

function _default_evaluations()
    return (
        EvaluationDefinition(
            :rubi_s3_architecture,
            "Check canonical topology and ensemble means against Rubi S3 observations.",
            (:rubi_s3,),
            (
                horizon=Float64(FINAL_HORIZON),
                ensemble_seeds=Tuple(ENSEMBLE_SEEDS),
                canonical_validator=_validator_record(:validate_architecture),
                confidence_level=0.95,
                metrics=(
                    trunk_internode_count=:trunk_metamers,
                    primary_branch_count=:primary_branches,
                    primary_branch_metamer_count=:primary_metamers,
                    secondary_branch_count=:secondary_branches,
                    secondary_branch_metamer_count=:secondary_metamers,
                    developed_leaf_count=:leaves,
                    estimated_leaf_area_m2=:leaf_area_m2,
                    trunk_basal_area_cm2=:trunk_basal_area_cm2,
                ),
                excluded_observation_fields=(
                    days_after_planting=
                        "AMAPSim developmental horizons have no calendar-time mapping",
                ),
            ),
            :evaluate_rubi_ensemble,
            _evaluate_rubi_ensemble,
        ),
        EvaluationDefinition(
            :geometry_invariants,
            "Check finite botanical geometry and shared leaf-mesh ownership.",
            (:geometry_only,),
            (
                validator=_validator_record(:validate_geometry),
                check_idempotence=false,
            ),
            :evaluate_geometry,
            _evaluate_geometry,
        ),
    )
end

"Build the first package-neutral workflow slice without making it AMAPSim API."
function default_coffee_workflow(
    ;
    horizon=FINAL_HORIZON,
    seed=CANONICAL_SEED,
    ensemble_seeds=ENSEMBLE_SEEDS,
)
    return ScientificWorkflow(
        _default_scenario(; horizon, seed, ensemble_seeds),
        _resolve_parameter_set(),
        _default_observations(),
        _default_evaluations(),
    )
end

function _grow_workflow_snapshot(workflow::ScientificWorkflow)
    scenario = workflow.scenario
    scenario.topology_builder == :build_initial_topology || throw(ArgumentError(
        "the coffee workflow requires the build_initial_topology boundary",
    ))
    scenario.application_builder == :build_model || throw(ArgumentError(
        "the coffee workflow requires the build_model boundary",
    ))
    scenario.environment isa NoEnvironment || throw(ArgumentError(
        "the first coffee workflow slice supports only an explicitly absent environment",
    ))
    _validate_output_requests(scenario.output_requests)
    expected_inputs = (
        parameters=_source_file_record(PARAMETER_PATH),
        parameter_provenance=_source_file_record(PROVENANCE_PATH),
        leaf_mesh=_source_file_record(COFFEE_LEAF_MESH_SOURCE_PATH),
    )
    scenario.inputs == expected_inputs || throw(ArgumentError(
        "the resolved scenario inputs no longer match the files used by grow_coffee",
    ))
    parameters = _resolve_parameter_values(workflow.parameters)
    return grow_coffee(
        scenario.horizon;
        seed=scenario.seed,
        parameters,
        reconstruct_geometry=scenario.reconstruct_geometry,
        outputs=scenario.output_requests,
    )
end

function _validate_output_requests(requests)
    isempty(requests) && throw(ArgumentError(
        "the workflow requires at least one retained output request",
    ))
    all(request -> request isa PlantSimEngine.OutputRequest, requests) || throw(
        ArgumentError("workflow outputs must use PlantSimEngine.OutputRequest"),
    )
    names = getfield.(requests, :name)
    length(unique(names)) == length(names) || throw(ArgumentError(
        "workflow output request names must be unique",
    ))
    return nothing
end

function _selector_record(selector)
    multiplicity = if selector isa PlantSimEngine.One
        "one"
    elseif selector isa PlantSimEngine.OptionalOne
        "optional_one"
    elseif selector isa PlantSimEngine.Many
        "many"
    else
        throw(ArgumentError(
            "unsupported output selector type $(typeof(selector))",
        ))
    end
    criteria = selector.criteria
    isempty(criteria.selectors) || throw(ArgumentError(
        "the first workflow slice cannot record topology-relative output selectors",
    ))
    portable_criteria = Dict(
        string(name) => _toml_value(value) for
        (name, value) in pairs(criteria) if name != :selectors
    )
    return Dict(
        "multiplicity" => multiplicity,
        "criteria" => portable_criteria,
    )
end

function _policy_record(policy)
    fieldcount(typeof(policy)) == 0 || throw(ArgumentError(
        "the first workflow slice cannot record parameterized output policy " *
        "$(typeof(policy))",
    ))
    return Dict(
        "type" => string(nameof(typeof(policy))),
        "parameters" => Dict{String,Any}(),
    )
end

function _output_request_record(request)
    clock = if isnothing(request.clock)
        Dict("mode" => "default", "dt" => 1.0, "phase" => 0.0)
    elseif request.clock isa PlantSimEngine.ClockSpec
        Dict(
            "mode" => "explicit",
            "dt" => Float64(request.clock.dt),
            "phase" => Float64(request.clock.phase),
        )
    else
        throw(ArgumentError(
            "the coffee workflow cannot record output clock $(typeof(request.clock))",
        ))
    end
    return Dict(
        "name" => string(request.name),
        "variable" => string(request.var),
        "application" => isnothing(request.application) ?
                         "auto" : string(request.application),
        "selector" => _selector_record(request.selector),
        "policy" => _policy_record(request.policy),
        "context" => isnothing(request.context) ?
                     Dict("mode" => "none") : _toml_value(request.context),
        "clock" => clock,
    )
end

function _scenario_record(scenario::Scenario)
    _validate_output_requests(scenario.output_requests)
    declaration = Dict(
        "name" => string(scenario.name),
        "horizon" => scenario.horizon,
        "seed" => scenario.seed,
        "ensemble_seeds" => scenario.ensemble_seeds,
        "reconstruct_geometry" => scenario.reconstruct_geometry,
        "inputs" => _toml_value(scenario.inputs),
        "topology_builder" => string(scenario.topology_builder),
        "application_builder" => string(scenario.application_builder),
        "environment" => Dict(
            "mode" => "absent",
            "absence_reason" => scenario.environment.reason,
        ),
        "output_requests" => _output_request_record.(scenario.output_requests),
    )
    declaration["declaration_sha256"] = _toml_sha256(declaration)
    return declaration
end

function _parameter_record(parameters::ParameterSet)
    _resolve_parameter_values(parameters)
    declarations = _parameter_declaration_record.(parameters.declarations)
    record = Dict(
        "name" => string(parameters.name),
        "resolver" => string(parameters.resolver),
        "sources" => _toml_value(parameters.sources),
        "declarations" => declarations,
        "declarations_sha256" => _toml_sha256(declarations),
    )
    record["record_sha256"] = _toml_sha256(record)
    return record
end

function _observation_record(observation::ObservationSet)
    values = _toml_value(observation.values)
    return Dict(
        "name" => string(observation.name),
        "kind" => string(observation.kind),
        "source" => observation.source,
        "source_locator_sha256" => bytes2hex(
            SHA.sha256(codeunits(observation.source)),
        ),
        "values" => values,
        "values_sha256" => _toml_sha256(values),
        "absence_reason" => isnothing(observation.absence_reason) ?
                            "none" : observation.absence_reason,
    )
end

function _git_output(path::AbstractString, arguments...)
    command = Cmd(["git", "-C", path, String.(arguments)...])
    return strip(read(pipeline(command; stderr=devnull), String))
end

function _git_bytes(path::AbstractString, arguments...)
    command = Cmd(["git", "-C", path, String.(arguments)...])
    return read(pipeline(command; stderr=devnull))
end

function _environment_file_records(root::AbstractString)
    return Dict(filename => begin
        path = joinpath(root, filename)
        isfile(path) ? Dict(
            "present" => true,
            "relative_path" => filename,
            "sha256" => file_sha256(path),
        ) : Dict("present" => false)
    end for filename in ("Project.toml", "Manifest.toml"))
end

function _project_manifest_consistency(
    project_path::AbstractString,
    manifest_path::AbstractString,
)
    isfile(project_path) || return Dict(
        "matches_project" => false,
        "reason" => "Project.toml is unavailable",
        "recorded_project_hash" => "unavailable",
        "resolved_project_hash" => "unavailable",
    )
    isfile(manifest_path) || return Dict(
        "matches_project" => false,
        "reason" => "Manifest.toml is unavailable",
        "recorded_project_hash" => "unavailable",
        "resolved_project_hash" => "unavailable",
    )
    try
        manifest = TOML.parsefile(manifest_path)
        recorded_hash = string(get(manifest, "project_hash", "unavailable"))
        resolved_hash, matches = if isdefined(Pkg.Types, :workspace_resolve_hash)
            current = Pkg.is_manifest_current(dirname(project_path))
            env = Pkg.Types.EnvCache(project_path)
            hash = string(Pkg.Types.workspace_resolve_hash(env))
            (hash, current === true && recorded_hash == hash)
        else
            project = Pkg.Types.read_project(project_path)
            hash = string(Pkg.Types.project_resolve_hash(project))
            (hash, recorded_hash == hash)
        end
        return Dict(
            "matches_project" => matches,
            "reason" => matches ?
                        "Manifest project_hash matches Project.toml" :
                        "Manifest project_hash is stale for Project.toml",
            "recorded_project_hash" => recorded_hash,
            "resolved_project_hash" => resolved_hash,
        )
    catch error_value
        return Dict(
            "matches_project" => false,
            "reason" =>
                "Project/Manifest consistency unavailable: " *
                sprint(showerror, error_value),
            "recorded_project_hash" => "unavailable",
            "resolved_project_hash" => "unavailable",
        )
    end
end

function _active_environment_record()
    expected_project = abspath(joinpath(EXAMPLE_DIR, "Project.toml"))
    active_project = Base.active_project()
    if isnothing(active_project)
        return Dict(
            "reproducible" => false,
            "reason" => "no active Julia project",
            "matches_declared_example_environment" => false,
            "project" => Dict("present" => false),
            "manifest" => Dict("present" => false),
        )
    end

    active_project = abspath(active_project)
    active_manifest = joinpath(dirname(active_project), "Manifest.toml")
    project_record = isfile(active_project) ? Dict(
        "present" => true,
        "sha256" => file_sha256(active_project),
    ) : Dict("present" => false)
    manifest_record = isfile(active_manifest) ? Dict(
        "present" => true,
        "sha256" => file_sha256(active_manifest),
    ) : Dict("present" => false)
    consistency = _project_manifest_consistency(active_project, active_manifest)
    matches = isfile(active_project) && isfile(expected_project) &&
              Base.samefile(active_project, expected_project)
    reproducible = matches && project_record["present"] && manifest_record["present"] &&
                   consistency["matches_project"]
    reason = if !matches
        "active project is not the declared examples/coffee environment"
    elseif !project_record["present"]
        "active Project.toml is unavailable"
    elseif !manifest_record["present"]
        "active Manifest.toml is unavailable"
    elseif !consistency["matches_project"]
        consistency["reason"]
    else
        "active Project.toml and Manifest.toml are a resolved declared example environment"
    end
    return Dict(
        "reproducible" => reproducible,
        "reason" => reason,
        "matches_declared_example_environment" => matches,
        "declared_project" => relpath(expected_project, REPOSITORY_ROOT),
        "project" => project_record,
        "manifest" => manifest_record,
        "project_manifest_consistency" => consistency,
    )
end

function _working_tree_record(path::AbstractString)
    try
        revision = _git_output(path, "rev-parse", "HEAD")
        occursin(r"^[0-9a-f]{40}$", revision) || error("invalid Git revision")
        diff = _git_bytes(path, "diff", "--binary", "HEAD", "--")
        tracked_paths = String.(split(
            String(_git_bytes(path, "diff", "--name-only", "-z", "HEAD", "--")),
            '\0';
            keepempty=false,
        ))
        untracked_paths = sort!(String.(split(
            String(_git_bytes(path, "ls-files", "--others", "--exclude-standard", "-z")),
            '\0';
            keepempty=false,
        )))
        untracked = [begin
            file = joinpath(path, relative_path)
            isfile(file) || error("untracked workflow dependency is not a file")
            Dict(
                "relative_path" => relative_path,
                "bytes" => filesize(file),
                "sha256" => file_sha256(file),
            )
        end for relative_path in untracked_paths]
        fingerprint_source = (
            revision=revision,
            tracked_diff_sha256=bytes2hex(SHA.sha256(diff)),
            tracked_paths=sort!(tracked_paths),
            untracked=untracked,
        )
        state = isempty(diff) && isempty(untracked) ? "clean" : "dirty"
        return Dict(
            "revision" => revision,
            "revision_kind" => "git-commit",
            "state" => state,
            "reproducible" => state == "clean",
            "reason" => state == "clean" ?
                        "exact clean Git revision" :
                        "checkout has tracked or untracked changes",
            "working_tree_sha256" => _toml_sha256(fingerprint_source),
            "tracked_diff_sha256" => fingerprint_source.tracked_diff_sha256,
            "tracked_paths" => fingerprint_source.tracked_paths,
            "untracked_files" => untracked,
        )
    catch error_value
        return Dict(
            "revision" => "unavailable",
            "state" => "unavailable",
            "reproducible" => false,
            "reason" => "Git provenance unavailable: $(sprint(showerror, error_value))",
            "working_tree_sha256" => "unavailable",
            "tracked_diff_sha256" => "unavailable",
            "tracked_paths" => String[],
            "untracked_files" => Dict{String,Any}[],
        )
    end
end

function _software_record(package::Module)
    path = pkgdir(package)
    isnothing(path) && return Dict(
        "version" => string(pkgversion(package)),
        "revision" => "unavailable",
        "state" => "unavailable",
        "reproducible" => false,
        "reason" => "package directory unavailable",
        "working_tree_sha256" => "unavailable",
        "project_files" => Dict{String,Any}(),
    )
    project_files = _environment_file_records(path)
    dependency = get(Pkg.dependencies(), Base.PkgId(package).uuid, nothing)
    source_record = if !isnothing(dependency) && dependency.is_tracking_registry &&
                       !isnothing(dependency.tree_hash)
        realpath(dependency.source) == realpath(path) || error(
            "Resolved package source differs from the loaded $(nameof(package)) source",
        )
        _registry_tree_record(path, dependency.tree_hash)
    else
        _working_tree_record(path)
    end
    record = merge(
        Dict(
            "version" => string(pkgversion(package)),
            "project_files" => project_files,
        ),
        source_record,
    )
    if !project_files["Project.toml"]["present"]
        record["reproducible"] = false
        record["reason"] = "package Project.toml is unavailable"
    end
    return record
end

function _registry_tree_record(path::AbstractString, expected_hash::AbstractString)
    occursin(r"^[0-9a-f]{40}$", expected_hash) || throw(ArgumentError(
        "Registered source must have a lowercase Git tree hash",
    ))
    actual_hash = bytes2hex(Pkg.GitTools.tree_hash(path))
    matches = actual_hash == expected_hash
    return Dict(
        "revision" => String(expected_hash),
        "revision_kind" => "git-tree-sha1",
        "observed_tree_hash" => actual_hash,
        "state" => matches ? "clean" : "dirty",
        "reproducible" => matches,
        "reason" => matches ? "installed source matches its registered Git tree" :
                    "installed source differs from its registered Git tree",
        "working_tree_sha256" => _toml_sha256((
            expected_tree_hash=String(expected_hash),
            observed_tree_hash=actual_hash,
        )),
    )
end

function _software_records()
    return Dict(
        "julia" => Dict(
            "version" => string(VERSION),
            "kernel" => string(Sys.KERNEL),
            "machine" => string(Sys.MACHINE),
            "word_size" => Sys.WORD_SIZE,
            "threads" => Threads.nthreads(),
        ),
        "AMAPSim" => _software_record(AMAPSim),
        "MultiScaleTreeGraph" => _software_record(MultiScaleTreeGraph),
        "PlantGeom" => _software_record(PlantGeom),
        "PlantSimEngine" => _software_record(PlantSimEngine),
        "active_environment" => _active_environment_record(),
        "example_environment" => _environment_file_records(EXAMPLE_DIR),
        "code" => Dict(
            "workflow" => _source_file_record(WORKFLOW_SOURCE_PATH),
            "coffee_entrypoint" => _source_file_record(COFFEE_SOURCE_PATHS.entrypoint),
            "coffee_run" => _source_file_record(COFFEE_SOURCE_PATHS.run),
            "coffee_profile" => _source_file_record(COFFEE_SOURCE_PATHS.profile),
            "coffee_traits_geometry" =>
                _source_file_record(COFFEE_SOURCE_PATHS.traits_geometry),
            "coffee_validation" => _source_file_record(COFFEE_SOURCE_PATHS.validation),
            "coffee_report" => _source_file_record(COFFEE_SOURCE_PATHS.report),
        ),
    )
end

function _software_reproducibility_problems(software)
    problems = String[]
    for package in ("AMAPSim", "MultiScaleTreeGraph", "PlantGeom", "PlantSimEngine")
        record = software[package]
        record["reproducible"] && continue
        push!(problems, string(package, ": ", record["reason"]))
    end
    environment = software["active_environment"]
    environment["reproducible"] || push!(
        problems,
        string("active_environment: ", environment["reason"]),
    )
    return problems
end

function _require_reproducible_run(problems, allow_unreproducible::Bool)
    allow_unreproducible || isempty(problems) || throw(ArgumentError(
        "the workflow refuses an unreproducible run: " * join(problems, "; ") *
        ". Commit or clean the exact package checkouts and provide record_path, " *
        "or pass allow_unreproducible=true for an explicitly marked diagnostic run.",
    ))
    return nothing
end

function _evaluate_workflow(workflow::ScientificWorkflow, runtime)
    isempty(workflow.evaluations) && throw(ArgumentError(
        "the workflow requires at least one declared evaluation",
    ))
    observation_lookup = Dict(
        observation.name => observation for observation in workflow.observations
    )
    length(observation_lookup) == length(workflow.observations) || throw(
        ArgumentError("workflow observation names must be unique"),
    )
    evaluation_names = getfield.(workflow.evaluations, :name)
    length(unique(evaluation_names)) == length(evaluation_names) || throw(
        ArgumentError("workflow evaluation names must be unique"),
    )
    records = Dict{String,Any}[]
    for evaluation in workflow.evaluations
        isempty(evaluation.observation_sets) && throw(ArgumentError(
            "evaluation $(evaluation.name) must declare an observation set or " *
            "an explicit ObservationSet absence record",
        ))
        expected_implementation, expected_callback = if evaluation.name == :rubi_s3_architecture
            (:evaluate_rubi_ensemble, _evaluate_rubi_ensemble)
        elseif evaluation.name == :geometry_invariants
            (:evaluate_geometry, _evaluate_geometry)
        else
            throw(ArgumentError(
                "workflow evaluation $(evaluation.name) is not registered",
            ))
        end
        evaluation.implementation == expected_implementation || throw(ArgumentError(
            "evaluation $(evaluation.name) must use implementation " *
            string(expected_implementation),
        ))
        evaluation.evaluate === expected_callback || throw(ArgumentError(
            "evaluation $(evaluation.name) callback does not match its registered implementation",
        ))
        all(haskey(observation_lookup, name) for name in evaluation.observation_sets) ||
            throw(ArgumentError(
                "evaluation $(evaluation.name) names an unknown observation set",
            ))
        observations = NamedTuple{evaluation.observation_sets}(
            Tuple(observation_lookup[name].values for name in evaluation.observation_sets),
        )
        value = evaluation.evaluate(runtime, observations, evaluation.criteria)
        push!(records, Dict(
            "name" => string(evaluation.name),
            "description" => evaluation.description,
            "observation_sets" => string.(evaluation.observation_sets),
            "criteria" => _toml_value(evaluation.criteria),
            "implementation" => string(evaluation.implementation),
            "implementation_source" => _source_file_record(WORKFLOW_SOURCE_PATH),
            "status" => "passed",
            "value" => _toml_value(value),
            "value_sha256" => _toml_sha256(value),
        ))
    end
    return records
end

function _collect_requested_outputs(scenario::Scenario, simulation)
    _validate_output_requests(scenario.output_requests)
    records = Dict{String,Any}()
    for request in scenario.output_requests
        records[string(request.name)] = collect(PlantSimEngine.collect_outputs(
            simulation,
            request.name;
            sink=nothing,
        ))
    end
    return records
end

function _outputs_document(outputs)
    return Dict(
        "schema_version" => 1,
        "outputs" => Dict(
            name => _toml_value(rows) for
            (name, rows) in sort!(collect(outputs); by=first)
        ),
    )
end

function _write_toml(path::AbstractString, document)
    mkpath(dirname(path))
    temporary_path, io = mktemp(dirname(path); cleanup=false)
    try
        TOML.print(io, document; sorted=true)
        close(io)
        mv(temporary_path, path; force=true)
    catch
        isopen(io) && close(io)
        isfile(temporary_path) && rm(temporary_path; force=true)
        rethrow()
    end
    return path
end

function _persist_outputs(outputs, record_path)
    summaries = [
        Dict(
            "name" => name,
            "sample_count" => length(rows),
            "content_sha256" => _toml_sha256(rows),
        ) for (name, rows) in sort!(collect(outputs); by=first)
    ]
    if isnothing(record_path)
        return (
            [Dict(
                "kind" => "retained_outputs",
                "format" => "memory_only",
                "persisted" => false,
                "outputs" => summaries,
            )],
            nothing,
        )
    end

    absolute_record_path = abspath(String(record_path))
    stem, extension = splitext(absolute_record_path)
    isempty(extension) && throw(ArgumentError(
        "workflow record paths need a .toml extension",
    ))
    lowercase(extension) == ".toml" || throw(ArgumentError(
        "workflow records and retained outputs use TOML files",
    ))
    output_path = stem * "-outputs.toml"
    _write_toml(output_path, _outputs_document(outputs))
    artifact = Dict(
        "kind" => "retained_outputs",
        "format" => "TOML",
        "persisted" => true,
        "relative_path" => relpath(output_path, dirname(absolute_record_path)),
        "bytes" => filesize(output_path),
        "sha256" => file_sha256(output_path),
        "outputs" => summaries,
    )
    return ([artifact], output_path)
end

function _run_record(
    workflow,
    evaluations,
    software,
    artifacts;
    reproducible::Bool,
    reproducibility_reason::AbstractString,
)
    scenario = _scenario_record(workflow.scenario)
    parameters = _parameter_record(workflow.parameters)
    observations = [
        _observation_record(observation) for observation in workflow.observations
    ]
    run_declaration = Dict(
        "workflow_schema_version" => WORKFLOW_SCHEMA_VERSION,
        "workflow_revision" => WORKFLOW_REVISION,
        "scenario_sha256" => scenario["declaration_sha256"],
        "parameters_sha256" => parameters["record_sha256"],
        "observation_sha256" => _toml_sha256(observations),
        "evaluation_sha256" => _toml_sha256(evaluations),
        "software_sha256" => _toml_sha256(software),
        "artifact_sha256" => _toml_sha256(artifacts),
    )
    return RunRecord(
        WORKFLOW_SCHEMA_VERSION,
        WORKFLOW_REVISION,
        first(_toml_sha256(run_declaration), 16),
        Dates.format(Dates.now(Dates.UTC), dateformat"yyyy-mm-ddTHH:MM:SS.sssZ"),
        reproducible,
        String(reproducibility_reason),
        scenario,
        parameters,
        observations,
        evaluations,
        software,
        artifacts,
    )
end

function _run_record_dict(record::RunRecord)
    return _toml_value(Dict(
        "schema_version" => record.schema_version,
        "workflow_revision" => record.workflow_revision,
        "run_id" => record.run_id,
        "created_at_utc" => record.created_at_utc,
        "reproducible" => record.reproducible,
        "reproducibility_reason" => record.reproducibility_reason,
        "scenario" => record.scenario,
        "parameters" => record.parameters,
        "observations" => record.observations,
        "evaluations" => record.evaluations,
        "software" => record.software,
        "artifacts" => record.artifacts,
    ))
end

"Write a portable workflow record without serializing the live simulation."
function write_run_record(path::AbstractString, record::RunRecord)
    return _write_toml(path, _run_record_dict(record))
end

"Execute the declared workflow and return runtime state separately from provenance."
function run_coffee_workflow(
    workflow::ScientificWorkflow=default_coffee_workflow();
    record_path=nothing,
    allow_unreproducible::Bool=false,
)
    software = _software_records()
    problems = _software_reproducibility_problems(software)
    isnothing(record_path) && push!(
        problems,
        "retained outputs were not persisted because record_path was omitted",
    )
    _require_reproducible_run(problems, allow_unreproducible)

    snapshot = _grow_workflow_snapshot(workflow)
    ensemble = ensemble_summary(
        workflow.scenario.ensemble_seeds;
        horizon=workflow.scenario.horizon,
        parameters=_resolve_parameter_values(workflow.parameters),
        validate_individuals=false,
        validate_population=false,
    )
    runtime = (; snapshot, ensemble)
    evaluations = _evaluate_workflow(workflow, runtime)
    outputs = _collect_requested_outputs(
        workflow.scenario,
        snapshot.result.simulation,
    )
    artifacts, output_path = _persist_outputs(outputs, record_path)
    reproducible = isempty(problems)
    reproducibility_reason = reproducible ?
        "all package sources match clean Git revisions or registered trees and retained outputs were persisted" :
        join(problems, "; ")
    record = _run_record(
        workflow,
        evaluations,
        software,
        artifacts;
        reproducible,
        reproducibility_reason,
    )
    written_path = isnothing(record_path) ? nothing :
                   write_run_record(String(record_path), record)
    return WorkflowRun(
        snapshot,
        ensemble,
        outputs,
        record,
        written_path,
        output_path,
    )
end

end
