# Private host-only witness preparation. All scientific scenes are freshly
# constructed by the same maintained fixture; no future object is fabricated.
include(joinpath(pkgdir(PSE), "test", "integration", "native_preparation.jl"))
using .NativePreparation
const DECLARED_IDS = Union{F.PlantId,F.OrganId}

function closed_fixture(config)
    fixture = F.construct(config)
    F.admission(fixture)
    return merge(fixture, (; model=close_registry(fixture.model, DECLARED_IDS)))
end

function witness_records(simulation, fixture, config)
    io = IOBuffer()
    emit_ordinary(io, simulation, fixture, config)
    return take!(io)
end

function check_real_trajectory!(simulation, fixture, config, reference; observe=(_ -> nothing))
    for tick in 0:config.steps
        tick > 0 && PSE.step!(simulation)
        witness_records(simulation, fixture, config) == reference[tick + 1] ||
            error("AMAP scientific records changed at real checkpoint $tick.")
        observe(simulation)
    end
    F.verify_sources(config)
    work = F.work(simulation, fixture)
    isempty(work.newborn_ids) && error("The real AMAP trajectory emitted no new organs.")
    all(id -> PSE.ObjectId(id) isa F.OrganId, work.newborn_ids) ||
        error("The actual newborn identity is outside the declared domain.")
    return nothing
end

function prepare_finite_case(config)
    baseline_fixture = F.construct(config)
    F.admission(baseline_fixture)
    baseline = F.prepare_baseline(baseline_fixture, config)
    application_ids = Tuple(application.id for application in baseline.compiled.applications)
    length(unique(application_ids)) == length(application_ids) || error("Duplicate actual applications.")
    all(isempty, values(baseline.compiled.scenario_plan.call_owners)) ||
        error("This witness must explicitly collect manual call groups if any appear.")
    reference = Vector{UInt8}[]
    for tick in 0:config.steps
        tick > 0 && PSE.step!(baseline)
        push!(reference, witness_records(baseline, baseline_fixture, config))
    end
    F.verify_sources(config)

    observed = RuntimeTypes()
    input_trace = InputTrace(observed)
    environment = PSE._collecting_environment_binding_schema()
    recording_fixture = closed_fixture(config)
    recording = PSE._prepare_simulation!(recording_fixture.model;
        steps=0, outputs=config.outputs, constants=recording_fixture.constants,
        environment_schema=environment, input_binding_storage=input_trace,
        status_view_schema=observed)
    check_real_trajectory!(recording, recording_fixture, config, reference)
    isempty(input_trace) || error("The input storage prototype was mutated.")
    all(T -> isconcretetype(T) && T <: PSE.CompiledModelInputBinding, observed.inputs) ||
        error("Invalid observed input-binding type.")
    prototype = Vector{Union{observed.inputs...}}()
    schema = PSE.CompiledMetadataTable(NamedTuple{application_ids}(map(application_ids) do id
        haskey(observed.views, id) || error("No real status-view witness for application $id.")
        types = observed.views[id]
        isempty(types) && error("Empty real status-view evidence for application $id.")
        all(T -> isconcretetype(T) && T <: PSE.CompiledModelStatusView, types) ||
            error("Invalid actual status-view type.")
        Vector{Union{types...}}()
    end))
    environment = PSE._freeze_environment_binding_schema(environment)
    function prepare_fresh()
        fixture = closed_fixture(config)
        simulation = PSE._prepare_simulation!(fixture.model;
            steps=0, outputs=config.outputs, constants=fixture.constants,
            environment_schema=environment, input_binding_storage=prototype,
            status_view_schema=schema)
        return (; fixture, simulation)
    end
    finite = prepare_fresh()
    batches = Dict(id => DataType[] for id in application_ids)
    function observe_batches(sim)
        sim.compiled.input_bindings isa Vector{eltype(prototype)} || error("Lost finite input owner.")
        sim.compiled.status_view_schema === schema || error("Lost finite view owner.")
        for group in sim.execution_plan.groups, batch in group.batches
            id = batch.application.id
            haskey(batches, id) || error("Unexpected application in actual execution group.")
            remember!(batches[id], typeof(batch))
        end
    end
    check_real_trajectory!(finite.simulation, finite.fixture, config, reference;
        observe=observe_batches)
    schemas = NamedTuple{application_ids}(map(id -> batch_schema(batches[id]), application_ids))
    fresh = prepare_fresh()
    initial_objects = collect(PSE.model_objects(fresh.fixture.model))
    statuses = [PSE.model_status(fresh.fixture.model, object.id) for object in initial_objects]
    references = [[(name,PSE.refvalue(status,name)) for name in propertynames(status)]
        for status in statuses]
    simulation = PSE._prepare_execution_batch_schemas(fresh.simulation, schemas)
    PSE.current_step(simulation) == 0 || error("The payload was advanced during preparation.")
    witness_records(simulation, fresh.fixture, config) == first(reference) ||
        error("Finite batch installation changed the real T0 records.")
    for (object,status,refs) in zip(initial_objects,statuses,references)
        PSE.model_object(fresh.fixture.model,object.id) === object || error("Facade identity changed.")
        PSE.model_status(fresh.fixture.model,object.id) === status || error("Status identity changed.")
        all(pair -> PSE.refvalue(status,first(pair)) === last(pair), refs) ||
            error("Canonical Ref identity changed.")
    end
    return (; fixture=fresh.fixture, simulation)
end
