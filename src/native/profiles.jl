"""
    PlantProfile

One resolved, reusable FPA-backed template and its optional organ models.
The original architecture file is referenced by path and checked by digest.
Treat these fields as read-only. Use [`with_parameter`](@ref) to make a variant.
"""
struct PlantProfile{T,M,S}
    template::T
    models::M
    shape::S
    document::Dict{String,Any}
    path::String
    source_hash::String
    registry::ModelRegistry
end

const _PROFILE_VERSION = 2
const _PROFILE_ORIGINS = ("measured", "derived", "fitted", "transferred", "assumed", "user")

function _profile_file(path, source)
    source isa String && !isempty(source) && !isabspath(source) ||
        throw(ArgumentError("architecture.source must be a relative file name"))
    base = realpath(dirname(path))
    target = joinpath(base, source)
    isfile(target) || throw(ArgumentError("Missing architecture.source file $source"))
    file = realpath(target)
    ".." in splitpath(relpath(file, base)) &&
        throw(ArgumentError("architecture.source must stay inside the profile directory"))
    return file
end

function _profile_template(t, path)
    a = _validate_toml_keys(t["architecture"], ("source", "products", "sha256"),
        "architecture"; required=("source",))
    file = _profile_file(path, a["source"])
    hash = bytes2hex(open(SHA.sha256, file))
    get(a, "sha256", hash) == hash ||
        throw(ArgumentError("architecture.sha256 does not match $(a["source"])"))
    if endswith(lowercase(file), ".axis.toml")
        haskey(a, "products") && throw(ArgumentError(
            "A workshop project already owns its products, remove architecture.products"))
        project = read_reference_axis_project(file)
        parameters, roles = project.parameters, project.product_symbols
    elseif endswith(lowercase(file), ".fpa")
        # No implicit lookup of an untracked sibling DTA.
        parameters = read_parameters(file; drawings=nothing)
        roles = get(a, "products", Dict())
        roles isa AbstractDict && all(v -> v isa String, values(roles)) ||
            throw(ArgumentError("architecture.products must map production names to roles"))
    else
        throw(ArgumentError("architecture.source must end in .fpa or .axis.toml"))
    end
    template = import_fpa(parameters; id=t["id"], species=get(t,"species",nothing),
        product_symbols=roles, warn_on_neutral_categories=false)
    return template, hash
end

function _profile_models(t, registry, template)
    haskey(t,"organs") || return NamedTuple(), nothing
    organs = _validate_toml_keys(t["organs"], unique(String.(values(_PROFILE_ORGANS))),
        "organs"; required=())
    # A purely developmental rule can be used without a geometry palette.
    development_only(slots) = slots isa AbstractDict && !isempty(slots) &&
                              all(k -> k in ("branching","growth"), keys(slots))
    bare = length(organs)==1 && haskey(organs,"Axis") && development_only(organs["Axis"])
    if !bare
        haskey(organs,"Leaf") || throw(ArgumentError("organs requires Leaf"))
        any(p -> p.organ_symbol === :Leaf || :Leaf in values(p.by_initial_age),
            template.parameters.lateral_productions) ||
            throw(ArgumentError("organs.Leaf requires a Leaf production in the architecture"))
    end
    for (name, slots) in organs
        allowed = [String(k) for (k,v) in pairs(_PROFILE_ORGANS) if String(v)==name]
        required = if name=="Leaf"
            ("shape",)
        elseif name=="Internode"
            # Grass culms and palm establishment are alternative models.
            length(slots)==1 || throw(ArgumentError("Choose one Internode model"))
            ()
        elseif name=="Axis"
            development_only(slots) ? () : ("branch",)
        else
            allowed
        end
        _validate_toml_keys(slots, allowed, "organs.$name"; required)
    end
    shape = nothing
    rows = Pair{Symbol,Any}[]
    for (slot,owner) in pairs(_PROFILE_ORGANS)
        organ = String(owner)
        haskey(organs,organ) && haskey(organs[organ],String(slot)) || continue
        table = organs[organ][String(slot)]
        context = "organs.$organ.$slot"
        table isa AbstractDict && haskey(table,"model") ||
            throw(ArgumentError("$context.model is required"))
        values = filter(p -> first(p) != "model", table)
        instance = _construct_registered_model(registry, table["model"], values,
            AbstractProfileModel{slot}, context)
        slot === :shape && (shape = instance)
        record = _registered_model_record(registry, instance, context)
        for (k,v) in pairs(record.parameters)
            v isa Real && !isfinite(v) && throw(ArgumentError("$context.$k must be finite"))
        end
        push!(rows, slot => record.parameters)
    end
    models = (; rows...)
    if haskey(models, :branching)
        _check_bearer_rule(BearerBranching(; models.branching...), template.parameters)
    end
    if haskey(models, :growth)
        g = AxisGrowth(; models.growth...)
        iszero(g.branch_response) || haskey(models,:branching) ||
            throw(ArgumentError("branch_response requires an Axis branching rule"))
        blade = !iszero(g.blade_response) || !iszero(g.blade_log_sd) || !iszero(g.blade_elasticity)
        !blade || (haskey(models,:branch) && haskey(models,:surface) &&
            haskey(models.shape,:blade_length_cm)) ||
            throw(ArgumentError("Blade responses require a woody profile with ExpandingBlade"))
    end
    bare || _check_profile_models(Base.structdiff(models, NamedTuple{(:branching,:growth)}), shape)
    if haskey(models,:leader)
        i = models.leader.relay_production
        prod = template.parameters.lateral_productions
        i in eachindex(prod) && prod[i].organ_symbol === :Internode &&
            all(pair -> last(pair)===:Internode,prod[i].by_initial_age) ||
            throw(ArgumentError("relay_production must select an internode-producing lateral rule"))
    end
    return models, shape
end

function _profile_document(document, path, registry)
    _validate_toml_keys(document, ("format","schema_version","templates"), "profile")
    document["format"] == _NATIVE_SCENE_FORMAT && document["schema_version"] === _PROFILE_VERSION ||
        throw(ArgumentError("Expected AMAPSim.native_scene schema_version = 2 (one profile)"))
    templates = document["templates"]
    templates isa Vector && length(templates) == 1 ||
        throw(ArgumentError("A profile requires exactly one [[templates]] record"))
    t = _validate_toml_keys(only(templates),
        ("id","species","architecture","organs","provenance"), "template"; required=("id","architecture"))
    template, hash = _profile_template(t, path)
    models, shape = _profile_models(t, registry, template)
    fields = [String(k) for params in models for k in keys(params)]
    allunique(fields) || throw(ArgumentError("Profile parameters must have unique names"))
    provenance = _validate_toml_keys(get(t,"provenance",Dict()), fields,
        "template.provenance"; required=())
    for (name, entry) in provenance
        _validate_toml_keys(entry, ("origin","source"), "provenance.$name")
        entry["origin"] in _PROFILE_ORIGINS ||
            throw(ArgumentError("provenance.$name.origin must be one of $_PROFILE_ORIGINS"))
        entry["source"] isa String && !isempty(strip(entry["source"])) ||
            throw(ArgumentError("provenance.$name.source requires a nonempty string"))
    end
    return PlantProfile(template, models, shape, document, path, hash, registry)
end

"""
    read_profile(path; registry=profile_registry())
    read_profile(io; source, registry=profile_registry())

Resolve one local profile and validate its declarations without growing a plant.
The source is a profile file name, used as the base for relative paths.
"""
function read_profile(io::IO; source::AbstractString, registry=profile_registry())
    return _profile_document(TOML.parse(read(io, String)), abspath(source), registry)
end
read_profile(path::AbstractString; registry=profile_registry()) =
    open(io -> read_profile(io; source=path, registry), path)

"""Validate a profile including the referenced FPA or workshop. Throws on failure."""
function validate_profile(path::AbstractString; kwargs...)
    read_profile(path; kwargs...)
    return true
end

"""Inspect models, effective values, units and provenance without simulating."""
function inspect_profile(p::PlantProfile)
    t = only(p.document["templates"])
    prov = get(t, "provenance", Dict())
    template = p.template
    a = template.parameters
    roles = [(index=i, name=v.name, role=String(v.organ_symbol))
        for (i,v) in enumerate(a.lateral_productions)]
    architecture = (source=t["architecture"]["source"], sha256=p.source_hash,
        fpa_sha256=a.source.sha256, products=roles)
    rows = NamedTuple[]
    for (slot, params) in pairs(p.models)
        organ = String(_PROFILE_ORGANS[slot])
        data = t["organs"][organ][String(slot)]
        model = data["model"]
        schema = p.registry.entries[_model_reference(model)].parameters
        for (key, value) in pairs(params)
            path = "organs.$organ.$slot.$key"
            meta = get(prov, String(key), nothing)
            origin = isnothing(meta) ? "unspecified" : meta["origin"]
            source = isnothing(meta) ? "" : meta["source"]
            spec = schema[key]
            push!(rows, (; path, value=deepcopy(value), spec.unit, origin, source,
                spec.description, model, defaulted=!haskey(data,String(key))))
        end
    end
    return (; template.id, template.species, architecture, parameters=rows)
end
inspect_profile(path::AbstractString; kwargs...) = inspect_profile(read_profile(path; kwargs...))

"""
    with_parameter(profile, path, value; origin="user", source="Julia")

Validate an independent variant. Editing invalidates the old scientific claim
for this field. Paths are the exact keys reported by [`inspect_profile`](@ref).
"""
function with_parameter(p::PlantProfile, path::AbstractString, value;
    origin="user", source="Julia")
    any(row -> row.path == path, inspect_profile(p).parameters) ||
        throw(ArgumentError("Unknown parameter $path"))
    doc = deepcopy(p.document)
    t = only(doc["templates"])
    _, organ, slot, key = split(path, '.')
    t["organs"][organ][slot][key] = value isa Symbol ? String(value) : deepcopy(value)
    get!(t, "provenance", Dict{String,Any}())[key] =
        Dict("origin"=>String(origin), "source"=>String(source))
    t["architecture"]["sha256"] = p.source_hash
    return _profile_document(doc, p.path, p.registry)
end

"""Save the profile deterministically, pinning the architecture without rewriting it."""
function write_profile(io::IO, p::PlantProfile)
    doc = deepcopy(p.document)
    only(doc["templates"])["architecture"]["sha256"] = p.source_hash
    TOML.print(io, doc; sorted=true)
    return io
end
function write_profile(path::AbstractString, p::PlantProfile; overwrite=false)
    dest = abspath(path)
    arch = _profile_file(dest, only(p.document["templates"])["architecture"]["source"])
    ispath(dest) && samefile(dest, arch) && throw(ArgumentError("Cannot replace the architecture"))
    bytes2hex(open(SHA.sha256,arch)) == p.source_hash ||
        throw(ArgumentError("Copy the unchanged architecture alongside the profile before saving"))
    ispath(dest) && !overwrite && throw(ArgumentError("Profile already exists: $dest"))
    mktemp(dirname(dest)) do tmp, io
        write_profile(io,p)
        close(io)
        mv(tmp, dest; force=overwrite)
    end
    return dest
end

"""A generated plant and the profile for reconstructing its geometry."""
mutable struct ProfiledPlant{P,R}
    const profile::P
    const result::R
    frame::Union{Nothing,AMAPSimTopology}
    frame_step::Int
end
ProfiledPlant(profile, result, frame) = ProfiledPlant(profile, result, frame, -1)

const _SignalRecord = @NamedTuple{time::Float64, axis_id::Int, value::Union{Nothing,Float64}}

"""Return a copy of explicit signal updates in order of application."""
function axis_signal_table(p::ProfiledPlant)
    attrs = MultiScaleTreeGraph.node_attributes(p.result.topology.plant)
    copy(get(attrs, :AxisSignalLog, _SignalRecord[]))
end

"""
    AMAPSim.set_axis_signal!(plant::ProfiledPlant, axis_id, value)

Use a dimensionless external input for future decisions on an existing axis.
It replaces the latent signal for enabled responses until the next update.
Zero is an explicit neutral input. A zero branch_response leaves branching
unchanged. Pass `nothing` to restore the profile fallback. This does not
retime events already scheduled or resize previously emitted internodes.
"""
function set_axis_signal!(p::ProfiledPlant, axis_id::Integer, value::Union{Nothing,Real})
    root = p.result.topology.plant
    status = PlantSimEngine.model_status(p.result.model, root)
    axis_id isa Bool && throw(ArgumentError("Expected an axis ID"))
    0 < axis_id <= typemax(Int) || throw(ArgumentError("Unknown axis ID $axis_id"))
    # A coupling can update many axes per step. Reuse the runtime index.
    axis = _registered_node(p.result.model, UInt64(axis_id))
    !isnothing(axis) && symbol(axis) === :Axis ||
        throw(ArgumentError("Unknown axis ID $axis_id"))
    g = _axis_growth(status, axis)
    isnothing(g) && throw(ArgumentError("No matching axis growth rule"))
    if !isnothing(value)
        value isa Bool && throw(ArgumentError("Expected a finite signal"))
        value = Float64(value)
        isfinite(value) && isfinite(g.branch_response * value) ||
            throw(ArgumentError("Expected a finite signal and response"))
        for slope in (g.rate_response, g.length_response, g.blade_response)
            _growth_multiplier(slope, value)
        end
    end
    row = _SignalRecord((status.development_time, axis_id, value))
    if !haskey(MultiScaleTreeGraph.node_attributes(root), :AxisSignalLog)
        root[:AxisSignalLog] = _SignalRecord[]
    end
    axis[:AxisGrowthSignal] = value
    push!(root[:AxisSignalLog], row)
    p.frame = nothing
    return row
end

function generate_plant(p::PlantProfile; stage=0, seed=1, position=(0.,0.,0.), kwargs...)
    haskey(kwargs,:product_symbols) &&
        throw(ArgumentError("The profile already declares its product roles"))
    haskey(kwargs,:branching) &&
        throw(ArgumentError("Declare the branching rule on the profile"))
    branching = haskey(p.models,:branching) ? BearerBranching(; p.models.branching...) : nothing
    haskey(kwargs,:axis_growth) &&
        throw(ArgumentError("Declare the axis growth rule on the profile"))
    axis_growth = haskey(p.models,:growth) ? AxisGrowth(; p.models.growth...) : nothing
    if haskey(p.models,:management) && p.models.management.cuts_enabled && _generation_stage(stage)>0
        initial = generate_plant(p.template.parameters; stage=0, seed, position, branching, axis_growth, kwargs...)
        result = GeneratedPlant(initial.parameters, initial.topology, initial.model,
                                initial.simulation, Int(stage), initial.seed)
        return advance_to!(ProfiledPlant(p,result,nothing),stage)
    end
    result = generate_plant(p.template.parameters; stage, seed, position, branching, axis_growth, kwargs...)
    return ProfiledPlant(p, result, nothing)
end

"""
    with_parameter(plant::ProfiledPlant, path, value; kwargs...)

Make a variant of the current view, sharing the botanical simulation and
its random state. No development step is taken. Advancing either variant
advances the shared simulation. Create independent plants for feedback studies.
"""
function with_parameter(p::ProfiledPlant, path, value; kwargs...)
    startswith(path,"organs.Axis.growth.") &&
        throw(ArgumentError("Change axis growth on the profile and generate an independent plant"))
    startswith(path,"organs.Axis.branching.") &&
        throw(ArgumentError("Change branching on the profile and generate an independent plant"))
    startswith(path,"organs.Axis.management.") &&
        throw(ArgumentError("Change management on the profile and generate an independent plant"))
    return ProfiledPlant(with_parameter(p.profile, path, value; kwargs...), p.result, nothing)
end

"""
    advance_to!(plant::ProfiledPlant, time)

Advance the shared AMAPSim simulation. Reflect integer horizons in the
legacy MTG Stage attribute. A fractional time has no exact legacy stage.
The original generation request remains available as `plant.result.requested_stage`.
"""
function advance_to!(plant::ProfiledPlant, time)
    plant.frame = nothing
    haskey(plant.profile.models,:management) && _scheduled_cuts!(plant,time)
    advance_to!(plant.result.simulation, time)
    root = plant.result.topology.plant
    t = PlantSimEngine.model_status(plant.result.model, root).development_time
    root[:Stage] = isinteger(t) && t < typemax(Int) ? Int(t) : nothing
    return plant
end
event_table(p::ProfiledPlant) = event_table(p.result)
snapshot_table(p::ProfiledPlant; kwargs...) = snapshot_table(p.result; kwargs...)
summary_table(p::ProfiledPlant) = summary_table(p.result)
topology_signature(p::ProfiledPlant) = topology_signature(p.result)
function run_manifest(p::ProfiledPlant; outputs=(), include_geometry=false,
    include_lateral_geometry=false, include_mesh_summary=false)
    !include_geometry && (include_lateral_geometry || include_mesh_summary) &&
        throw(ArgumentError("Geometry details require include_geometry=true"))
    manifest = run_manifest(p.result; outputs)
    if include_geometry
        root = _current_frame(p).plant
        projection = _legacy_mtg_export_projection(root)
        only(manifest["plants"])["geometry"] = _manifest_geometry(
            root, projection.element_ids; include_lateral_geometry, include_mesh_summary)
    end
    buffer = IOBuffer()
    write_profile(buffer, p.profile)
    manifest["profile"] = TOML.parse(String(take!(buffer)))
    return manifest
end
