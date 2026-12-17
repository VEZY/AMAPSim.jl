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

using TOML

function _reference_case(case)
    root = joinpath(@__DIR__, "reference_cases")
    forcing = TOML.parsefile(joinpath(root, case.label * ".case.toml"))
    rows = map(eachline(joinpath(root, case.label * ".samples"))) do line
        fields = split(line)
        length(fields) == 5 || error("Invalid maintained reference row.")
        (step=parse(Int,fields[1]), bytes=parse(Int,fields[2]), sha256=String(fields[3]),
            canonical_bytes=parse(Int,fields[4]), canonical_sha256=String(fields[5]))
    end
    length(rows) == case.steps + 1 && all(row.step == i-1 for (i,row) in enumerate(rows)) ||
        error("Incomplete maintained reference trajectory.")
    return (; forcing, rows)
end
const _OFFICIAL_CASE_RECORDS = Dict(case.label => _reference_case(case)
    for case in values(MATRIX_CASES))

function _official_reference(config)
    profile = basename(config.input)
    label = profile == "merisier.fpa" ? "merisier" :
        "branch46-" * string(config.nplants) * "-" * String(config.outputs)
    haskey(_OFFICIAL_CASE_RECORDS,label) || error("Unobserved authored qualification case.")
    reference = _OFFICIAL_CASE_RECORDS[label]
    forcing = reference.forcing
    (config.nplants,config.steps,String(config.outputs),config.increment,string(config.seed),profile,config.input_sha256) ==
        (forcing["nplants"],forcing["steps"],forcing["outputs"],forcing["increment"],forcing["seed"],forcing["profile"],forcing["input_sha256"]) ||
        error("Authored case differs from the maintained reference forcing.")
    return reference
end

function witness_records(simulation, fixture, config)
    io = IOBuffer()
    emit_ordinary(io, simulation, fixture, config)
    bytes = take!(io)
    expected = _official_reference(config).rows[PSE.current_step(simulation) + 1]
    (length(bytes), bytes2hex(F.sha256(bytes))) == (expected.bytes,expected.sha256) ||
        error("Private AMAP adapter changed the official scientific checkpoint.")
    canonical = IOBuffer()
    F.Bench.value_bytes!(canonical,F.fingerprint(simulation,fixture; snapshot_v2=true))
    canonical_bytes = take!(canonical)
    (length(canonical_bytes),bytes2hex(F.sha256(canonical_bytes))) ==
        (expected.canonical_bytes,expected.canonical_sha256) ||
        error("AMAP labels, status types or retained streams differ from the maintained reference.")
    return bytes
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

function observe_geometry_types!(types, model)
    for object in values(model.registry.objects)
        T = typeof(PSE.geometry(object))
        T in types || push!(types, T)
    end
    return nothing
end

geometry_float64(value::AbstractFloat) = Float64(value)
geometry_float64(value::Tuple) = map(geometry_float64, value)
geometry_float64(value::NamedTuple) =
    NamedTuple{keys(value)}(map(geometry_float64, values(value)))
geometry_float64(value) = value

function check_geometry_admission!(simulation, fixture, config)
    adapter = F.Adapter
    source_model = fixture.model
    for plant_id in fixture.plant_ids
        original_state = adapter.native_state(source_model, plant_id)
        isempty(original_state.registered) && continue
        id = first(values(original_state.registered))
        original_geometry = PSE.geometry(PSE.model_object(source_model, id))
        original_geometry isa NamedTuple && hasproperty(original_geometry, :length) || continue
        source_record = witness_records(simulation, fixture, config)
        source_generation = source_model.lifecycle_delta.mutation_generation
        source_objects = collect(values(source_model.registry.objects))
        target = deepcopy(source_model)
        state = adapter.native_state(target, plant_id)
        state !== original_state && state.native.plant !== original_state.native.plant ||
            error("The geometry control must own an independent native state.")
        state.registered !== original_state.registered || error("The geometry control shares its ID table.")
        all(object -> PSE.model_object(target, object.id) !== object, source_objects) ||
            error("The geometry control shares an object facade.")

        equal64 = geometry_float64(original_geometry)
        typeof(equal64) !== typeof(original_geometry) && isequal(equal64, original_geometry) ||
            error("The cross-type geometry control is not equal.")
        types = unique!(DataType[Nothing, typeof(original_geometry), typeof(equal64)])
        witness = Tuple{types...}
        PSE.update_geometry!(target, id, equal64)
        for schema in (nothing, Val(witness))
            before = length(target.lifecycle_delta.moved)
            generation = target.lifecycle_delta.mutation_generation
            adapter._synchronize!(target, state, PSE.register_object!, nothing, schema)
            length(target.lifecycle_delta.moved) == before &&
                target.lifecycle_delta.mutation_generation == generation ||
                error("Equal Float64/Float32 geometry caused an invalidation.")
            PSE.geometry(PSE.model_object(target, id)) === equal64 ||
                error("An equal geometry was replaced.")
        end

        changed64 = merge(equal64, (length=equal64.length + 1.0,))
        !isequal(changed64, original_geometry) || error("The changed geometry control is equal.")
        for schema in (nothing, Val(witness))
            PSE.update_geometry!(target, id, changed64)
            before = length(target.lifecycle_delta.moved)
            generation = target.lifecycle_delta.mutation_generation
            adapter._synchronize!(target, state, PSE.register_object!, nothing, schema)
            length(target.lifecycle_delta.moved) == before + 1 &&
                target.lifecycle_delta.mutation_generation == generation + 1 ||
                error("A changed geometry did not invalidate exactly once.")
            target.environment_bindings_dirty || error("Changed geometry left environment bindings clean.")
            event = last(target.lifecycle_delta.moved)
            event.object_id == id && isequal(event.old_geometry, changed64) &&
                isequal(event.new_geometry, original_geometry) ||
                error("The geometry invalidation changed its event payload.")
        end
        witness_records(simulation, fixture, config) == source_record &&
            source_model.lifecycle_delta.mutation_generation == source_generation ||
            error("The detached geometry control changed the scientific trajectory.")
        return (types=types, equal_cross_type=true, equal_invalidations=0,
            ordinary_changed_invalidations=1, admitted_changed_invalidations=1,
            original_trajectory_untouched=true)
    end
    return nothing
end

function prepare_geometry_domain(config)
    baseline_fixture = F.construct(config)
    F.admission(baseline_fixture)
    baseline = F.prepare_baseline(baseline_fixture, config)
    application_ids = Tuple(application.id for application in baseline.compiled.applications)
    length(unique(application_ids)) == length(application_ids) || error("Duplicate actual applications.")
    all(isempty, values(baseline.compiled.scenario_plan.call_owners)) ||
        error("This witness must explicitly collect manual call groups if any appear.")
    reference = Vector{UInt8}[]
    geometry_types = DataType[]
    geometry_check = nothing
    for tick in 0:config.steps
        tick > 0 && PSE.step!(baseline)
        push!(reference, witness_records(baseline, baseline_fixture, config))
        observe_geometry_types!(geometry_types, baseline_fixture.model)
        if isnothing(geometry_check)
            geometry_check = check_geometry_admission!(baseline, baseline_fixture, config)
            if !isnothing(geometry_check)
                for T in geometry_check.types
                    T in geometry_types || push!(geometry_types, T)
                end
            end
        end
    end
    isnothing(geometry_check) && error("No real native organ was available for the geometry control.")
    F.verify_sources(config)
    return (reference=reference, application_ids=application_ids,
        geometry_types=Tuple{geometry_types...}, geometry_check=geometry_check)
end


function prepare_finite_case(config, evidence)
    application_ids = evidence.application_ids
    reference = evidence.reference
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
    prototype = PSE._prepared_input_bindings(
        length(recording.compiled.scenario_plan.input_plans), observed.inputs)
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
        sim.compiled.input_bindings.family_by_slot === prototype.family_by_slot ||
            error("Lost prepared input slots.")
        isempty(prototype) || error("The prepared input prototype was mutated.")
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
