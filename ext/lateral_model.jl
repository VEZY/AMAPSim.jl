# FPA model flags address a whole lateral production, across both zones.
# RamifEngineAMAP.cpp reads bit 0 for delayed AND traumatic branching, bit 1
# for immediate branching and bit 2 for cycle-delayed branching. AmapSimEdit's
# form labels the third and fourth fields differently. Retain the fourth field.
const _LATERAL_MODEL_SLOTS = (delayed=1, immediate=2, traumatic=1, cycle_delayed=3)

function _lateral_model_slot(fate::Symbol)
    haskey(_LATERAL_MODEL_SLOTS, fate) || throw(ArgumentError("Unknown lateral fate $fate."))
    return _LATERAL_MODEL_SLOTS[fate]
end

function _lateral_rules(group::Symbol)
    group === :global && return AMAPSim.LEGACY_LATERAL_GLOBAL_SPECS
    _lateral_model_slot(group)
    return filter(s -> startswith(String(s.name), string(group, '_')), AMAPSim.LEGACY_ZONE_SPECS)
end

function _lateral_parameter(draft, production::Int, zone::Int, name::Symbol)
    lateral = draft.parameters.lateral_productions[production]
    haskey(lateral.global_parameters, name) && return lateral.global_parameters[name]
    zone in eachindex(lateral.zones) || throw(ArgumentError("Choose production zone 1 or 2."))
    return lateral.zones[zone].branching[name]
end

function _lateral_law(draft, index)
    index > AMAPSim.LEGACY_BASE_PARAMETER_COUNT ||
        throw(ArgumentError("Choose a lateral-production law."))
    return AMAPSim.parameter_by_legacy_index(draft.parameters, index)
end

# FPA surface header: outer mode, number of age levels. Each age level:
# age, unused source value, positional interpolation, knot count, (rank,value)…
function _surface_level_tokens(surface, level::Int)
    first_token = 3
    for previous in 1:(level-1)
        first_token += 4 + 2 * length(surface.curves[previous].positions)
    end
    n = length(surface.curves[level].positions)
    return first_token:(first_token + 3 + 2*n)
end

function _surface_age_level(surface, age)
    age >= 1 || throw(ArgumentError("FPA physiological ages start at 1."))
    return searchsorted(surface.physiological_ages, age-1)
end

function _surface_existing_level(surface, age)
    levels = _surface_age_level(surface, age)
    isempty(levels) && throw(ArgumentError("No control slice at age $age."))
    return only(levels)
end

function _surface_curve_tokens(spans, surface, level)
    level_tokens = _surface_level_tokens(surface, level)
    return @view spans[first(level_tokens)+2:last(level_tokens)]
end

function _lateral_set_point(draft::AxisDraft, index::Int, age::Int, rank::Union{Nothing,Int}, value::Real)
    law = _lateral_law(draft, index)
    if law isa AMAPSim.ParameterCurve
        isnothing(rank) || throw(ArgumentError("A production-wide law takes only an age coordinate."))
        return _set_curve_point(draft, index, law, _axis_token_ranges(draft.bytes, law), age, value)
    end
    isnothing(rank) && throw(ArgumentError("Select an FPA position of at least 1."))
    return _surface_set_point(draft, law, age, rank, value)
end

function _surface_set_point(draft, law::AMAPSim.ParameterSurface, age::Int, rank::Int, value::Real)
    index = law.provenance.legacy_index
    spans = _axis_token_ranges(draft.bytes, law)
    rank >= 1 || throw(ArgumentError("Select an FPA position of at least 1."))
    levels = _surface_age_level(law, age)
    j = first(levels)
    if !isempty(levels)
        return _set_curve_point(draft, index, law.curves[j], _surface_curve_tokens(spans, law, j), rank, value)
    end
    isfinite(value) || throw(ArgumentError("The control point value must be finite."))
    # AmapSimEdit's Nape::addData creates an empty, previous-step positional
    # curve for a new age, then inserts the entered rank/value as its first knot.
    new_level = "$age 0 0 1 $rank $(Float64(value))"
    if j <= length(law.curves)
        offset = first(spans[first(_surface_level_tokens(law, j))])
        insertion = new_level * " "
    else
        offset = last(last(spans)) + 1
        insertion = " " * new_level
    end
    return _axis_edit(draft, index, (
        spans[2] => string(length(law.curves)+1),
        (offset:offset-1) => insertion,
    ))
end

function _lateral_drop_point(draft::AxisDraft, index::Int, age::Int, rank::Union{Nothing,Int})
    law = _lateral_law(draft, index)
    if law isa AMAPSim.ParameterCurve
        isnothing(rank) || throw(ArgumentError("A production-wide law takes only an age coordinate."))
        return _drop_curve_point(draft, index, law, _axis_token_ranges(draft.bytes, law), age)
    end
    isnothing(rank) && throw(ArgumentError("Select the position of the point to remove."))
    return _surface_drop_point(draft, law, age, rank)
end

function _surface_drop_point(draft, law::AMAPSim.ParameterSurface, age::Int, rank::Int)
    spans = _axis_token_ranges(draft.bytes, law)
    j = _surface_existing_level(law, age)
    return _drop_curve_point(draft, law.provenance.legacy_index, law.curves[j], _surface_curve_tokens(spans, law, j), rank)
end

function _lateral_drop_age(draft::AxisDraft, index::Int, age::Int)
    law = _lateral_law(draft, index)
    law isa AMAPSim.ParameterSurface || throw(ArgumentError("Select a two-dimensional law."))
    return _surface_drop_age(draft, law, age)
end

function _surface_drop_age(draft, law::AMAPSim.ParameterSurface, age::Int)
    j = _surface_existing_level(law, age)
    length(law.curves) > 1 || throw(ArgumentError("A surface needs at least one slice."))
    spans = _axis_token_ranges(draft.bytes, law)
    tokens = _surface_level_tokens(law, j)
    removed = (last(spans[first(tokens)-1])+1):last(spans[last(tokens)])
    return _axis_edit(draft, law.provenance.legacy_index, (spans[2] => string(length(law.curves)-1), removed => ""))
end

function _lateral_set_interpolation(draft::AxisDraft, index::Int, age::Union{Nothing,Int}, mode::Int)
    return _set_law_interpolation(draft, _lateral_law(draft, index), age, mode)
end

function _set_law_interpolation(draft, law, age::Union{Nothing,Int}, mode::Int)
    mode in 0:2 || throw(ArgumentError("Choose FPA interpolation mode 0, 1 or 2."))
    spans = _axis_token_ranges(draft.bytes, law)
    if isnothing(age)
        token, old = first(spans), law.interpolation
    else
        law isa AMAPSim.ParameterSurface || throw(ArgumentError("A curve has a single interpolation mode."))
        j = _surface_existing_level(law, age)
        token, old = first(_surface_curve_tokens(spans, law, j)), law.curves[j].interpolation
    end
    Int(old) == mode && return draft
    return _axis_edit(draft, law.provenance.legacy_index, (token => string(mode),))
end

function _lateral_set_model(draft::AxisDraft, production::Int, fate::Symbol, mode::Int)
    mode in 0:1 || throw(ArgumentError("Select a Markov or semi-Markov chain."))
    slot = _lateral_model_slot(fate)
    lateral = draft.parameters.lateral_productions[production]
    Int(lateral.branching_models[slot]) == mode && return draft
    # The parser reads the four flags immediately after the final global curve.
    # This record has no ParameterProvenance of its own.
    previous = lateral.global_parameters.bearing_axis_death_influence
    offset = last(last(_axis_token_ranges(draft.bytes, previous))) + 1
    source = String(copy(draft.bytes))
    for i in 1:slot
        token = match(r"\S+", source, offset)
        isnothing(token) && throw(ArgumentError("Missing FPA branching-model flag."))
        offset = token.offset + ncodeunits(token.match)
        if i == slot
            span = token.offset:(offset-1)
            return _axis_edit(draft, previous.provenance.legacy_index, (span => string(mode),))
        end
    end
end

function _fpa_name(entered, field)
    isvalid(entered) || throw(ArgumentError("The $field name contains invalid text."))
    any(c -> iscntrl(c) || c in ('\u2028', '\u2029'), entered) &&
        throw(ArgumentError("The $field name must fit on one line."))
    name = strip(entered)
    isempty(name) && throw(ArgumentError("Enter a $field name."))
    return String(name)
end

function _lateral_name_bytes(draft, entered::AbstractString)
    name = _fpa_name(entered, "production")
    any(lp -> lowercase(lp.name) == lowercase(name), draft.parameters.lateral_productions) &&
        throw(ArgumentError("A production named “$(name)” already exists."))
    return _fpa_encoded_name(draft, name)
end

function _fpa_encoded_name(draft, name)
    # Apply the same UTF-8/Latin-1 selection as read_parameters. All-ASCII
    # files are compatible with UTF-8. Never mix encodings in a Latin-1 file.
    isvalid(String(copy(draft.bytes))) && return collect(codeunits(String(name)))
    all(c -> UInt32(c) <= 0xff, name) ||
        throw(ArgumentError("This name cannot be encoded in the Latin-1 FPA."))
    return UInt8[UInt32(c) for c in name]
end

function _lateral_last_token(draft, production)
    law = if production == 0
        draft.parameters.legacy[last(AMAPSim.LEGACY_AXIS_SPECS).index]
    else
        _lateral_parameter(draft, production, AMAPSim.LEGACY_ZONE_COUNT, last(AMAPSim.LEGACY_ZONE_SPECS).name)
    end
    return last(last(_axis_token_ranges(draft.bytes, law)))
end

"""Append a named copy of one complete FPA production and reparse its new indices."""
function _lateral_duplicate(draft::AxisDraft, production::Int, name::AbstractString)
    laterals = draft.parameters.lateral_productions
    production in eachindex(laterals) || throw(ArgumentError("Select a production to duplicate."))
    updated = _lateral_append(draft, draft, production, name)
    role = get(draft.product_symbols, production, nothing)
    return isnothing(role) ? updated : _axis_set_role(updated, length(laterals) + 1, role)
end

function _lateral_append(draft, source, production, name)
    encoded = _lateral_name_bytes(draft, name)
    bytes = draft.bytes
    previous_end = _lateral_last_token(source, production-1)
    name_start = something(findnext(==(0x0a), source.bytes, previous_end+1)) + 1
    name_lf = something(findnext(==(0x0a), source.bytes, name_start))
    name_crlf = source.bytes[name_lf-1] == 0x0d
    source_end = _lateral_last_token(source, production)
    source_block = @view source.bytes[name_lf-name_crlf:source_end]
    n = length(draft.parameters.lateral_productions)
    end_of_data = source === draft && production == n ? source_end : _lateral_last_token(draft, n)
    last_lf = findnext(==(0x0a), bytes, end_of_data+1)
    dest_lf = something(last_lf, findfirst(==(0x0a), bytes))
    dest_crlf = bytes[dest_lf-1] == 0x0d
    # Exact clones preserve even mixed line endings in the selected production.
    # The built-in ASCII template uses LF; a new production adopts the file's EOL.
    crlf = source === draft ? name_crlf : dest_crlf
    block = source !== draft && crlf ? replace(String(copy(source_block)), "\n" => "\r\n") : source_block
    # AxisReference.cpp reads lpName with getline(buffer,255) up to LF.
    length(encoded) + crlf <= 254 ||
        throw(ArgumentError("The production name is too long for the historical C++ reader."))
    # Insert before the original file trailer. Retain the old final record's
    # own separator (including spaces) or supply one when the file ends at EOF.
    addition = IOBuffer()
    if isnothing(last_lf)
        write(addition, @view(bytes[end_of_data+1:end]), crlf ? "\r\n" : "\n")
    else
        write(addition, @view bytes[end_of_data+1:last_lf])
    end
    write(addition, encoded, block)
    count = draft.parameters.legacy[8]
    count_span = only(_axis_token_ranges(bytes, count))
    return _axis_edit(draft, count.provenance.legacy_index, (
        count_span => string(n+1),
        (end_of_data+1:end_of_data) => take!(addition),
    ))
end

function _lateral_remove(draft::AxisDraft, production::Int)
    laterals = draft.parameters.lateral_productions
    production in eachindex(laterals) || throw(ArgumentError("Select a production to remove."))
    previous_end = _lateral_last_token(draft, production - 1)
    first_byte = something(findnext(==(0x0a), draft.bytes, previous_end + 1)) + 1
    last_byte = _lateral_last_token(draft, production)
    # Keep the separator following the deleted block when it is the last one.
    if production < length(laterals)
        last_byte = something(findnext(==(0x0a), draft.bytes, last_byte + 1))
    end
    count = only(_axis_token_ranges(draft.bytes, draft.parameters.legacy[8]))
    next = _axis_edit(draft, 8, (count => string(length(laterals) - 1), (first_byte:last_byte) => ""))
    roles = Dict{Int,Symbol}((i > production ? i - 1 : i) => role
        for (i, role) in draft.product_symbols if i != production)
    columns = next.reference_columns
    if columns isa CFGTable
        columns = CFGTable([CFGColumn(c.title, c.production - Int(c.production > production), c.zone, c.laws, c.axis)
            for c in columns.columns if c.production != production], Set{Tuple{Int,Int}}(
                (p - Int(p > production), z) for (p,z) in columns.disabled_zones if p != production))
    end
    return AxisDraft(next.bytes, next.filename, next.parameters, next.labels, roles,
        next.drawing, columns, next.metamorphosis_mode, next.semi_markov_backup, next.disabled_branch_sections)
end
