function _workshop_index(key)
    index = tryparse(Int, key)
    !isnothing(index) && index >= 1 && string(index) == key ||
        throw(ArgumentError("Invalid workshop index $(repr(key))."))
    return index
end

function _workshop_role(value)
    value isa AbstractString && Base.isidentifier(value) ||
        throw(ArgumentError("A botanical role must be a Julia identifier."))
    return _normalized_organ_symbol(value)
end

function _workshop_reference_columns(indices)
    indices isa AbstractVector || throw(ArgumentError("Reference-axis columns must be an array of curve indices."))
    all(i -> i isa Integer && !(i isa Bool) &&
        any(s -> s.index == i && s.kind == :curve, LEGACY_AXIS_SPECS), indices) ||
        throw(ArgumentError("Each reference-axis column must identify a one-dimensional axis curve."))
    allunique(indices) || throw(ArgumentError("Reference-axis columns must be unique."))
    return Int[i for i in indices]
end

function _read_reference_axis_project(io::IO)
    data = TOML.parse(read(io, String))
    version = get(data, "version", nothing)
    get(data, "format", nothing) == "AMAPSim.reference-axis" && version isa Int &&
        version == 2 || throw(ArgumentError(
            "Expected a version 2 workshop project (.axis.toml) created with Save project. " *
            "Use scene_editor for native scene TOML.",
        ))
    filename, hex = get(data, "filename", nothing), get(data, "fpa_hex", nothing)
    filename isa String && hex isa String || throw(ArgumentError("Missing FPA filename or content."))
    bytes = hex2bytes(hex)
    parameters = read_parameters(IOBuffer(bytes); source=filename)
    labels = get(data, "labels", nothing)
    labels isa AbstractDict || throw(ArgumentError("Missing physiological-age labels."))
    age_labels = Dict{Int,String}()
    for (key, name) in labels
        i = _workshop_index(key)
        name isa String && !occursin(r"[\r\n]", name) || throw(ArgumentError("Invalid age label $key."))
        isempty(strip(name)) || (age_labels[i] = strip(name))
    end
    product_symbols = Dict{Int,Symbol}()
    roles = get(data, "product_symbols", nothing)
    roles isa AbstractDict || throw(ArgumentError("Missing product_symbols table."))
    for (key,value) in roles
        i = _workshop_index(key)
        checkbounds(Bool, parameters.lateral_productions, i) ||
            throw(ArgumentError("Unknown lateral production $key."))
        product_symbols[i] = _workshop_role(value)
    end
    reference_columns = haskey(data, "reference_columns") ? _workshop_reference_columns(data["reference_columns"]) : nothing
    mode = get(data, "metamorphosis_mode", nothing)
    backup = get(data, "semi_markov_backup", nothing)
    mode in (nothing, "simple", "semi_markov") || throw(ArgumentError("Unknown workshop metamorphosis mode."))
    isnothing(backup) || (mode == "simple" && backup isa String) ||
        throw(ArgumentError("Invalid archived semi-Markov calibration."))
    return (; bytes, filename, parameters, age_labels, product_symbols, reference_columns, cfg_header=get(data,"cfg_header",ones(Int,16)), calibration_columns=get(data,"calibration_columns",nothing),
        simple_productions=get(data,"simple_productions",Int[]),
        branch_states=get(data,"branch_states",[]),
        disabled_mechanisms=get(data,"disabled_mechanisms",[]),
        disabled_production_zones=get(data,"disabled_production_zones",[]),
        disabled_cfg_zones=get(data,"disabled_cfg_zones",[]),
        calibration_fpa_hex=get(data,"calibration_fpa_hex",nothing), disabled_branch_sections=get(data,"disabled_branch_sections",String[]),
        metamorphosis_mode=mode, semi_markov_backup=backup,
        organ_appearances=get(data, "organ_appearances", Dict()),
        drawing_profile=get(data, "drawing_profile", nothing),
        drawing_header=get(data, "drawing_header", nothing), drawing_name=get(data, "drawing_name", "FPA drawing library"))
end

"""
    read_reference_axis_project(path)
    read_reference_axis_project(io)

Read a version 2 workshop `.axis.toml` file for a Julia simulation. Returns a named tuple
with the FPA `parameters`, `age_labels`, and `product_symbols`, a dictionary
mapping one-based lateral-production indices to explicit botanical roles.
Use `generate_plant(project.parameters; stage=2, project.product_symbols)`
for a typed MTG or pass the dictionary to the native PlantSimEngine adapter with
`NativePlant(id, project.parameters; project.product_symbols)`. Projects
without role assignments return an empty dictionary. Reading a project only
requires AMAPSim.
"""
function read_reference_axis_project(io::IO)
    record = _read_reference_axis_project(io)
    return (; record.parameters, record.age_labels, record.product_symbols)
end
read_reference_axis_project(path::AbstractString) = open(read_reference_axis_project, path)
