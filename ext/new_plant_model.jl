# Numeric defaults from AmapSimEdit's File > New, followed by Add LP on a
# fresh document. Parameter::clearParam and saveParameterV2 define the axis.
# MY_LP::clearParam(0) sets LP1 to "Always"; createLP/setuplp uses "2 states"
# and zero axillary probability for the additional LP. Both V2 zone writers
# are included. These are editor defaults, independent of any species file.
_new_plant_defaults(filename) = AxisDraft(read(joinpath(@__DIR__, "assets", "amapsimedit-new.fpa")), filename)

function _plant_filename(name)
    # The download name is portable. The botanical name retains its spelling.
    stem = rstrip(c -> c == '.' || c == ' ', replace(name, r"[<>:\"/\\|?*]" => "_"))
    if isempty(stem) || ncodeunits(stem) + 4 > 255 || occursin(r"^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)"i, stem)
        stem = "plant"
    end
    return stem * ".fpa"
end

function _plant_name_span(bytes)
    header_end = findfirst(==(0x0a), bytes)
    lf = findnext(==(0x0a), bytes, header_end + 1)
    return (header_end+1):(lf-1-(bytes[lf-1] == 0x0d))
end

"""Create a named FPA with the File > New defaults or just its founding axis."""
function _new_axis_draft(entered::AbstractString; initial_age::Int=1, with_production::Bool=true)
    name = _fpa_name(entered, "plant")
    ncodeunits(name) <= 254 || throw(ArgumentError("The plant name is too long for the historical C++ reader."))
    1 <= initial_age <= 9999 || throw(ArgumentError("Initial physiological age must be between 1 and 9999."))
    filename = _plant_filename(name)
    defaults = _new_plant_defaults(filename)
    bytes = defaults.bytes
    age = only(_axis_token_ranges(bytes, defaults.parameters.legacy[5]))
    count = only(_axis_token_ranges(bytes, defaults.parameters.legacy[8]))
    n = Int(with_production)
    kept = _lateral_last_token(defaults, n)
    draft = _axis_edit(defaults, 8, (
        _plant_name_span(bytes) => name,
        age => string(initial_age),
        count => string(n),
        (kept+1:length(bytes)) => "\n",
    ))
    # saveParameterV2 installs angleInit (zero on File > Save) at initialPhyAge.
    with_production && (draft = _set_advanced(draft, 1, false))
    return initial_age == 1 ? draft : _axis_set_point(draft, 117, initial_age, 0)
end

"""Start an independent plant from an edited draft, including its project annotations."""
function _axis_from_template(draft::AxisDraft, entered::AbstractString)
    name = _fpa_name(entered, "plant")
    span = _plant_name_span(draft.bytes)
    encoded = _fpa_encoded_name(draft, name)
    crlf = draft.bytes[last(span)+1] == 0x0d
    length(encoded) + crlf <= 254 || throw(ArgumentError("The plant name is too long for the historical C++ reader."))
    return _axis_edit(draft, 0, (span => encoded,); filename=_plant_filename(name))
end

"""Append AmapSimEdit's fresh production, preserving every existing FPA law."""
function _add_lateral(draft::AxisDraft, name::AbstractString)
    updated = _lateral_append(draft, _new_plant_defaults(draft.filename), 2, name)
    return _set_advanced(updated, length(updated.parameters.lateral_productions), false)
end
